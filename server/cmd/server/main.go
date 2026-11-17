package main

import (
	"context"
	"errors"
	"log/slog"
	"net"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/evendelger/ai_chat/server/internal/config"
	"github.com/evendelger/ai_chat/server/internal/httpapi"
	"github.com/evendelger/ai_chat/server/internal/store"
)

const shutdownTimeout = 10 * time.Second

func main() {
	logger := slog.New(slog.NewTextHandler(os.Stdout, nil))
	slog.SetDefault(logger)

	if err := run(); err != nil {
		slog.Error("server stopped with error", "err", err)
		os.Exit(1)
	}
}

func run() error {
	cfg, err := config.Load()
	if err != nil {
		return err
	}

	// ctx отменяется по Ctrl+C или SIGTERM (systemd stop).
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	st, err := store.Open(ctx, cfg.DBPath)
	if err != nil {
		return err
	}
	defer st.Close()
	// После падения сервера генерации, которые шли в тот момент, остались в streaming.
	if n, err := st.MarkStreamingInterrupted(ctx); err != nil {
		return err
	} else if n > 0 {
		slog.Warn("marked unfinished messages as interrupted", "count", n)
	}

	mux := http.NewServeMux()
	mux.HandleFunc("GET /health", func(w http.ResponseWriter, _ *http.Request) {
		w.Header().Set("Content-Type", "text/plain; charset=utf-8")
		_, _ = w.Write([]byte("ok"))
	})
	httpapi.Register(mux, st, cfg.AppToken)

	srv := &http.Server{
		Addr:              cfg.Addr, // ":8080", а не "localhost:8080" — иначе телефон не достучится
		Handler:           mux,
		ReadHeaderTimeout: 10 * time.Second,
		IdleTimeout:       120 * time.Second,
		// WriteTimeout не задаём: он оборвал бы длинные ответы.
		// Контекст запросов наследует ctx: при остановке он отменится.
		BaseContext: func(_ net.Listener) context.Context { return ctx },
	}

	errCh := make(chan error, 1)
	go func() {
		slog.Info("server started", "addr", cfg.Addr, "provider", cfg.Provider, "db", cfg.DBPath)
		if err := srv.ListenAndServe(); err != nil && !errors.Is(err, http.ErrServerClosed) {
			errCh <- err
		}
		close(errCh)
	}()

	select {
	case err := <-errCh: // не смогли стартовать (например, порт занят)
		return err
	case <-ctx.Done():
	}

	slog.Info("shutting down")
	shutdownCtx, cancel := context.WithTimeout(context.Background(), shutdownTimeout)
	defer cancel()
	// Shutdown ждёт обычные HTTP-запросы. WebSocket-соединения после upgrade
	// он не видит — их закроет отмена ctx через BaseContext.
	if err := srv.Shutdown(shutdownCtx); err != nil {
		return err
	}
	slog.Info("server stopped")
	return nil
}

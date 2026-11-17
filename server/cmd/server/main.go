package main

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"net"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/evendelger/ai_chat/server/internal/config"
	"github.com/evendelger/ai_chat/server/internal/httpapi"
	"github.com/evendelger/ai_chat/server/internal/llm"
	"github.com/evendelger/ai_chat/server/internal/store"
	"github.com/evendelger/ai_chat/server/internal/ws"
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
	provider, err := newProvider(cfg)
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
	wsHandler := ws.NewHandler(provider, st)
	mux.Handle("GET /ws", httpapi.RequireAuth(cfg.AppToken, wsHandler))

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
		slog.Info("server started", "addr", cfg.Addr, "provider", cfg.Provider, "model", provider.Name(), "db", cfg.DBPath)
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
	shutdownErr := srv.Shutdown(shutdownCtx)
	// БД закроется в defer, поэтому сначала ждём сессии: генерации
	// в этот момент сохраняют частичные ответы (interrupted).
	if err := wsHandler.Wait(shutdownCtx); err != nil {
		slog.Warn("websocket sessions did not finish in time", "err", err)
	}
	if shutdownErr != nil {
		return shutdownErr
	}
	slog.Info("server stopped")
	return nil
}

func newProvider(cfg config.Config) (llm.Provider, error) {
	switch cfg.Provider {
	case config.ProviderMock:
		return llm.NewMock(), nil
	case config.ProviderGemini:
		return llm.NewGemini(cfg.GeminiAPIKey, cfg.GeminiModel), nil
	default:
		// Сюда не попасть: config.validate отбрасывает неизвестные провайдеры.
		return nil, fmt.Errorf("unknown provider %q", cfg.Provider)
	}
}

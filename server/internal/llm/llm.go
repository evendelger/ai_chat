// Package llm описывает провайдера языковой модели и его реализации.
package llm

import (
	"context"
	"errors"
)

// Роли сообщений в истории.
const (
	RoleUser      = "user"
	RoleAssistant = "assistant"
)

// Message — сообщение истории, которое уходит в модель.
type Message struct {
	Role string // RoleUser | RoleAssistant
	Text string
}

// Provider стримит ответ модели на историю чата.
type Provider interface {
	// Name — имя модели для события ready.
	Name() string
	// Stream вызывает onDelta на каждый кусок ответа (из той же горутины)
	// и возвращает управление, когда ответ закончен.
	// При отмене ctx возвращает ctx.Err() (обычно context.Canceled).
	Stream(ctx context.Context, history []Message, onDelta func(string)) error
}

// ErrRateLimited — провайдер упёрся в лимит запросов (HTTP 429).
var ErrRateLimited = errors.New("rate limited")

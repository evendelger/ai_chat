BIN := bin/ai-chat

.PHONY: run test vet build build-linux clean

# Подхватывает переменные из .env, если он есть.
run:
	@set -a; [ -f .env ] && . ./.env; set +a; go run ./cmd/server

test:
	go test -race ./...

vet:
	go vet ./...

build:
	go build -o $(BIN) ./cmd/server

# Статический бинарник для VPS (modernc.org/sqlite не требует cgo).
build-linux:
	CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags="-s -w" -o $(BIN)-linux-amd64 ./cmd/server

clean:
	rm -rf bin

BIN := bin/slot

.PHONY: run test test-short rtp vet build build-linux clean

# Подхватывает переменные из .env, если он есть.
run:
	@set -a; [ -f .env ] && . ./.env; set +a; go run ./cmd/server

test:
	go test -race ./...

# Без симуляции на 1 000 000 спинов.
test-short:
	go test -race -short ./...

# Точный RTP, вклад каждой строки таблицы выплат и симуляция на 1M спинов.
rtp:
	go test -count=1 -v -run 'TestStats|TestRTPSimulation' ./internal/slot

vet:
	go vet ./...

build:
	go build -o $(BIN) ./cmd/server

# Статический бинарник для VPS (modernc.org/sqlite не требует cgo).
build-linux:
	CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags="-s -w" -o $(BIN)-linux-amd64 ./cmd/server

clean:
	rm -rf bin

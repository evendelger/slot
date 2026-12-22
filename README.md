# Slot

Слот на Flame и Go-сервер. Сервер решает исход спина, клиент анимирует:
по нажатию барабаны сразу крутятся, запрос уходит параллельно, а когда
приходит ответ, барабаны замедляются и встают ровно на `stops`.

```
Flutter + Flame (app/)  ── REST: /api/slot, /api/wallet, /api/spins ──►  Go (server/)
     iOS, Web                                                              ├── crypto/rand
                                                                           └── SQLite (wallets, spins)
```

Почему спин идёт по REST, а не по WebSocket: это один запрос и один ответ.
Повтор с тем же `id` безопасен, а сеть почти не добавляет задержки:
её прячет анимация. WebSocket нужен там, где сервер сообщает что-то сам,
например обновляет общий джекпот.

## CI

| Workflow | Что делает |
|---|---|
| `server.yml` | vet, тесты с `-race`, RTP |
| `app.yml` | формат, analyze, тесты, сборка Web; деплой на GitHub Pages после ручного подтверждения |
| `ai-review.yml` | Gemini читает diff и `CLAUDE.md`, замечания — одним комментарием к PR. Merge не блокирует |
| `tools.yml` | тесты самого AI-ревью |

Настройка репозитория:

1. Settings → Pages → Source: **GitHub Actions**.
2. Settings → Environments → `github-pages` → **Required reviewers**.
   На бесплатном тарифе доступно только в публичном репозитории.
3. Settings → Secrets and variables → Actions: секрет `GEMINI_API_KEY`.
   Переменные `API_URL`, `APP_TOKEN` и `GEMINI_MODEL` — по желанию.

## Подробнее

- [server/](server/README.md) — API, идемпотентность, RNG, расчёт RTP
- [app/](app/README.md) — клиент на Flame: анимация барабанов, повторы, восстановление спина

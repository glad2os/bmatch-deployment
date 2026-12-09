# BubbleMatch: локальный запуск

Требования: Docker Desktop с Docker Compose; репозитории должны лежать рядом
(`bmatch-deployment`, `bmatch-gameserver`, `bmatch-gateway`, `bmatch-frontend`, а для ручной
аналитики ещё `bmatch-analytics`).

Из `bmatch-deployment`:

```sh
cp .env.example .env
docker compose up --build
```

`.env.example` содержит только локальные dev-значения. Не используйте их на публичном сервере.
Порты опубликованы только на loopback-интерфейсе хоста. `CORS_ORIGINS` — список origin через
запятую для gameserver; в проде по умолчанию `bubblematch.io`.

- Frontend: http://localhost:5173
- API: http://localhost:8002
- RabbitMQ UI: http://localhost:15672 (учётные данные из `.env`)
- Lobby / game sockets: http://localhost:8004 / http://localhost:8005

Проверка состояния: `docker compose ps`. Остановка: `docker compose down`.

Схему БД применяет gateway через Flyway при старте (`../bmatch-gateway/src/main/resources/db/migration`).
Init-скриптов у Postgres больше нет, поэтому пустой том не нужен для обновления схемы.
Сбросить локальные данные целиком: `docker compose down -v`, затем `docker compose up --build`
(**`-v` удаляет данные PostgreSQL**).

Первый администратор: зарегистрируйте аккаунт, подтвердите email и задайте `BOOTSTRAP_ADMIN_EMAIL`
в `.env` — gateway повысит его при следующем старте (неподтверждённый адрес только получит warning
в логе). Дальше админка доступна на `/admin`.

Smoke-тест (Node 22+, из `bmatch-gameserver`, при запущенном стеке):

```sh
npm install
node scripts/smoke.js
```

Тест создаёт случайных dev-пользователей, собирает лобби с ботами и выполняет ход.
Каждый шаг ограничен 15 секундами; ошибка возвращает код 1.

Юнит-тесты gameserver: `npm test` (Node 22+, в образах и `.nvmrc` — Node 24). Без локального
Node их можно запустить в образе стека: `docker compose run --rm --no-deps gameserver node --test`.

Аналитика партий (Memory, Accuracy, Speed, Streaks, Consistency и MMR) — сервис
`../bmatch-analytics`. Воркер `analytics-worker` запускается вместе со стеком, слушает
`game.completed`, сохраняет анализ, меняет MMR и сбрасывает кэш профиля. Ручной разбор:
`docker compose run --rm analytics src/cli.js list`, затем `... src/cli.js <game_uuid>`
(`--save` сохраняет результат, `--apply` ещё и меняет MMR). Подробности — в его README.

## Kubernetes (development)

`deployment-dev/` содержит пробы и `resources` для всех сервисов, а также ежедневный `pg_dump`
в `postgres-backup.yaml` (PVC `postgres-backups`, хранение 7 дней). Восстановление:
`gunzip -c <файл>.sql.gz | psql -h postgres-service -U "$POSTGRES_USER" bmatch`.

Перед первым запуском создайте `deployment-dev/secrets.yaml` из примера — файл не отслеживается git:

```sh
cp deployment-dev/secrets.example.yaml deployment-dev/secrets.yaml
skaffold dev --profile dev
```

## E2E

`.github/workflows/e2e.yml` поднимает весь Compose-стек (плюс клонирует соседние репозитории),
прогоняет `bmatch-gameserver/scripts/smoke.js` и Playwright-сценарий `e2e/smoke.spec.js` (регистрация,
вход, лобби с ботами, ход). Запускается вручную, по расписанию и по `repository_dispatch` типа
`e2e` — так PR из любого репозитория может вызвать проверку токеном с доступом к этому репозиторию.

## Утёкшие секреты

`deployment-dev/secrets.yaml` больше не отслеживается, но остаётся в истории git (коммиты
`2623406`, `fdc1278`, `78c760c`). Историю мы не переписываем. Значения `POSTGRES_PASSWORD`,
`JWT_TOKEN` и `RABBITMQ_DEFAULT_PASS` из этих коммитов считаются скомпрометированными: их нужно
сменить на всех стендах, где они использовались, и не переиспользовать. `JWT_TOKEN` меняется
одновременно в gateway и gameserver — иначе игры перестанут авторизовывать сокеты.

## Production

`deployment-production/` повторяет dev-манифесты с отличиями для прода: `IS_PROD=true`, CORS только
на `bubblematch.io`, ingress с TLS (cert-manager, issuer `letsencrypt-prod`), пробы и лимиты ресурсов,
несколько реплик gateway/gameserver/frontend (gameserver масштабируется за счёт Redis-лока).
Ingress использует cookie-affinity: handshake Socket.IO должен попасть на тот же под, который
ответил на polling-запросы, а рассылку комнат между репликами уже обеспечивает Redis-adapter.
Клиент подключается сразу по `websocket` (`transports: ['websocket']`), поэтому sticky нужен прежде
всего для первичного handshake и старых клиентов.

Rate limit в gateway считает клиента по `X-Forwarded-For`, но доверяет заголовку только от
`TRUSTED_PROXIES` — списка IP или CIDR через запятую. В манифестах туда записан pod CIDR кластера
(k3d/k3s по умолчанию `10.42.0.0/16`), потому что адреса подов ingress меняются между рестартами.
Проверить значение: `kubectl get nodes -o jsonpath='{.items[0].spec.podCIDR}'`. Без доверенного
прокси все клиенты за ingress попали бы в один общий бакет. В Compose gateway доступен напрямую,
поэтому `TRUSTED_PROXIES` там не задан.

```sh
cp deployment-production/secrets.example.yaml deployment-production/secrets.yaml  # заполнить
skaffold run --profile prod
```

Нужны: DNS-записи `bubblematch.io`, `api.`, `ws.`, `lobby.`; ingress-контроллер nginx и cert-manager;
переменные репозитория GitHub для сборки фронтенда (`VITE_API_URL`, `VITE_WS_GAME_URL`,
`VITE_WS_LOBBY_URL`) и секреты `DOCKER_USERNAME`/`DOCKER_TOKEN` для CI.

Метрики для Prometheus: gateway — `http://localhost:9102/actuator/prometheus`, gameserver —
`http://localhost:9100/metrics` (эти порты не публикуются в Compose и ingress). Логи обоих сервисов — JSON в stdout.

Проверка уязвимостей: `trivy fs --scanners vuln,secret,misconfig ..` из `bmatch-deployment`
и `trivy image` для собранных образов (`docker compose images`).

Брошенная игра (ни одного хода человека за `GAME_IDLE_TIMEOUT_SECONDS`, по умолчанию 300)
завершается на ближайшем тайм-ауте хода.

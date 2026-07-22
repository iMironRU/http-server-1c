# 03 — API Reference

Полная схема (живая) — Swagger UI на `http://<host>/<base>/hs/swagger/`.

В этой странице — обзор по endpoints с примерами `curl` и JSON. Все примеры рассчитаны на `BasePath = /tmp_trade_001`.

## Авторизационный поток

```
1. Клиент → POST /auth/login (Basic auth)
   ← 200 { accessToken, refreshToken, expiresIn, refreshExpiresIn }

2. Клиент → POST /jrpc/call (Bearer <accessToken>)
   ← 200 { jsonrpc, result|error, id }

3. Когда accessToken истечёт:
   Клиент → POST /auth-session/refresh ({ refreshToken })
   ← 200 { accessToken, refreshToken, ... }       ← новые пара
   
4. Logout (опционально):
   Клиент → POST /auth-session/logout ({ refreshToken })
   ← 204
```

## /auth/login (POST, Basic auth)

Выпускает пару токенов для внешнего пользователя.

**Request:**
```http
POST /tmp_trade_001/hs/auth/login HTTP/1.1
Authorization: Basic dGVzdDoxMjM=
Content-Type: application/json

{}
```

```bash
curl -i -u "test:123" -X POST \
     -H "Content-Type: application/json" -d "{}" \
     http://localhost/tmp_trade_001/hs/auth/login
```

**Response 200:**
```json
{
    "tokenType": "Bearer",
    "accessToken": "eyJhbGciOiJIUzI1NiIsImtpZCI6Ii4uLiJ9...",
    "refreshToken": "550e8400-e29b-41d4-a716-446655440000",
    "expiresIn": 3600,
    "refreshExpiresIn": 2592000
}
```

**Ошибки:**
- `401` — Basic-кред неверный (платформа УТ)
- `403` — пользователь не ВнешнийПользователь (ИБ-пользователь без привязки):
  ```json
  {
      "type": "/errors/external-only",
      "title": "Forbidden",
      "status": 403,
      "detail": "Только внешние пользователи могут получать токены"
  }
  ```
- `500` — не настроен `ПолучательТокена` или нет активного секрета. См. [02 — Настройка](02-configuration.md).

## /auth-session/refresh (POST, анонимный)

Меняет старый refresh-токен на новую пару (rotation). Старый JTI отзывается.

```bash
curl -i -X POST \
     -H "Content-Type: application/json" \
     -d '{"refreshToken":"550e8400-e29b-41d4-a716-446655440000"}' \
     http://localhost/tmp_trade_001/hs/auth-session/refresh
```

**Response 200:** та же структура что и `/login`.

**Ошибки:**
- `400` `/errors/missing-refresh-token` — поле refreshToken не передано
- `401` `/errors/refresh-failed` — токен не найден / отозван / истёк

## /auth-session/logout (POST, анонимный)

Отзывает refresh-токен. Access-токен **не отзывается** (он короткий, истечёт сам).

```bash
curl -i -X POST \
     -H "Content-Type: application/json" \
     -d '{"refreshToken":"..."}' \
     http://localhost/tmp_trade_001/hs/auth-session/logout
```

**Response 204** — успех.

## /jrpc/call (POST, JWT)

JSON-RPC 2.0 endpoint. Метод и параметры — в теле.

```bash
curl -i -X POST \
     -H "Authorization: Bearer eyJhb..." \
     -H "Content-Type: application/json" \
     -d '{"jsonrpc":"2.0","method":"demo.echo","params":{"text":"hi"},"id":1}' \
     http://localhost/tmp_trade_001/hs/jrpc/call
```

**Response 200:**
```json
{
    "jsonrpc": "2.0",
    "result": {"text": "hi"},
    "id": 1
}
```

**Batch-вызовы** (массив запросов) — поддерживаются, ответ массив.

**Доступные методы:** `demo.echo`, `demo.sum` (демо из расширения). Свои — регистрировать через `http_РегистрацияJRPCМетодов` (см. [04 — Разработчик](04-developer-guide.md)).

**Ошибки JSON-RPC** (всегда HTTP 200, ошибка в теле):
| Код | Что |
|---|---|
| `-32700` | Parse error (битый JSON) |
| `-32600` | Invalid Request |
| `-32601` | Method not found |
| `-32602` | Invalid params |
| `-32603` | Internal error |
| `-32000…-32099` | Прикладные ошибки |

## /rest/* (REST маршруты)

Динамическая маршрутизация из регистра `http_МаршрутыHTTP`. Прикладные подсистемы регистрируют маршруты — см. [04 — Разработчик](04-developer-guide.md).

Префикс: `/<base>/hs/rest/<сегменты>...`. Поддерживаются `GET`/`POST`/`PUT`/`DELETE`/`PATCH`/`OPTIONS` и параметры пути.

## /http/ping (GET, анонимный)

Health-check.

```bash
curl http://localhost/tmp_trade_001/hs/http/ping
# Пинг-Понг
```

## /swagger/ (GET, анонимный)

Spec'а OpenAPI 3.0:
```bash
curl http://localhost/tmp_trade_001/hs/swagger/swagger.json | jq .
```

UI:
```
http://localhost/tmp_trade_001/hs/swagger/
```

## Заголовки

| Заголовок | Где | Что делает |
|---|---|---|
| `Authorization: Basic <base64>` | `/auth/login` | креды внешнего пользователя |
| `Authorization: Bearer <accessToken>` | `/jrpc/call`, `/rest/*` | JWT для платформенной валидации |
| `Content-Type: application/json` | везде где POST с телом | стандарт |
| `Idempotency-Key: <uuid>` | POST/PUT/PATCH, опционально | см. ниже |
| `X-Forwarded-For` / `X-Real-IP` | от прокси | используется для логирования IP в `http_ВыданныеRefreshТокены` |
| `User-Agent` | от клиента | пишется в журнал |

## Идемпотентность

Для `POST`/`PUT`/`PATCH` запросов можно слать `Idempotency-Key: <уникальная-строка-обычно-UUID>`. Если в `Catalog.http_HTTPСервисы` у соответствующего сервиса включено `ОбеспечениеИдемпотентности = Истина` — повторный запрос с тем же ключом вернёт **закэшированный ответ** без повторного выполнения.

Включается per-сервис в карточке справочника.

Реализация: RFC 7807 + регистр кэша + `КонтрольКонфликтовЗапросов` для блокировки одновременных дубликатов.

## Время жизни токенов

| Токен | По умолчанию | Где настроить |
|---|---|---|
| Access | 3600 сек (1 час) | `http_НастройкиПубликаций.СрокЖизниСекунд` для нужного сервиса |
| Refresh | 2592000 сек (30 дней) | константа в коде `http_Аутентификация.СрокЖизниRefreshСекунд()` |

После истечения refresh — клиент должен заново сделать `/login`.

## Свой JS-клиент

Минимальный пример:
```javascript
const BASE = "http://localhost/tmp_trade_001/hs";
const STORAGE = "http_HTTPСервер.tokens";

async function login(username, password) {
    const basic = "Basic " + btoa(unescape(encodeURIComponent(`${username}:${password}`)));
    const resp  = await fetch(`${BASE}/auth/login`, {
        method: "POST",
        headers: { Authorization: basic, "Content-Type": "application/json" },
        body: "{}"
    });
    if (!resp.ok) throw new Error(`Login failed: ${resp.status}`);
    const data = await resp.json();
    localStorage.setItem(STORAGE, JSON.stringify({ ...data, obtainedAt: Date.now() }));
    return data;
}

async function callJRPC(method, params) {
    const tokens = JSON.parse(localStorage.getItem(STORAGE));
    const resp   = await fetch(`${BASE}/jrpc/call`, {
        method: "POST",
        headers: {
            "Authorization": `Bearer ${tokens.accessToken}`,
            "Content-Type":  "application/json",
        },
        body: JSON.stringify({ jsonrpc: "2.0", method, params, id: Date.now() })
    });
    return resp.json();
}

async function refresh() {
    const tokens = JSON.parse(localStorage.getItem(STORAGE));
    const resp   = await fetch(`${BASE}/auth-session/refresh`, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ refreshToken: tokens.refreshToken })
    });
    if (!resp.ok) throw new Error("Refresh failed - need to login again");
    const data = await resp.json();
    localStorage.setItem(STORAGE, JSON.stringify({ ...data, obtainedAt: Date.now() }));
    return data;
}
```

Готовая html-страница логина — `public_html/login.html` в репозитории.

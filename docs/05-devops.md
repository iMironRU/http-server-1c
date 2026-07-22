# 05 — DevOps

Production-настройка, Apache, мониторинг, обслуживание.

## Топология

```
Internet ────► Reverse Proxy (nginx) ────► Apache 2.4 + wsap24 ────► 1С server ────► УТ
              SSL termination,             модуль 1С                  (rphost)
              rate limiting
```

В минимальной конфигурации nginx можно пропустить — Apache торчит наружу сам с SSL. Но для прода — лучше nginx впереди.

## Apache 2.4 + wsap24

### Файлы
- `httpd.conf` — главный
- `conf/extra/http-server-1c.conf` — наш include (генерирует мастер)
- `htdocs/<base>/default.vrd` — vrd (генерирует мастер)

### Включение модуля 1С
```apache
# Windows
LoadModule _1cws_module "C:/Program Files/1cv8/8.3.27.2130/bin/wsap24.dll"

# Linux
LoadModule _1cws_module "/opt/1cv8/8.3.27.2130/wsap24.so"
```

### Production-friendly httpd.conf

```apache
ServerName 1c.example.com
Listen 443

LoadModule ssl_module modules/mod_ssl.so
LoadModule headers_module modules/mod_headers.so
LoadModule expires_module modules/mod_expires.so
LoadModule _1cws_module "/opt/1cv8/8.3.27.2130/wsap24.so"

# SSL
<VirtualHost *:443>
    ServerName 1c.example.com
    SSLEngine on
    SSLCertificateFile      /etc/letsencrypt/live/1c.example.com/fullchain.pem
    SSLCertificateKeyFile   /etc/letsencrypt/live/1c.example.com/privkey.pem
    SSLProtocol             -all +TLSv1.2 +TLSv1.3
    SSLCipherSuite          HIGH:!aNULL:!MD5

    # CORS (если фронтенд на другом домене)
    Header always set Access-Control-Allow-Origin  "https://app.example.com"
    Header always set Access-Control-Allow-Methods "GET,POST,PUT,DELETE,PATCH,OPTIONS"
    Header always set Access-Control-Allow-Headers "Authorization,Content-Type,Idempotency-Key"
    Header always set Access-Control-Max-Age       "3600"
    
    # Безопасность
    Header always set Strict-Transport-Security    "max-age=31536000; includeSubDomains"
    Header always set X-Content-Type-Options       "nosniff"
    Header always set X-Frame-Options              "DENY"
    
    # Наш include
    Include conf/extra/http-server-1c.conf
    
    # OPTIONS - не дёргать 1С, ответ из Apache
    <LocationMatch "^/tmp_trade_001/hs/.*">
        <If "%{REQUEST_METHOD} == 'OPTIONS'">
            Require all granted
            Header always set Content-Length "0"
        </If>
    </LocationMatch>
</VirtualHost>
```

### Перезапуск
```bash
# Linux
sudo systemctl reload apache2

# Windows
httpd -k restart
```

### Проверка
```bash
curl -i https://1c.example.com/tmp_trade_001/hs/http/ping
# HTTP/1.1 200 OK (если http_anon настроен на http_Ping)
```

## default-user из vrd

Технический ИБ-пользователь для анонимных сервисов (`/auth-session/*`). Создаётся **кнопкой в мастере публикации** или вручную:

1. УТ → Администрирование → Пользователи → Добавить
   - Имя: `http_anon`
   - Аутентификация 1С:Предприятия: ✓
   - Пароль: пусто
   - Установить пароль не требуется ✓
2. УТ → Группы доступа → Создать
   - Профиль: «Анонимный HTTP-потребитель»
   - Пользователи: добавить `http_anon`
3. В vrd прописать `<user name="http_anon"/>` внутри соответствующего `<service>` (это делает мастер).

Без default-user анонимные сервисы вернут 401.

## Логирование и аудит

### Журнал запросов (`http_ЖурналВходящихЗапросов`)

Каждый запрос пишет строку с метаданными. Структура:

| Поле | Что |
|---|---|
| Идентификатор | UUID запроса |
| ДатаЗапроса | UTC, точность до миллисекунды |
| Метод | GET/POST/... |
| URL | путь без хоста |
| КодСостояния | 200/400/500/... |
| ВремяОбработкиМс | сколько работал обработчик |
| ИмяСервиса | http_JRPC, http_REST, ... |
| Пользователь | имя ИБ-пользователя |
| ТелоЗапроса | сырое тело (если включено в настройках сервиса) |
| ТелоОтвета | сырое тело (если включено) |
| IdempotencyKey | если был |
| Ошибка | текст исключения если упало |

### Чувствительность

В `http_HTTPСервисы` для каждого сервиса можно отключить:
- `РегистрироватьТелоЗапроса = Ложь` — не писать тело (когда там пароли/PII)
- `РегистрироватьТелоОтвета = Ложь` — не писать ответ
- `МаксимальнаяДлинаТелаЗапроса = 0` — без обрезки, или число байт

Для `/auth/login` рекомендуется выключить логирование тел.

### Уровни логирования

`Константа.http_УровеньЛогирования`:
- `0` — только ошибки (5xx)
- `1` — + 4xx (по умолчанию)
- `2` — + успешные запросы
- `3` — + отладочные сообщения

Меняется в **«Настройки HTTP-сервера»** или прямо в константе.

### Журнал регистрации платформы

`http_ЖурналСлужебный.Лог(...)` пишет в стандартный ЖР с категорией `http_HTTPСервер`. Удобно фильтровать в `Все функции → Журнал регистрации → Категории → http_HTTPСервер.*`.

## Refresh-токены

### Хранение

Регистр `http_ВыданныеRefreshТокены`:
- JTI (UUID, индексирован)
- ВнешнийПользователь
- ДатаВыдачи, ДатаИстечения
- Отозван (Булево)
- IP, UserAgent (для аудита)

Refresh-токены **opaque** (наша реализация, не JWT) — 122 бита случайности UUID v4.

### Ротация

Каждый успешный `/auth-session/refresh` отзывает старый JTI и выпускает новую пару. Это автоматическая защита от повторного использования украденного токена (детектируется по 401 на старом JTI).

### Очистка

Регламентное задание **`http_ОчисткаRefreshТокенов`** удаляет истёкшие записи старше 7 дней. По умолчанию **выключено** — включи если хочешь:

1. Установи `Константа.http_ИспользоватьРегламентныеЗадания = Истина`
2. Администрирование → Регламентные задания → найди `http_ОчисткаRefreshТокенов` → расписание (обычно раз в сутки в 03:00)

Альтернатива — вручную из обработки/кода:
```bsl
http_Аутентификация.ОчиститьУстаревшиеRefresh(7); // дней после истечения
```

## Регламентные задания

Все наши регламентные задания gated `Константа.http_ИспользоватьРегламентныеЗадания`. Если она `Ложь` — задания не делают ничего (даже если запущены).

| Задание | Что делает | Как часто |
|---|---|---|
| `http_СокращениеЖурналов` | Удаляет записи `http_ЖурналВходящихЗапросов` старше `ДнейХраненияЗаписейЖурналов` (per-сервис) | 1 раз в сутки |
| `http_РазблокировкаКонфликтов` | Снимает блокировки «висящих» idempotency-операций | Каждые 5 минут |
| `http_ОчисткаRefreshТокенов` | Удаляет устаревшие refresh-токены | 1 раз в сутки |

В production: включи константу + выстави разумные расписания.

## Безопасность

### HTTPS обязателен

`/auth/login` принимает пароль в Basic-заголовке. Без TLS он улетает в открытом виде. На продакшне — только HTTPS, на Apache конфигурации `<VirtualHost *:443>`.

### CORS

Расширение **не выставляет** CORS-заголовки в ответах HTTP-сервисов (это backend, не его задача). Если фронт на другом домене — выставляй CORS на уровне Apache (см. пример httpd.conf выше).

### Rate limiting

Не встроено. Делается на reverse-proxy (nginx `limit_req`, или Apache `mod_ratelimit`/`mod_qos`). Для `/auth/login` обязательно — иначе brute-force.

Пример nginx:
```nginx
limit_req_zone $binary_remote_addr zone=auth:10m rate=5r/m;

location /tmp_trade_001/hs/auth/login {
    limit_req zone=auth burst=10 nodelay;
    proxy_pass http://apache:80;
}
```

### Ротация секретов

Делается через мастер. Best practice — **раз в 6 месяцев** новый секрет, старый отзываем после переиздания токенов клиентами (или через `expiresIn` access-токенов).

## Бэкап и восстановление

В случае потери базы:
- Справочник `http_HTTPСервисы` восстановится автоматически (синхронизация с метаданными)
- Регистры `http_ЖурналВходящихЗапросов`, `http_ВыданныеRefreshТокены` — если потеряются, ничего страшного (клиенты перелогинятся)
- **Критично:** регистры `http_НастройкиПубликаций` и `http_СекретыRefreshТокенов` — там JWT-секреты. Если потеряются — все выпущенные access-токены станут невалидными, клиенты должны заново сделать /login.

Бэкап секретов отдельно — раз в день экспорт регистров в защищённое место.

## Мониторинг

Минимум — внешний health-check:
```bash
*/1 * * * * curl -sf http://1c.example.com/tmp_trade_001/hs/http/ping || alert "1C HTTP down"
```

Полный — Prometheus exporter + Grafana board. У нас встроенного нет, но можно собирать метрики из `http_ЖурналВходящихЗапросов`:
- p95 ответа per-сервис
- 5xx rate
- 401 rate (детектирование brute-force)
- Среднее `ВремяОбработкиМс`

Подробнее — задачи на будущее.

## Обновление расширения в production

1. **Тестовая база.** Сначала залить `.cfe` в тест-копию УТ, прогнать смоук.
2. **Бэкап.** Снять полный dt с прода **до** обновления.
3. **Окно обслуживания.** Сообщить клиентам, что 5-10 минут будет 503.
4. **Apache stop.** Остановить Apache (новые запросы не примет).
5. **Загрузка.** `LoadCfg` или через Конфигуратор + `UpdateDBCfg`.
6. **Прогон БСП обработчиков.** Если запускался в Конфигураторе — выполнится автоматически.
7. **Apache start.** Запустить Apache.
8. **Smoke.** Прогнать `/http/ping`, `/auth/login` test-юзером.
9. **Готово.** Сообщить клиентам.

В среднем: 5-15 минут даунтайма.

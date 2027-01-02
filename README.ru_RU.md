[English](/README.md) | [فارسی](/README.fa_IR.md) | [العربية](/README.ar_EG.md) | [中文](/README.zh_CN.md) | [Español](/README.es_ES.md) | [Русский](/README.ru_RU.md) | [Türkçe](/README.tr_TR.md)

<p align="center">
  <a href="https://ex-ui.ekho.name/ru/">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="./docs/public/logo-dark.png">
      <img alt="ex-ui" src="./docs/public/logo-light.png" width="180">
    </picture>
  </a>
</p>

<h1 align="center">ex-ui</h1>

<p align="center">
  <a href="https://github.com/ekho/ex-ui/actions/workflows/docs-ci.yml"><img src="https://github.com/ekho/ex-ui/actions/workflows/docs-ci.yml/badge.svg" alt="Docs CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-blue.svg" alt="GPL-3.0"></a>
</p>

**ex-ui** — открытая веб-панель для управления серверами [Xray-core](https://github.com/XTLS/Xray-core). В ней можно настраивать подключения, управлять клиентами и отслеживать трафик на одном или нескольких узлах.

ex-ui — независимый форк [3x-ui](https://github.com/MHSanaei/3x-ui). Исполняемый файл по-прежнему называется `x-ui`.

[Документация](https://ex-ui.ekho.name/ru/docs/) · [Файлы Compose](deploy/compose/) · [Сообщить о проблеме](https://github.com/ekho/ex-ui/issues)

> [!IMPORTANT]
> Этот проект предназначен только для личного использования. Пожалуйста, не используйте его в незаконных целях или в производственной среде.

## Быстрый старт

Для тестирования на Linux amd64 и arm64 доступен только предварительный выпуск [0.1.0-rc.1](https://github.com/ekho/ex-ui/releases/tag/ex-v0.1.0-rc.1). Стабильной версии и нативных архивов нет. В генераторе также можно выбрать сборку из исходников.

Если нужны **PostgreSQL 16**, другой порт или конкретный коммит, **до запуска** воспользуйтесь [генератором команд](https://ex-ui.ekho.name/ru/docs/guide/installation/). Для PostgreSQL нужен OpenSSL. Храните `deploy/compose/.env` в секрете. Переключение проектов не переносит данные между базами.

Для SQLite на чистом сервере выполните команды в пустом каталоге. Нужны curl, sed, grep и Docker Compose v2 или новее.

```bash
mkdir ex-ui &&
mkdir -p ex-ui/deploy/compose &&
cd ex-ui/deploy/compose &&
base=https://raw.githubusercontent.com/ekho/ex-ui/ex-v0.1.0-rc.1/deploy/compose &&
curl -fsSLo template.yaml "$base/compose.yaml" &&
sed 's|^    build: ../..$|    image: ${EX_UI_IMAGE:?Set EX_UI_IMAGE}|' template.yaml > compose.yaml &&
grep -q '^    image:' compose.yaml &&
(
  set -eC
  umask 077
  {
    echo EX_UI_IMAGE=ghcr.io/ekho/ex-ui:0.1.0-rc.1
  } > .env
) &&
docker compose pull &&
docker compose up -d --no-build
```

[Нативная сборка](https://ex-ui.ekho.name/ru/docs/guide/installation/) проверена на Debian 13 ARM64 с SQLite, Node.js 26, Go 1.27.5 и компилятором C. До запуска ограничьте входящие подключения.

### [Первый вход](https://ex-ui.ekho.name/ru/docs/guide/first-login/)

В каталоге `deploy/compose` откройте журнал. В строке `No panel user existed` указаны начальные логин и пароль. Не публикуйте их.

```bash
docker compose logs ex-ui
```

Откройте [панель](http://127.0.0.1:2053/) на том же компьютере или подключитесь через SSH-туннель по инструкции. Смените пароль и проверьте, что Xray запущен. Порты подключений и подписок публикуйте отдельно.

### [Обновление и откат](https://ex-ui.ekho.name/ru/docs/guide/update-uninstall/)

Перед обновлением сохраните образ, базу, тома и конфигурацию. Используйте тот же проект Compose и его настройки. Для отката восстановите образ и соответствующие данные в отдельном проекте. Команда `docker compose down -v` удаляет тома.

## Возможности

- **Многопротокольные входящие подключения** — VLESS, VMess, Trojan, Shadowsocks, WireGuard, AmneziaWG, TUIC v5, Hysteria2, MTProto, HTTP, SOCKS (Mixed), Dokodemo-door / Tunnel и TUN.
- **Современные транспорты и безопасность** — TCP (Raw), mKCP, WebSocket, gRPC, HTTPUpgrade и XHTTP, защищённые с помощью TLS, XTLS и REALITY.
- **Встроенный AmneziaWG** — устойчивый к DPI WireGuard работает прямо в панели на сетевом стеке в пространстве пользователя: без модуля ядра, DKMS и дополнительных пакетов.
- **Нативный TUIC v5** — Go QUIC-сервер работает внутри процесса панели. Трафик маршрутизируется через Xray, а учёт ведётся по клиентам. На сервере доступны BBR и New Reno; CUBIC сохраняется в профиле клиента, но на сервере пока использует New Reno.
- **MTProto-прокси** — секреты FakeTLS, ad-tag и квоты для каждого клиента применяются на лету, не разрывая существующие соединения.
- **Fallback** — обслуживание нескольких протоколов на одном порту (например, VLESS и Trojan на 443) с помощью функции fallback в Xray.
- **Управление по каждому клиенту** — квоты трафика, даты истечения, лимиты IP с исключениями для доверенных адресов, лимиты устройств (HWID), запланированные циклы продления, статус «онлайн» в реальном времени, а также ссылки для общего доступа, QR-коды и подписки в один клик.
- **Статистика трафика** — по каждому входящему, по каждому клиенту и по каждому исходящему, с возможностью сброса.
- **Поддержка нескольких узлов** — управление и масштабирование на несколько серверов из одной панели, включая клонирование входящих на другие узлы.
- **Исходящие подключения и маршрутизация** — WARP, NordVPN, PIA, пользовательские правила маршрутизации, балансировщики нагрузки с переключением между балансировщиками и цепочки исходящих прокси. Встроенные категории geosite и geoip можно просматривать прямо в редакторе правил.
- **Встроенный сервер подписок** — вывод в форматах raw, JSON и Clash, выбираемый автоматически по User-Agent клиента, а также [пользовательские шаблоны страниц](docs/custom-subscription-templates.md).
- **Telegram- и Discord-боты** для удалённого мониторинга и управления.
- **RESTful API** с токенами ограниченной области действия и необязательным сроком действия, а также справочником API внутри панели.
- **Устанавливаемая панель (PWA)** — закрепите ex-ui на рабочем столе или главном экране телефона.
- **Гибкое хранилище** — SQLite (по умолчанию) или PostgreSQL.
- **14 языков интерфейса** с тёмной и светлой темами.
- **Интеграция с Fail2ban** для применения лимитов IP по каждому клиенту.

## Скриншоты

<details>
<summary>Нажмите, чтобы развернуть</summary>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./media/01-overview-dark.png">
  <img alt="Overview" src="./media/01-overview-light.png">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./media/02-add-inbound-dark.png">
  <img alt="Inbounds" src="./media/02-add-inbound-light.png">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./media/03-add-client-dark.png">
  <img alt="Add client" src="./media/03-add-client-light.png">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="./media/05-add-nodes-dark.png">
  <img alt="Configs" src="./media/05-add-nodes-light.png">
</picture>

</details>

## Переменные окружения

| Переменная | Описание | По умолчанию |
| --- | --- | --- |
| `EX_UI_PORT` | Порт на `127.0.0.1` для Docker Compose | `2053` |
| `EX_UI_POSTGRES_PASSWORD` | Пароль встроенного сервиса PostgreSQL 16 | Обязателен для PostgreSQL |
| `XUI_DB_TYPE` | Бэкенд базы данных: `sqlite` или `postgres` | `sqlite` |
| `XUI_DB_DSN` | Строка подключения PostgreSQL (когда `XUI_DB_TYPE=postgres`) | — |
| `XUI_DB_FOLDER` | Каталог для файла базы данных SQLite | `/etc/x-ui` |
| `XUI_DB_MAX_OPEN_CONNS` | Максимум открытых соединений (пул PostgreSQL) | — |
| `XUI_DB_MAX_IDLE_CONNS` | Максимум простаивающих соединений (пул PostgreSQL) | — |
| `XUI_INIT_WEB_BASE_PATH` | Начальный URI-путь для веб-панели | `/` |
| `XUI_ENABLE_FAIL2BAN` | Включить применение лимитов IP на основе Fail2ban | `true` |
| `XUI_LOG_LEVEL` | Уровень логирования (`debug`, `info`, `warning`, `error`) | `info` |
| `XUI_DEBUG` | Включить режим отладки | `false` |
| `XUI_TUNNEL_HEALTH_MONITOR` | Включить монитор состояния туннеля (опрашивает URL и перезапускает xray после многократных сбоев; перезапуск отключает всех клиентов) | `false` |
| `XUI_TUNNEL_HEALTH_PROXY` | Прокси, через который отправляется проба; укажите локальный входящий xray, чтобы проба проверяла туннель (например, `socks5://127.0.0.1:1080`). Пустое значение означает, что проба проверяет только связь с хостом | — |
| `XUI_TUNNEL_HEALTH_URL` | URL, опрашиваемый для проверки состояния туннеля | `https://www.cloudflare.com/cdn-cgi/trace` |
| `XUI_TUNNEL_HEALTH_INTERVAL` | Интервал между пробами | `30s` |
| `XUI_TUNNEL_HEALTH_TIMEOUT` | Таймаут на одну пробу | `10s` |
| `XUI_TUNNEL_HEALTH_FAILURES` | Число последовательных сбоев до запуска перезапуска | `3` |
| `XUI_TUNNEL_HEALTH_COOLDOWN` | Минимальная задержка между последовательными перезапусками | `5m` |
| `NODE_TOKEN_ENCRYPTION` | Шифрование API-токенов узлов при хранении: `off`, `migration` или `required` (без префикса `XUI_`) | `off` |
| `XUI_NODE_TOKEN_KEY_FILE` | JSON-связка ключей (режим `0600`) с идентификатором активного ключа и 32-байтными ключами в base64 | `/etc/x-ui/node_token_key.json` |
| `XUI_NODE_TOKEN_KEY` | Один 32-байтный ключ в base64; используется, только если файл ключей не удалось загрузить | — |

Полный список — в [справочнике переменных окружения](https://ex-ui.ekho.name/ru/docs/reference/env-vars/).

## Поддерживаемые языки

Интерфейс панели доступен на 14 языках:

English · فارسی · العربية · 中文（简体） · 中文（繁體） · Español · Русский · Українська · Türkçe · Tiếng Việt · 日本語 · Bahasa Indonesia · Português (Brasil) · Slovenčina

## Участие в разработке

Перед созданием задачи или pull request прочитайте [руководство для участников](/CONTRIBUTING.md).

## Особая благодарность

- [alireza0](https://github.com/alireza0/)

## Благодарности

- [Iran v2ray rules](https://github.com/FDeghy/Iran-v2ray-rules) (Лицензия: **GPL-3.0**): _Улучшенные правила маршрутизации для v2ray/xray и v2ray/xray-clients со встроенными иранскими доменами и фокусом на безопасность и блокировку рекламы._
- [Russia v2ray rules](https://github.com/runetfreedom/russia-v2ray-rules-dat) (Лицензия: **GPL-3.0**): _Этот репозиторий содержит автоматически обновляемые правила маршрутизации V2Ray на основе данных о заблокированных доменах и адресах в России._

## Инструменты сообщества

Инструменты и интеграции, созданные сообществом вокруг 3x-ui. Совместимость с ex-ui не проверялась.

- [terraform-provider-3x-ui](https://github.com/batonogov/terraform-provider-threexui) (Лицензия: **MIT**): _Управление входящими, клиентами, настройками панели и конфигурацией Xray через код с помощью Terraform / OpenTofu._
- [3X-UI Manager](https://github.com/yukh975/3X-UI-Manager) (Лицензия: **MIT**): _Нативный Android-клиент для 3x-ui — дашборд, входящие, клиенты с QR, узлы и управление несколькими панелями. Доступен в F-Droid._
- [3x-ui-exporter](https://github.com/nike38rus/3x-ui-exporter) (Лицензия: **MIT**): _Лёгкий экспортер Prometheus и дашборд Grafana для 3x-ui и Xray Core — трафик в реальном времени, активные клиенты, открытые сокеты, балансировщики и состояние задержек._
- [xui-rs](https://github.com/LineGM/xui-rs) (Лицензия: **Unlicense**): _Асинхронный SDK для Rust с типизированным API для управления клиентами и входящими подключениями. Поддерживает события WebSocket._

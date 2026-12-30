# Входные данные образа ex-ui

[Dockerfile](../../Dockerfile) закрепляет индексы базовых образов Node.js, Go и
Alpine по digest. В метке `io.github.ekho.ex-ui.upstream.revision` хранится
коммит 3x-ui. При синхронизации сверяйте его с [версией базы](../../internal/config/version).
Инструкции по передаче версии ex-ui и ревизии есть в [руководстве по сборке](../../docs/ex-ui-build.md).

## Как обновить зависимости

1. Для базовых образов проверьте `docker buildx imagetools inspect <образ:тег>`.
   Запишите digest всего индекса. Проверьте перечень архитектур. Фронтенд
   собирается на платформе сборщика, Go и Alpine нужны для каждой целевой платформы.
2. Для [Xray](https://github.com/XTLS/Xray-core/releases),
   [mtg-multi](https://github.com/MHSanaei/mtg-multi/releases)
   и [геоданных](https://github.com/Loyalsoldier/v2ray-rules-dat/releases)
   выберите конкретные выпуски. Скачайте файлы, сопоставьте SHA256 с digest
   соответствующего файла в GitHub Releases. Обновите [downloads.lock](downloads.lock)
   для всех платформ вместе. Первая колонка задаёт компонент и архитектуру,
   вторая — SHA256, третья — URL. `DockerInit.sh` использует этот же файл
   при запуске вне Docker.
3. Для Alpine используйте подписанные репозитории из `/etc/apk/repositories`
   закреплённого образа. Чтобы получить список изменений, выполните в чистых
   контейнерах соответствующих базовых образов команды ниже. Сверьте все
   установки и обновления, включая транзитивные зависимости, с
   [builder.apk.lock](builder.apk.lock) и [runtime.apk.lock](runtime.apk.lock).
   В каждом файле одна строка `имя=версия-релиз` на пакет.
4. Для действий в CI и ручных сборках проверьте исходный репозиторий и коммит
   выбранного выпуска. Обновите полный SHA в `uses` и комментарий рядом.
   Все изменения входных данных проходят через PR.

```sh
# Go
apk add --no-cache --simulate build-base gcc curl unzip
# Alpine
apk add --no-cache --simulate ca-certificates tzdata fail2ban bash curl openssl
```

Если дистрибутив удалил версию пакета или больше недоступен файл выпуска,
сборка остановится. Проверяйте доступность и обновляйте версии через PR.
Файлы фиксируют выбор зависимостей, но не архивируют их и не гарантируют
побайтового совпадения двух сборок.

## Проверка без публикации

Из корня репозитория в чистой рабочей копии с Docker BuildKit, Go, Bash, zip,
unzip и sha256sum выполните на amd64 или arm64

```sh
set -eu
go test ./deploy/image ./internal/config ./internal/util/version
bash deploy/image/test-downloads.sh
rev=$(git rev-parse HEAD)
id=$(mktemp)
docker build --build-arg BUILD_COMMIT="$rev" \
  --build-arg BUILD_DATE="$(date -u +%Y-%m-%dT%H:%M:%SZ)" --iidfile "$id" .
bash deploy/image/smoke.sh "$(cat "$id")" "$rev"
rm "$id"
```

Проверка запуска использует временный контейнер без внешней сети и опубликованных
портов. Она проверяет ответ панели, версии ex-ui и Xray, ревизию и наличие
исполняемого mtg-multi. Полную проверку обновления и восстановления выполняют
отдельно перед выпуском. Ручные сборки архивов и OCI остаются артефактами Actions.

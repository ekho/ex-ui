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
   [GeoIP](https://github.com/v2fly/geoip/releases) и [DLC](https://github.com/v2fly/domain-list-community/releases)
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

## Геоданные Docker

В образе лежат неизменённые V2Fly GeoIP и Domain List Community (DLC).
Файл dlc.dat установлен под именем geosite.dat. Сверяйте обе контрольные
суммы и [уведомления](geodata/NOTICE) при обновлении. В образе они находятся
в /app/licenses/geodata/. Для нового тома запуск без сети копирует базы из
/app/bin в /etc/x-ui/geodata. При пересоздании контейнера сохранённые файлы
имеют приоритет. Явные XRAY_LOCATION_ASSET, xray.location.asset или
XUI_BIN_FOLDER оставляют управление каталогом оператору.

### Перенос со старого Docker-образа

Файлы внутри старого контейнера могут исчезнуть при его удалении. До
пересоздания остановите обновления, сделайте резервную копию тома и БД,
затем перенесите весь комплект .dat из старого каталога. Для стандартного
размещения и сервиса Compose 3xui выполните в каталоге проекта

```sh
docker compose exec -T 3xui sh -eu -c '
    dir=/etc/x-ui/geodata
    test ! -e "$dir"
    stage=$(mktemp -d /etc/x-ui/.geodata.XXXXXX)
    cp /app/bin/*.dat "$stage/"
    test -s "$stage/geoip.dat"
    test -s "$stage/geosite.dat"
    mv "$stage" "$dir"
'
```

Если каталог уже существует, сначала сопоставьте его содержимое с активными
файлами. Для внешних каталогов используйте фактические пути. Проверьте копию
установки с новой версией Xray до остановки старой. В частности, geoip:telegram
и geosite:gfw отсутствуют в комплекте V2Fly. Если старые базы недоступны и
конфигурация несовместима, восстановите их из резервной копии. Для отката
верните предыдущий образ и соответствующую копию тома и БД.

Специальные подсети, которых нет в PRIVATE из V2Fly, добавляются при генерации
блокирующих правил панели и freedom. Сохранённый шаблон не изменяется.

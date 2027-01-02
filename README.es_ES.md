[English](/README.md) | [فارسی](/README.fa_IR.md) | [العربية](/README.ar_EG.md) | [中文](/README.zh_CN.md) | [Español](/README.es_ES.md) | [Русский](/README.ru_RU.md) | [Türkçe](/README.tr_TR.md)

<p align="center">
  <a href="https://ex-ui.ekho.name/">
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

**ex-ui** es un panel de control web avanzado y de código abierto para gestionar servidores [Xray-core](https://github.com/XTLS/Xray-core). Ofrece una interfaz limpia y multilingüe para desplegar, configurar y monitorear una amplia gama de protocolos de proxy y VPN — desde un único VPS hasta despliegues multinodo.

ex-ui es una bifurcación independiente de [3x-ui](https://github.com/MHSanaei/3x-ui). El ejecutable conserva el nombre `x-ui`.

[Documentación en inglés](https://ex-ui.ekho.name/docs/) · [Archivos de Compose](deploy/compose/) · [Informar de un problema](https://github.com/ekho/ex-ui/issues)

> [!IMPORTANT]
> Este proyecto está destinado únicamente al uso personal. Por favor, no lo uses para fines ilegales ni en un entorno de producción.

## Inicio Rápido

Solo está disponible la versión preliminar [0.1.0-rc.1](https://github.com/ekho/ex-ui/releases/tag/ex-v0.1.0-rc.1) para pruebas en Linux amd64 y arm64. No hay versión estable ni archivos de instalación nativos. El generador también permite compilar desde el código fuente.

Si prefieres **PostgreSQL 16**, otro puerto o un commit concreto, usa el [generador de comandos](https://ex-ui.ekho.name/docs/guide/installation/) antes de empezar. PostgreSQL requiere OpenSSL para la configuración inicial. Protege el archivo `deploy/compose/.env`. Cambiar de proyecto no migra los datos entre bases de datos.

Para SQLite en un equipo nuevo, usa un directorio vacío con curl, sed, grep y Docker Compose v2 o posterior.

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

La [compilación nativa](https://ex-ui.ekho.name/docs/guide/installation/) se probó en Debian 13 ARM64 con SQLite, Node.js 26, Go 1.27.5 y un compilador de C. Restringe las conexiones entrantes antes del arranque.

### [Primer acceso](https://ex-ui.ekho.name/docs/guide/first-login/)

Desde `deploy/compose`, consulta los registros y busca el usuario y la contraseña iniciales en la línea que contiene `No panel user existed`. No compartas estos datos.

```bash
docker compose logs ex-ui
```

Abre el [panel](http://127.0.0.1:2053/) en el mismo equipo o usa el túnel SSH descrito en la guía. Cambia la contraseña y comprueba que Xray esté en marcha. Publica por separado los puertos de entrada y de suscripciones.

### [Actualización y reversión](https://ex-ui.ekho.name/docs/guide/update-uninstall/)

Guarda la imagen, la base de datos, los volúmenes y la configuración antes de actualizar. Conserva el proyecto y el entorno de Compose. Para volver a la versión anterior, restaura la imagen y sus datos en otro proyecto. El comando `docker compose down -v` elimina los volúmenes.

## Características

- **Entradas multiprotocolo** — VLESS, VMess, Trojan, Shadowsocks, WireGuard, AmneziaWG, TUIC v5, Hysteria2, MTProto, HTTP, SOCKS (Mixed), Dokodemo-door / Tunnel y TUN.
- **Transportes y seguridad modernos** — TCP (Raw), mKCP, WebSocket, gRPC, HTTPUpgrade y XHTTP, protegidos con TLS, XTLS y REALITY.
- **AmneziaWG integrado** — WireGuard resistente al DPI se ejecuta dentro del panel sobre una pila de red en espacio de usuario, sin módulo del kernel, DKMS ni paquetes adicionales que instalar.
- **TUIC v5 integrado** — Proxy de alto rendimiento basado en QUIC con medición de tráfico mediante retransmisión UDP nativa, handshakes 0-RTT y control de congestión BBR.
- **Proxies MTProto** — secretos FakeTLS, ad-tags y cuotas por cliente, aplicados en caliente sin cortar las conexiones existentes.
- **Fallbacks** — sirve varios protocolos en un solo puerto (p. ej. VLESS y Trojan en el 443) usando la función de fallback de Xray.
- **Gestión por cliente** — cuotas de tráfico, fechas de caducidad, límites de IP con exenciones para direcciones de confianza, límites de dispositivos (HWID), ciclos de renovación programados, estado en línea en tiempo real y enlaces de compartición, códigos QR y suscripciones con un solo clic.
- **Estadísticas de tráfico** — por entrada, por cliente y por salida, con controles de reinicio.
- **Soporte multinodo** — gestiona y escala a través de varios servidores desde un único panel, incluida la clonación de entradas en otros nodos.
- **Salida y enrutamiento** — WARP, NordVPN, PIA, reglas de enrutamiento personalizadas, balanceadores de carga con conmutación por error entre balanceadores y encadenamiento de proxy de salida. Las categorías geosite y geoip incluidas se pueden explorar directamente desde el editor de reglas.
- **Servidor de suscripción integrado** — salida raw, JSON y Clash, seleccionada automáticamente según el User-Agent del cliente, además de [plantillas de página personalizables](docs/custom-subscription-templates.md).
- **Bots de Telegram y Discord** para monitorización y gestión remotas.
- **API RESTful** con tokens de alcance limitado y caducidad opcional, y una referencia de la API dentro del panel.
- **Panel instalable (PWA)** — ancla ex-ui al escritorio o a la pantalla de inicio del móvil.
- **Almacenamiento flexible** — SQLite (predeterminado) o PostgreSQL.
- **14 idiomas de interfaz** con temas oscuro y claro.
- **Integración con Fail2ban** para aplicar límites de IP por cliente.

## Capturas de pantalla

<details>
<summary>Haz clic para expandir</summary>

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

## Variables de Entorno

| Variable | Descripción | Predeterminado |
| --- | --- | --- |
| `EX_UI_PORT` | Puerto del host en `127.0.0.1` para Docker Compose | `2053` |
| `EX_UI_POSTGRES_PASSWORD` | Contraseña del servicio PostgreSQL 16 incluido | Obligatoria para PostgreSQL |
| `XUI_DB_TYPE` | Backend de base de datos: `sqlite` o `postgres` | `sqlite` |
| `XUI_DB_DSN` | Cadena de conexión de PostgreSQL (cuando `XUI_DB_TYPE=postgres`) | — |
| `XUI_DB_FOLDER` | Directorio del archivo de base de datos SQLite | `/etc/x-ui` |
| `XUI_DB_MAX_OPEN_CONNS` | Máximo de conexiones abiertas (pool de PostgreSQL) | — |
| `XUI_DB_MAX_IDLE_CONNS` | Máximo de conexiones inactivas (pool de PostgreSQL) | — |
| `XUI_INIT_WEB_BASE_PATH` | La ruta URI inicial para el panel web | `/` |
| `XUI_ENABLE_FAIL2BAN` | Habilitar la aplicación de límites de IP basada en Fail2ban | `true` |
| `XUI_LOG_LEVEL` | Nivel de registro (`debug`, `info`, `warning`, `error`) | `info` |
| `XUI_DEBUG` | Habilitar el modo de depuración | `false` |
| `XUI_TUNNEL_HEALTH_MONITOR` | Habilitar el monitor de salud del túnel (sondea una URL y reinicia xray tras fallos repetidos; un reinicio desconecta a todos los clientes) | `false` |
| `XUI_TUNNEL_HEALTH_PROXY` | Proxy a través del cual se envía el sondeo; apúntalo a una entrada local de xray para que el sondeo pruebe el túnel (p. ej. `socks5://127.0.0.1:1080`). Vacío significa que el sondeo solo comprueba la conectividad del host | — |
| `XUI_TUNNEL_HEALTH_URL` | URL sondeada para verificar la salud del túnel | `https://www.cloudflare.com/cdn-cgi/trace` |
| `XUI_TUNNEL_HEALTH_INTERVAL` | Intervalo entre sondeos | `30s` |
| `XUI_TUNNEL_HEALTH_TIMEOUT` | Tiempo de espera por sondeo | `10s` |
| `XUI_TUNNEL_HEALTH_FAILURES` | Fallos consecutivos antes de que se active un reinicio | `3` |
| `XUI_TUNNEL_HEALTH_COOLDOWN` | Retardo mínimo entre reinicios consecutivos | `5m` |
| `NODE_TOKEN_ENCRYPTION` | Cifrado en reposo de los tokens de API de los nodos: `off`, `migration` o `required` (sin el prefijo `XUI_`) | `off` |
| `XUI_NODE_TOKEN_KEY_FILE` | Llavero JSON (modo `0600`) con el id de la clave activa y sus claves de 32 bytes en base64 | `/etc/x-ui/node_token_key.json` |
| `XUI_NODE_TOKEN_KEY` | Una única clave de 32 bytes en base64, usada solo si no se puede cargar el archivo de claves | — |

La lista completa está en la [referencia de variables de entorno](https://ex-ui.ekho.name/docs/reference/env-vars/).

## Idiomas Compatibles

La interfaz del panel está disponible en 14 idiomas:

English · فارسی · العربية · 中文（简体） · 中文（繁體） · Español · Русский · Українська · Türkçe · Tiếng Việt · 日本語 · Bahasa Indonesia · Português (Brasil) · Slovenčina

## Contribuir

Las contribuciones son bienvenidas. Por favor, lee la [Guía de contribución](/CONTRIBUTING.md) antes de abrir una incidencia (issue) o una solicitud de incorporación (pull request).

## Un Agradecimiento Especial a

- [alireza0](https://github.com/alireza0/)

## Reconocimientos

- [Iran v2ray rules](https://github.com/FDeghy/Iran-v2ray-rules) (Licencia: **GPL-3.0**): _Reglas de enrutamiento mejoradas para v2ray/xray y v2ray/xray-clients con dominios iraníes incorporados y un enfoque en seguridad y bloqueo de anuncios._
- [Russia v2ray rules](https://github.com/runetfreedom/russia-v2ray-rules-dat) (Licencia: **GPL-3.0**): _Este repositorio contiene reglas de enrutamiento V2Ray actualizadas automáticamente basadas en datos de dominios y direcciones bloqueadas en Rusia._

## Herramientas de la Comunidad

Herramientas e integraciones construidas por la comunidad alrededor de 3x-ui. No se ha comprobado la compatibilidad con ex-ui.

- [terraform-provider-3x-ui](https://github.com/batonogov/terraform-provider-threexui) (Licencia: **MIT**): _Gestiona inbounds, clientes, configuración del panel y configuración de Xray como código con Terraform / OpenTofu._
- [3X-UI Manager](https://github.com/yukh975/3X-UI-Manager) (Licencia: **MIT**): _Cliente nativo de Android para 3x-ui — panel de control, inbounds, clientes con compartición por QR, nodos y gestión de múltiples paneles. Disponible en F-Droid._
- [3x-ui-exporter](https://github.com/nike38rus/3x-ui-exporter) (Licencia: **MIT**): _Exportador ligero de Prometheus y panel de Grafana para 3x-ui y Xray Core — tráfico en tiempo real, clientes activos, sockets abiertos, balanceadores y estado de latencia._
- [xui-rs](https://github.com/LineGM/xui-rs) (Licencia: **Unlicense**): _SDK asíncrono y tipado para Rust que permite gestionar clientes e inbounds y recibir eventos por WebSocket._

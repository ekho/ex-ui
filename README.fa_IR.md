[English](/README.md) | [فارسی](/README.fa_IR.md) | [العربية](/README.ar_EG.md) | [中文](/README.zh_CN.md) | [Español](/README.es_ES.md) | [Русский](/README.ru_RU.md) | [Türkçe](/README.tr_TR.md)

<p align="center">
  <a href="https://ex-ui.ekho.name/fa/">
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

**ex-ui** یک پنل کنترل وب پیشرفته و متن‌باز برای مدیریت سرورهای [Xray-core](https://github.com/XTLS/Xray-core) است. این پنل یک رابط کاربری تمیز و چندزبانه برای استقرار، پیکربندی و نظارت بر طیف گسترده‌ای از پروتکل‌های پراکسی و VPN ارائه می‌دهد — از یک VPS تکی تا استقرارهای چندنودی.

پروژهٔ ex-ui یک انشعاب مستقل از [3x-ui](https://github.com/MHSanaei/3x-ui) است. نام فایل اجرایی همچنان `x-ui` است.

[مستندات](https://ex-ui.ekho.name/fa/docs/) · [فایل‌های Compose](deploy/compose/) · [گزارش مشکل](https://github.com/ekho/ex-ui/issues)

> [!IMPORTANT]
> این پروژه فقط برای استفاده‌ی شخصی در نظر گرفته شده است. لطفاً از آن برای اهداف غیرقانونی یا در محیط تولید (production) استفاده نکنید.

## شروع سریع

برای آزمایش روی Linux amd64 و arm64 فقط پیش‌انتشار [0.1.0-rc.1](https://github.com/ekho/ex-ui/releases/tag/ex-v0.1.0-rc.1) در دسترس است. نسخهٔ پایدار و بایگانی نصب بومی موجود نیست. مولد فرمان از ساخت با کد منبع هم پشتیبانی می‌کند.

اگر **PostgreSQL 16**، درگاه دیگری یا کامیت مشخصی می‌خواهید، پیش از اجرا از [مولد دستورها](https://ex-ui.ekho.name/fa/docs/guide/installation/) استفاده کنید. برای راه‌اندازی PostgreSQL به OpenSSL نیاز دارید. فایل `deploy/compose/.env` را محرمانه نگه دارید. با تغییر پروژه داده‌ها بین پایگاه‌های داده منتقل نمی‌شوند.

برای SQLite روی میزبان تازه در پوشه‌ای خالی از curl، sed، grep و Docker Compose نسخهٔ ۲ یا بالاتر استفاده کنید.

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

[ساخت بومی](https://ex-ui.ekho.name/fa/docs/guide/installation/) روی Debian 13 ARM64 با SQLite، ‏Node.js 26، ‏Go 1.27.5 و کامپایلر C آزمایش شده است. پیش از اجرا اتصال‌های ورودی را محدود کنید.

### [اولین ورود](https://ex-ui.ekho.name/fa/docs/guide/first-login/)

در پوشهٔ `deploy/compose` گزارش‌ها را ببینید. نام کاربری و رمز عبور اولیه در خط حاوی `No panel user existed` قرار دارند. آن‌ها را منتشر نکنید.

```bash
docker compose logs ex-ui
```

روی همان دستگاه [پنل](http://127.0.0.1:2053/) را باز کنید یا طبق راهنما از تونل SSH استفاده کنید. رمز عبور را تغییر دهید و از اجرای Xray مطمئن شوید. درگاه‌های ورودی و اشتراک را جداگانه منتشر کنید.

### [به‌روزرسانی و بازگشت](https://ex-ui.ekho.name/fa/docs/guide/update-uninstall/)

قبل از به‌روزرسانی، از ایمیج، پایگاه داده، والیوم‌ها و تنظیمات نسخهٔ پشتیبان بگیرید. از همان پروژه و محیط Compose استفاده کنید. برای بازگشت، ایمیج و داده‌های متناظر را در پروژه‌ای جداگانه بازیابی کنید. دستور `docker compose down -v` والیوم‌ها را حذف می‌کند.

## ویژگی‌ها

- **اینباندهای چندپروتکلی** — VLESS، VMess، Trojan، Shadowsocks، WireGuard، AmneziaWG، TUIC v5، Hysteria2، MTProto، HTTP، SOCKS (Mixed)، Dokodemo-door / Tunnel و TUN.
- **ترنسپورت‌ها و امنیت مدرن** — TCP (Raw)، mKCP، WebSocket، gRPC، HTTPUpgrade و XHTTP، ایمن‌شده با TLS، XTLS و REALITY.
- **‏AmneziaWG داخلی** — نسخه‌ی مقاوم در برابر DPI از WireGuard مستقیماً درون پنل و روی یک پشته‌ی شبکه‌ی فضای کاربر اجرا می‌شود؛ بدون ماژول کرنل، DKMS یا بسته‌های اضافی.
- **‏TUIC v5 داخلی** — پراکسی با کارایی بالا مبتنی بر QUIC با اندازه‌گیری بومی ترافیک رله UDP، دست‌دادن‌های 0-RTT و کنترل ازدحام BBR.
- **پراکسی‌های MTProto** — سکرت‌های FakeTLS، ad-tag و سهمیه‌ها به‌ازای هر کلاینت، که به‌صورت زنده و بدون قطع اتصال‌های موجود اعمال می‌شوند.
- **فال‌بک (Fallback)** — ارائه‌ی چند پروتکل روی یک پورت واحد (مثلاً VLESS و Trojan روی پورت 443) با استفاده از قابلیت fallback در Xray.
- **مدیریت به‌ازای هر کلاینت** — سهمیه‌ی ترافیک، تاریخ انقضا، محدودیت IP با امکان استثنا کردن آدرس‌های مورد اعتماد، محدودیت دستگاه (HWID)، چرخه‌های تمدید زمان‌بندی‌شده، وضعیت آنلاینِ زنده و لینک‌های اشتراک‌گذاری، کدهای QR و سابسکریپشن‌ها با یک کلیک.
- **آمار ترافیک** — به‌ازای هر اینباند، هر کلاینت و هر اوتباند، همراه با کنترل بازنشانی (reset).
- **پشتیبانی از چند نود** — مدیریت و مقیاس‌دهی روی چندین سرور از یک پنل واحد، از جمله کلون‌کردن اینباندها روی نودهای دیگر.
- **اوتباند و مسیریابی** — WARP، NordVPN، PIA، قوانین مسیریابی سفارشی، متعادل‌کننده‌های بار (load balancer) با فال‌بک بین متعادل‌کننده‌ها و زنجیره‌کردن پراکسی اوتباند. دسته‌بندی‌های geosite و geoip همراه‌شده مستقیماً از ویرایشگر قوانین قابل مرور هستند.
- **سرور سابسکریپشن داخلی** — خروجی raw، JSON و Clash که بر پایه‌ی User-Agent کلاینت به‌صورت خودکار انتخاب می‌شود، به‌همراه [قالب‌های صفحه‌ی سفارشی](docs/custom-subscription-templates.md).
- **ربات‌های تلگرام و دیسکورد** برای نظارت و مدیریت از راه دور.
- **‏RESTful API** با توکن‌های محدودشده (scoped) و دارای انقضای اختیاری، به‌همراه مرجع API درون‌پنل.
- **پنل قابل نصب (PWA)** — ex-ui را به دسکتاپ یا صفحه‌ی اصلی گوشی خود سنجاق کنید.
- **ذخیره‌سازی منعطف** — SQLite (پیش‌فرض) یا PostgreSQL.
- **‏۱۴ زبان رابط کاربری** با تم‌های تیره و روشن.
- **یکپارچگی با Fail2ban** برای اعمال محدودیت IP به‌ازای هر کلاینت.

## اسکرین‌شات‌ها

<details>
<summary>برای باز شدن کلیک کنید</summary>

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

## متغیرهای محیطی

| متغیر | توضیحات | پیش‌فرض |
| --- | --- | --- |
| `EX_UI_PORT` | درگاه میزبان روی `127.0.0.1` در Docker Compose | `2053` |
| `EX_UI_POSTGRES_PASSWORD` | رمز عبور سرویس PostgreSQL 16 در Compose | برای PostgreSQL الزامی است |
| `XUI_DB_TYPE` | بک‌اند پایگاه‌داده: `sqlite` یا `postgres` | `sqlite` |
| `XUI_DB_DSN` | رشته‌ی اتصال PostgreSQL (وقتی `XUI_DB_TYPE=postgres`) | — |
| `XUI_DB_FOLDER` | پوشه‌ی فایل پایگاه‌داده‌ی SQLite | `/etc/x-ui` |
| `XUI_DB_MAX_OPEN_CONNS` | حداکثر اتصالات باز (استخر PostgreSQL) | — |
| `XUI_DB_MAX_IDLE_CONNS` | حداکثر اتصالات بی‌کار (استخر PostgreSQL) | — |
| `XUI_INIT_WEB_BASE_PATH` | مسیر URI اولیه برای پنل وب | `/` |
| `XUI_ENABLE_FAIL2BAN` | فعال‌سازی اعمال محدودیت IP مبتنی بر Fail2ban | `true` |
| `XUI_LOG_LEVEL` | سطح گزارش‌گیری (`debug`، `info`، `warning`، `error`) | `info` |
| `XUI_DEBUG` | فعال‌سازی حالت دیباگ | `false` |
| `XUI_TUNNEL_HEALTH_MONITOR` | فعال‌سازی پایشگر سلامت تونل (یک URL را پروب می‌کند و پس از خطاهای مکرر، xray را ری‌استارت می‌کند؛ یک ری‌استارت همه‌ی کلاینت‌ها را قطع می‌کند) | `false` |
| `XUI_TUNNEL_HEALTH_PROXY` | پراکسی‌ای که پروب از طریق آن ارسال می‌شود؛ آن را به یک اینباند محلی xray اشاره دهید تا پروب خودِ تونل را آزمایش کند (مثلاً `socks5://127.0.0.1:1080`). خالی بودن یعنی پروب فقط اتصال به هاست را بررسی می‌کند | — |
| `XUI_TUNNEL_HEALTH_URL` | URL ای که برای سلامت تونل پروب می‌شود | `https://www.cloudflare.com/cdn-cgi/trace` |
| `XUI_TUNNEL_HEALTH_INTERVAL` | فاصله‌ی زمانی بین پروب‌ها | `30s` |
| `XUI_TUNNEL_HEALTH_TIMEOUT` | مهلت زمانی هر پروب | `10s` |
| `XUI_TUNNEL_HEALTH_FAILURES` | تعداد خطاهای متوالی پیش از آن‌که یک ری‌استارت فعال شود | `3` |
| `XUI_TUNNEL_HEALTH_COOLDOWN` | حداقل تأخیر بین ری‌استارت‌های متوالی | `5m` |
| `NODE_TOKEN_ENCRYPTION` | رمزگذاری توکن‌های API نود در حالت سکون: `off`، `migration` یا `required` (بدون پیشوند `XUI_`) | `off` |
| `XUI_NODE_TOKEN_KEY_FILE` | حلقه‌کلید JSON (با دسترسی `0600`) شامل شناسه‌ی کلید فعال و کلیدهای ۳۲ بایتی base64 | `/etc/x-ui/node_token_key.json` |
| `XUI_NODE_TOKEN_KEY` | یک کلید ۳۲ بایتی base64 که تنها در صورت بارگذاری‌نشدن فایل کلید استفاده می‌شود | — |

فهرست کامل در [مرجع متغیرهای محیطی](https://ex-ui.ekho.name/fa/docs/reference/env-vars/) موجود است.

## زبان‌های پشتیبانی‌شده

رابط کاربری پنل به ۱۴ زبان در دسترس است:

English · فارسی · العربية · 中文（简体） · 中文（繁體） · Español · Русский · Українська · Türkçe · Tiếng Việt · 日本語 · Bahasa Indonesia · Português (Brasil) · Slovenčina

## مشارکت

از مشارکت‌ها استقبال می‌شود. لطفاً پیش از باز کردن issue یا pull request، [راهنمای مشارکت](/CONTRIBUTING.md) را مطالعه کنید.

## تشکر ویژه از

- [alireza0](https://github.com/alireza0/)

## قدردانی

- [Iran v2ray rules](https://github.com/FDeghy/Iran-v2ray-rules) (مجوز: **GPL-3.0**): _قوانین مسیریابی بهبود یافته v2ray/xray و v2ray/xray-clients با دامنه‌های ایرانی داخلی و تمرکز بر امنیت و مسدود کردن تبلیغات._
- [Russia v2ray rules](https://github.com/runetfreedom/russia-v2ray-rules-dat) (مجوز: **GPL-3.0**): _این مخزن شامل قوانین مسیریابی V2Ray به‌روزرسانی شده خودکار بر اساس داده‌های دامنه‌ها و آدرس‌های مسدود شده در روسیه است._

## ابزارهای جامعه

ابزارها و یکپارچه‌سازی‌هایی که توسط جامعه پیرامون 3x-ui ساخته شده‌اند. سازگاری این ابزارها با ex-ui بررسی نشده است.

- [terraform-provider-3x-ui](https://github.com/batonogov/terraform-provider-threexui) (مجوز: **MIT**): _مدیریت اینباندها، کلاینت‌ها، تنظیمات پنل و پیکربندی Xray به‌صورت کد با Terraform / OpenTofu._
- [3X-UI Manager](https://github.com/yukh975/3X-UI-Manager) (مجوز: **MIT**): _کلاینت بومی اندروید برای 3x-ui — داشبورد، اینباندها، کلاینت‌ها با اشتراک‌گذاری QR، نودها و مدیریت چند پنل. در F-Droid در دسترس است._
- [3x-ui-exporter](https://github.com/nike38rus/3x-ui-exporter) (مجوز: **MIT**): _اکسپورتر سبک Prometheus و داشبورد Grafana برای 3x-ui و Xray Core — نرخ ترافیک لحظه‌ای، کلاینت‌های فعال، سوکت‌های باز، بالانسرها و وضعیت تأخیر._
- [xui-rs](https://github.com/LineGM/xui-rs) (مجوز: **Unlicense**): _کیت توسعهٔ نرم‌افزار ناهمگام Rust با نوع‌دهی ایستا برای مدیریت کلاینت‌ها و اینباندها و دریافت رویدادها از طریق WebSocket._

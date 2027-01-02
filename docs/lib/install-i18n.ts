import type { Locale } from './i18n';

const en = {
  quick: 'Quick start',
  title: 'Installation commands',
  configure: 'Configure',
  collapse: 'Collapse',
  method: 'Installation',
  image: 'Compose · GHCR image',
  source: 'Compose · build from source',
  preview:
    'Preview for testing. Linux amd64 or arm64, Docker Compose v2+, curl, sed and grep. Use an empty directory on a fresh host.',
  native: 'Native',
  database: 'Database',
  revision: 'Revision',
  commit: 'Commit',
  port: 'Panel port',
  login: 'First login',
  copy: 'Copy',
  copied: 'Copied',
  failed: 'Select and copy the commands manually.',
  invalidPort: 'Enter a port from 1 to 65535 without leading zeros.',
  invalidCommit: 'Enter the full 40-character hexadecimal commit SHA.',
  requirements:
    'Use Debian 13 ARM64 with Git, Node.js 26 and Go 1.27.5. Restrict incoming connections before starting. The panel listens beyond localhost.',
  postgres: 'Install OpenSSL first. The password is generated locally and saved in .env.',
  guide: 'Installation guide',
};

const messages: Record<Locale, typeof en> = {
  en,
  ru: {
    quick: 'Быстрый запуск',
    title: 'Команды установки',
    configure: 'Настроить',
    collapse: 'Свернуть',
    method: 'Установка',
    image: 'Compose · образ GHCR',
    source: 'Compose · из исходников',
    preview:
      'Предварительный выпуск для тестирования. Нужны Linux amd64 или arm64, Docker Compose v2+, curl, sed и grep. Запускайте в пустом каталоге на чистом сервере.',
    native: 'Нативная',
    database: 'База данных',
    revision: 'Ревизия',
    commit: 'Коммит',
    port: 'Порт панели',
    login: 'Первый вход',
    copy: 'Копировать',
    copied: 'Скопировано',
    failed: 'Выделите и скопируйте команды вручную.',
    invalidPort: 'Введите порт от 1 до 65535 без ведущих нулей.',
    invalidCommit: 'Введите полный SHA коммита из 40 шестнадцатеричных символов.',
    requirements:
      'Нужны Debian 13 ARM64, Git, Node.js 26 и Go 1.27.5. До запуска ограничьте входящие подключения. Панель доступна за пределами localhost.',
    postgres: 'Сначала установите OpenSSL. Пароль создаётся локально и сохраняется в .env.',
    guide: 'Руководство по установке',
  },
  zh: {
    quick: '快速开始',
    title: '安装命令',
    configure: '配置',
    collapse: '收起',
    method: '安装方式',
    image: 'Compose · GHCR 镜像',
    source: 'Compose · 源码构建',
    preview:
      '预发布版，仅供测试。请在 Linux amd64 或 arm64 上安装 Docker Compose v2+、curl、sed 和 grep，在新主机的空目录中运行。',
    native: '原生安装',
    database: '数据库',
    revision: '代码版本',
    commit: '指定提交',
    port: '面板端口',
    login: '首次登录',
    copy: '复制',
    copied: '已复制',
    failed: '请手动选择并复制命令。',
    invalidPort: '请输入 1 到 65535 之间的端口号，不要以零开头。',
    invalidCommit: '请输入由 40 个十六进制字符组成的完整提交 SHA。',
    requirements:
      '需要 Debian 13 ARM64、Git、Node.js 26 和 Go 1.27.5。面板也会监听本机以外的连接，请在启动前限制入站访问。',
    postgres: '请先安装 OpenSSL。密码将在本地生成并保存到 .env 文件。',
    guide: '安装指南',
  },
  fa: {
    quick: 'شروع سریع',
    title: 'دستورهای نصب',
    configure: 'تنظیمات',
    collapse: 'جمع کردن',
    method: 'روش نصب',
    image: 'Compose · تصویر GHCR',
    source: 'Compose · ساخت از منبع',
    preview:
      'نسخهٔ آزمایشی برای Linux amd64 یا arm64. به Docker Compose v2+، curl، sed و grep نیاز دارید. در پوشه‌ای خالی روی میزبان تازه اجرا کنید.',
    native: 'نصب بومی',
    database: 'پایگاه داده',
    revision: 'نسخهٔ کد',
    commit: 'کامیت',
    port: 'درگاه پنل',
    login: 'اولین ورود',
    copy: 'کپی',
    copied: 'کپی شد',
    failed: 'دستورها را انتخاب و دستی کپی کنید.',
    invalidPort: 'شمارهٔ درگاه را از ۱ تا ۶۵۵۳۵ و بدون صفر ابتدایی وارد کنید.',
    invalidCommit: 'شناسهٔ کامل SHA کامیت را با ۴۰ نویسهٔ هگزادسیمال وارد کنید.',
    requirements:
      'به Debian 13 ARM64، گیت، Node.js 26 و Go 1.27.5 نیاز دارید. پنل از خارج از localhost هم در دسترس است. پیش از اجرا اتصال‌های ورودی را محدود کنید.',
    postgres:
      'ابتدا OpenSSL را نصب کنید. رمز عبور روی دستگاه شما تولید و در فایل ‎.env ذخیره می‌شود.',
    guide: 'راهنمای نصب',
  },
};

export function getInstallMessages(locale: string) {
  return messages[locale as Locale] ?? en;
}

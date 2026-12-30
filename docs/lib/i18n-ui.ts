import { defineI18nUI } from 'fumadocs-ui/i18n';
import { i18n } from './i18n';

// UI-side i18n config: provides the language-switcher display names and the
// `provider(locale)` props consumed by <RootProvider i18n={...}>.
export const { provider } = defineI18nUI(i18n, {
  en: { displayName: 'English' },
  fa: {
    displayName: 'فارسی',
    'Choose a language(language switcher)': 'انتخاب زبان',
    'Open Search(search trigger)(aria-label)': 'باز کردن جستجو',
    'Close Search(search dialog)(aria-label)': 'بستن جستجو',
    'No results found(search dialog)': 'نتیجه‌ای یافت نشد',
    'Skip to Content(skip link)': 'پرش به محتوا',
    'Next Page(pagination)': 'صفحه بعد',
    'Previous Page(pagination)': 'صفحه قبل',
    'On this page(table of contents)': 'در این صفحه',
    'Search(search trigger)': 'جستجو',
    'Search(search dialog)': 'جستجو',
  },
  ru: {
    displayName: 'Русский',
    'Choose a language(language switcher)': 'Выбрать язык',
    'Open Search(search trigger)(aria-label)': 'Открыть поиск',
    'Close Search(search dialog)(aria-label)': 'Закрыть поиск',
    'No results found(search dialog)': 'Ничего не найдено',
    'Skip to Content(skip link)': 'К содержанию',
    'Next Page(pagination)': 'Следующая страница',
    'Previous Page(pagination)': 'Предыдущая страница',
    'On this page(table of contents)': 'На этой странице',

    'Search(search trigger)': 'Поиск',
    'Search(search dialog)': 'Поиск',
  },
  zh: {
    displayName: '中文',
    'Choose a language(language switcher)': '选择语言',
    'Open Search(search trigger)(aria-label)': '打开搜索',
    'Close Search(search dialog)(aria-label)': '关闭搜索',
    'No results found(search dialog)': '未找到结果',
    'Skip to Content(skip link)': '跳至内容',
    'Next Page(pagination)': '下一页',
    'Previous Page(pagination)': '上一页',
    'On this page(table of contents)': '本页内容',
    'Search(search trigger)': '搜索',
    'Search(search dialog)': '搜索',
  },
});

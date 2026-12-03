'use strict';
// Only explicit UI messages are translated. Plain strings inside message arguments are user/raw data.
const I18n = (() => {
  let language = 'en', catalog = {};
  function t(id, ...args) {
    const template = language === 'zh_CN' ? catalog[id] ?? id : id;
    let index = 0;
    return template.replace(/%s/g, () => String(args[index++]));
  }
  function render(value) {
    if (!value || typeof value !== 'object') return String(value ?? '');
    if (value.join) return value.join.map(render).join(value.separator);
    return t(value.id, ...value.args.map(arg => arg && typeof arg === 'object' ? render(arg) : arg));
  }
  return {
    get language() { return language; },
    init(locale, translations) { catalog = translations; this.use(locale); },
    use(locale) { const changed = language !== locale; language = locale; return changed; },
    t, render,
    apply(root = document) {
      root.documentElement.lang = language.replace('_', '-');
      root.querySelectorAll('[data-i18n]').forEach(node => node.textContent = t(node.dataset.i18n));
      ['aria-label', 'placeholder'].forEach(attribute => root.querySelectorAll(`[data-i18n-${attribute}]`).forEach(node => node.setAttribute(attribute, t(node.getAttribute(`data-i18n-${attribute}`)))));
    }
  };
})();

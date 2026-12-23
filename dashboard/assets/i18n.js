// SvxLink <-> Mumble Bridge - Dashboard - FRS077 Romuald - Réseau RNFA - (c) 2026-2027 - MIT
// Traductions légères : seule la langue choisie est chargée (lang/xx.json, ~4 Ko).
// Dates et heures au format de chaque langue (jour de la semaine compris).
(() => {
  'use strict';
  const LANGS = ['fr', 'en', 'it', 'es', 'pt', 'de', 'nl'];
  const KEY = 'svxm_lang';

  // Drapeaux vectoriels simplifiés (s'affichent partout, y compris sous Windows)
  const S = (inner) => '<svg viewBox="0 0 30 20" width="22" height="15" aria-hidden="true">' + inner + '</svg>';
  const v3 = (a, b, c) => S(`<rect width="10" height="20" fill="${a}"/><rect x="10" width="10" height="20" fill="${b}"/><rect x="20" width="10" height="20" fill="${c}"/>`);
  const h3 = (a, b, c) => S(`<rect width="30" height="7" fill="${a}"/><rect y="6.6" width="30" height="7" fill="${b}"/><rect y="13.3" width="30" height="6.7" fill="${c}"/>`);
  const FLAGS = {
    fr: v3('#0055A4', '#fff', '#EF4135'),
    it: v3('#009246', '#fff', '#CE2B37'),
    de: h3('#000', '#DD0000', '#FFCE00'),
    nl: h3('#AE1C28', '#fff', '#21468B'),
    es: S('<rect width="30" height="20" fill="#AA151B"/><rect y="5" width="30" height="10" fill="#F1BF00"/>'),
    en: S('<rect width="30" height="20" fill="#fff"/>' +
          [0, 2, 4, 6, 8, 10, 12].map((i) => `<rect y="${i * 20 / 13}" width="30" height="${20 / 13}" fill="#B22234"/>`).join('') +
          '<rect width="13" height="10.8" fill="#3C3B6E"/>' +
          [[3, 3], [6.5, 3], [10, 3], [4.8, 5.5], [8.3, 5.5], [3, 8], [6.5, 8], [10, 8]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r=".8" fill="#fff"/>`).join('')),
    pt: S('<rect width="30" height="20" fill="#009C3B"/><path d="M15 2.5 27 10 15 17.5 3 10z" fill="#FFDF00"/><circle cx="15" cy="10" r="4.3" fill="#002776"/>'),
  };

  function detect() {
    try {
      const saved = localStorage.getItem(KEY);
      if (saved && LANGS.includes(saved)) return saved;
    } catch (e) { /* stockage indisponible */ }
    for (const l of (navigator.languages || [navigator.language || 'fr'])) {
      const c = String(l).slice(0, 2).toLowerCase();
      if (LANGS.includes(c)) return c;
    }
    return 'fr';
  }

  let lang = detect();
  let dict = {};
  let locale = 'fr-FR';
  const listeners = [];

  const t = (k) => (k in dict ? dict[k] : k);

  // "2026-12-23 09:15:02" ou "Wed 2026-12-23 09:15:02 CET" -> texte localisé
  // style : 'long' (jour en toutes lettres), 'short' (jour abrégé), 'num' (sans jour)
  function fmt(str, style) {
    const m = /(\d{4})-(\d{2})-(\d{2})[ T](\d{2}):(\d{2}):(\d{2})/.exec(String(str || ''));
    if (!m) return str || '';
    const d = new Date(Date.UTC(+m[1], +m[2] - 1, +m[3], +m[4], +m[5], +m[6]));
    const o = { timeZone: 'UTC', day: '2-digit', month: '2-digit', year: 'numeric',
                hour: '2-digit', minute: '2-digit', second: '2-digit' };
    if (style === 'long') o.weekday = 'long';
    if (style === 'short') o.weekday = 'short';
    try { return new Intl.DateTimeFormat(locale, o).format(d); } catch (e) { return str; }
  }

  // Remplace l'horodatage en tête d'une ligne de journal
  function fmtLine(line) {
    return String(line).replace(/^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})/, (x) => fmt(x, 'num'));
  }

  function apply() {
    document.documentElement.lang = lang;
    document.querySelectorAll('[data-i18n]').forEach((el) => { el.textContent = t(el.dataset.i18n); });
    document.querySelectorAll('[data-i18n-confirm]').forEach((el) => { el.dataset.confirm = t(el.dataset.i18nConfirm); });
    if (dict.app_title) document.title = dict.app_title;
    renderPicker();
  }

  function renderPicker() {
    document.querySelectorAll('.lang-picker').forEach((box) => {
      box.replaceChildren();
      const cur = document.createElement('button');
      cur.type = 'button';
      cur.className = 'btn ghost lang-cur';
      cur.title = t('lang_label');
      cur.setAttribute('aria-haspopup', 'true');
      cur.innerHTML = FLAGS[lang] + '<span>' + lang.toUpperCase() + '</span>';
      const menu = document.createElement('div');
      menu.className = 'lang-menu hidden';
      for (const l of LANGS) {
        const b = document.createElement('button');
        b.type = 'button';
        b.className = 'lang-item' + (l === lang ? ' active' : '');
        b.innerHTML = FLAGS[l] + '<span>' + l.toUpperCase() + '</span>';
        b.addEventListener('click', () => { menu.classList.add('hidden'); setLang(l); });
        menu.append(b);
      }
      cur.addEventListener('click', (e) => { e.stopPropagation(); menu.classList.toggle('hidden'); });
      box.append(cur, menu);
    });
  }
  document.addEventListener('click', () => document.querySelectorAll('.lang-menu').forEach((m) => m.classList.add('hidden')));

  async function load(l) {
    try {
      const r = await fetch('lang/' + l + '.json', { cache: 'force-cache' });
      if (!r.ok) throw new Error(r.status);
      dict = await r.json();
      lang = l;
    } catch (e) {
      if (l !== 'fr') return load('fr');            // repli sur le français
      dict = {};
    }
    locale = dict._locale || 'fr-FR';
    apply();
    listeners.forEach((f) => f());
  }

  async function setLang(l) {
    try { localStorage.setItem(KEY, l); } catch (e) { /* ignoré */ }
    await load(l);
  }

  const ready = load(lang);
  window.I18N = {
    t, fmt, fmtLine, ready, setLang,
    onChange: (f) => listeners.push(f),
    get lang() { return lang; },
  };
})();

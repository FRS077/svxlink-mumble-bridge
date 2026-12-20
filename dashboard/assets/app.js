// SvxLink <-> Mumble Bridge - Dashboard - FRS077 Romuald - Réseau RNFA - (c) 2026-2027 - MIT
(() => {
  'use strict';
  const main = document.querySelector('main.wrap');
  if (!main) return;
  const CSRF = main.dataset.csrf;
  const REFRESH = Math.max(2, parseInt(main.dataset.refresh || '5', 10)) * 1000;
  const $ = (id) => document.getElementById(id);
  let filter = 'all';
  let busy = false;

  function toast(msg, kind) {
    const t = $('toast');
    t.textContent = msg;
    t.className = 'toast ' + (kind || '');
    clearTimeout(t._h);
    t._h = setTimeout(() => t.classList.add('hidden'), 5000);
  }

  function setBadge(key, st) {
    const b = $('b-' + key);
    b.textContent = st.active || '?';
    b.className = 'badge ' + (st.active || '');
    $('t-' + key).textContent = st.since ? 'Depuis : ' + st.since : '';
  }

  function render(d) {
    $('clock').textContent = d.time;
    setBadge('bot', d.services.bot);
    setBadge('svxlink', d.services.svxlink);
    setBadge('mumble', d.services.mumble);

    const s = d.summary;
    const botUp = d.services.bot.active === 'active' && s.mumble === 'connecté';
    $('dot').className = 'dot ' + (botUp ? 'on' : 'off');
    const m = $('s-mumble');
    m.textContent = d.services.bot.active !== 'active' ? 'ARRÊTÉ' : (s.mumble === 'connecté' ? 'EN LIGNE' : 'HORS LIGNE');
    m.className = 'value ' + (botUp ? 'good' : 'bad');
    $('s-user').textContent = s.user !== '?' ? 'Nom : ' + s.user + ' · v' + s.version : '';
    $('s-tx').textContent = s.tx_today;
    $('s-rx').textContent = s.rx_today;
    $('s-lastrx').textContent = s.last_rx ? 'Dernier : ' + s.last_rx.slice(11) : '';
    const e = $('s-err');
    e.textContent = s.err_today;
    e.className = 'value ' + (s.err_today > 0 ? 'bad' : '');
    $('s-squelch').textContent = 'Squelch : ' + s.squelch;

    const ul = $('talkers');
    ul.replaceChildren();
    if (!s.talkers.length) {
      const li = document.createElement('li');
      li.className = 'muted';
      li.textContent = 'Personne pour le moment.';
      ul.append(li);
    }
    for (const t of s.talkers) {
      const li = document.createElement('li');
      const who = document.createElement('span');
      who.className = 'who';
      who.textContent = t.name;
      const when = document.createElement('span');
      when.className = 'muted';
      when.textContent = t.time;
      li.append(who, when);
      ul.append(li);
    }

    const ev = $('event');
    if (!s.log_readable) {
      ev.textContent = 'Le fichier log n\'est pas lisible par le serveur web. Relancez dashboard/installer-dashboard.sh.';
      ev.className = 'event bad';
    } else if (s.last_event && s.resolved) {
      ev.textContent = s.last_event + '\n→ Résolu : reconnecté à Mumble le ' + s.resolved;
      ev.className = 'event';
    } else if (s.last_event) {
      ev.textContent = s.last_event;
      ev.className = 'event bad';
    } else {
      ev.textContent = 'Aucune erreur récente.';
      ev.className = 'event';
    }

    if ($('pause').checked) return;
    const box = $('log');
    const atBottom = box.scrollHeight - box.scrollTop - box.clientHeight < 40;
    box.replaceChildren(...d.log.map((l) => {
      const div = document.createElement('div');
      div.className = l.c;
      div.textContent = l.t;          // texte brut : pas d'injection HTML possible
      return div;
    }));
    if ($('autoscroll').checked && (atBottom || box.dataset.first !== '1')) {
      box.scrollTop = box.scrollHeight;
      box.dataset.first = '1';
    }
  }

  async function refresh() {
    try {
      const r = await fetch('api.php?do=state&filter=' + encodeURIComponent(filter), { cache: 'no-store', credentials: 'same-origin' });
      if (r.status === 401) { location.reload(); return; }
      render(await r.json());
    } catch (err) {
      $('dot').className = 'dot off';
    }
  }

  async function post(params) {
    const body = new URLSearchParams({ ...params, csrf: CSRF });
    const r = await fetch('api.php', { method: 'POST', body, credentials: 'same-origin' });
    if (r.status === 401) { location.reload(); return null; }
    return r.json();
  }

  document.querySelectorAll('[data-action]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      if (busy) return;
      if (btn.dataset.confirm && !confirm(btn.dataset.confirm)) return;
      busy = true;
      document.querySelectorAll('[data-action]').forEach((b) => (b.disabled = true));
      toast('En cours : ' + btn.textContent + '…');
      try {
        const d = await post({ do: 'action', target: btn.dataset.target, action: btn.dataset.action });
        if (d) toast(d.message || d.error, d.ok ? 'good' : 'bad');
      } catch (err) {
        toast('Erreur réseau', 'bad');
      }
      busy = false;
      document.querySelectorAll('[data-action]').forEach((b) => (b.disabled = false));
      setTimeout(refresh, 1500);
    });
  });

  document.querySelectorAll('[data-status]').forEach((btn) => {
    btn.addEventListener('click', async () => {
      const d = await post({ do: 'status', target: btn.dataset.status });
      const o = $('status-out');
      o.textContent = d ? (d.message || d.error) : '';
      o.classList.remove('hidden');
    });
  });

  $('filters').querySelectorAll('[data-filter]').forEach((chip) => {
    chip.addEventListener('click', () => {
      filter = chip.dataset.filter;
      $('filters').querySelectorAll('[data-filter]').forEach((c) => c.classList.toggle('active', c === chip));
      $('log').dataset.first = '';
      refresh();
    });
  });

  refresh();
  setInterval(refresh, REFRESH);
})();

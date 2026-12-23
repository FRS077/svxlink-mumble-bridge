// SvxLink <-> Mumble Bridge - Dashboard - FRS077 Romuald - Réseau RNFA - (c) 2026-2027 - MIT
// Une seule page de script pour la page publique (index.php) et l'administration (admin.php).
(() => {
  'use strict';
  const main = document.querySelector('main.wrap');
  if (!main) return;
  const MODE = main.dataset.mode || 'admin';           // 'public' ou 'admin'
  const ADMIN = MODE === 'admin';
  const CSRF = main.dataset.csrf || '';
  const REFRESH = Math.max(2, parseInt(main.dataset.refresh || '5', 10)) * 1000;
  const $ = (id) => document.getElementById(id);
  const I = window.I18N || { t: (k) => k, fmt: (s) => s, fmtLine: (s) => s, ready: Promise.resolve(), onChange() {} };
  const t = I.t;
  let lastData = null;
  // Message de l'API : traduit par son code ; le détail technique est ajouté en cas d'échec
  const msgOf = (d) => {
    if (!d) return '';
    const base = d.code ? t(d.code) : (d.message || d.error || '');
    return (!d.ok && d.code && d.code !== 'action_denied' && d.message) ? base + ' — ' + d.message : base;
  };
  const has = (id) => !!$(id);
  let filter = 'all';
  let busy = false;
  let updTimer = null;

  function toast(msg, kind) {
    if (!has('toast')) return;
    const t = $('toast');
    t.textContent = msg;
    t.className = 'toast ' + (kind || '');
    clearTimeout(t._h);
    t._h = setTimeout(() => t.classList.add('hidden'), 6000);
  }

  function setBadge(key, st) {
    if (!has('b-' + key)) return;
    const b = $('b-' + key);
    const known = ['active', 'inactive', 'failed', 'activating', 'deactivating'];
    b.textContent = known.includes(st.active) ? t('state_' + st.active) : t('state_unknown');
    b.className = 'badge ' + (st.active || '');
    if (has('t-' + key)) $('t-' + key).textContent = st.since ? t('since') + t('colon') + I.fmt(st.since, 'short') : '';
  }

  function renderTalkers(list) {
    const ul = $('talkers');
    ul.replaceChildren();
    if (!list.length) {
      const li = document.createElement('li');
      li.className = 'muted';
      li.textContent = t('nobody');
      ul.append(li);
    }
    for (const tk of list) {
      const li = document.createElement('li');
      const who = document.createElement('span');
      who.className = 'who';
      who.textContent = tk.name;                // texte brut : pas d'injection HTML
      const when = document.createElement('span');
      when.className = 'muted';
      when.textContent = I.fmt(tk.time, 'num');
      li.append(who, when);
      ul.append(li);
    }
  }

  function renderLog(lines) {
    if (has('pause') && $('pause').checked) return;
    const box = $('log');
    const atBottom = box.scrollHeight - box.scrollTop - box.clientHeight < 40;
    box.replaceChildren(...lines.map((l) => {
      const div = document.createElement('div');
      div.className = l.c;
      div.textContent = I.fmtLine(l.t);
      return div;
    }));
    const auto = has('autoscroll') ? $('autoscroll').checked : true;
    if (auto && (atBottom || box.dataset.first !== '1')) {
      box.scrollTop = box.scrollHeight;
      box.dataset.first = '1';
    }
  }

  function render(d) {
    lastData = d;
    $('clock').textContent = I.fmt(d.time, 'long');
    const s = d.summary;
    const sv = d.services;
    const botUp = sv.bot.active === 'active' && s.mumble === 'connecté';
    $('dot').className = 'dot ' + (botUp ? 'on' : 'off');
    const m = $('s-mumble');
    m.textContent = sv.bot.active !== 'active' ? t('stopped') : (s.mumble === 'connecté' ? t('online') : t('offline'));
    m.className = 'value ' + (botUp ? 'good' : 'bad');
    $('s-user').textContent = s.user !== '?' ? t('name') + t('colon') + s.user : '';
    $('s-tx').textContent = s.tx_today;
    $('s-rx').textContent = s.rx_today;
    $('s-lastrx').textContent = s.last_rx ? t('last') + t('colon') + I.fmt(s.last_rx, 'num') : '';
    $('s-squelch').textContent = t('squelch') + t('colon') + s.squelch;
    renderTalkers(s.talkers);

    const v = d.versions || {};
    $('v-foot').textContent = t('v_bot') + ' v' + (v.installed || '?') + ' · ' + t('v_dash') + ' v' + (v.dashboard || '?') +
      (v.latest ? (v.update ? ' · v' + v.latest + ' ' + t('v_available') : ' · ' + t('v_uptodate')) : '');

    if (!ADMIN) {
      const all = ['bot', 'svxlink', 'mumble'].every((k) => sv[k].active === 'active');
      const sc = $('s-svc');
      sc.textContent = all ? t('ok') : t('attention');
      sc.className = 'value small-value ' + (all ? 'good' : 'bad');
      renderLog(d.log);
      return;
    }

    setBadge('bot', sv.bot);
    setBadge('svxlink', sv.svxlink);
    setBadge('mumble', sv.mumble);
    $('s-user').textContent += s.version !== '?' ? ' · v' + s.version : '';
    const e = $('s-err');
    e.textContent = s.err_today;
    e.className = 'value ' + (s.err_today > 0 ? 'bad' : '');

    const ev = $('event');
    if (!s.log_readable) {
      ev.textContent = t('log_unreadable');
      ev.className = 'event bad';
    } else if (s.last_event && s.resolved) {
      ev.textContent = I.fmtLine(s.last_event) + '\n' + t('resolved') + ' ' + I.fmt(s.resolved, 'num');
      ev.className = 'event';
    } else if (s.last_event) {
      ev.textContent = I.fmtLine(s.last_event);
      ev.className = 'event bad';
    } else {
      ev.textContent = t('no_error');
      ev.className = 'event';
    }

    const ub = $('update-box');
    if (v.update) {
      $('u-latest').textContent = 'v' + v.latest;
      $('u-installed').textContent = 'v' + v.installed;
      $('u-cmd').textContent = v.command;
      $('u-actions').classList.toggle('hidden', !v.can_update);
      ub.classList.remove('hidden');
    } else {
      ub.classList.add('hidden');
    }
    renderLog(d.log);
  }

  async function refresh() {
    try {
      const url = ADMIN ? 'api.php?do=state&filter=' + encodeURIComponent(filter) : 'api.php?do=public';
      const r = await fetch(url, { cache: 'no-store', credentials: 'same-origin' });
      if (r.status === 401) { location.reload(); return; }
      if (!r.ok) throw new Error(r.status);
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

  // ---------------------------------------------------------------- admin
  if (ADMIN) {
    document.querySelectorAll('[data-action]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        if (busy) return;
        if (btn.dataset.confirm && !confirm(btn.dataset.confirm)) return;
        busy = true;
        document.querySelectorAll('[data-action]').forEach((b) => (b.disabled = true));
        toast(t('in_progress') + ' ' + btn.textContent + '…');
        try {
          const d = await post({ do: 'action', target: btn.dataset.target, action: btn.dataset.action });
          if (d) toast(msgOf(d) + (d.ok ? t('colon') + btn.textContent : ''), d.ok ? 'good' : 'bad');
        } catch (err) {
          toast(t('network_error'), 'bad');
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

    // Mise à jour depuis le dashboard
    const STATES = {
      running: 'upd_running', ok: 'upd_ok', erreur: 'upd_error',
      deja_a_jour: 'upd_uptodate', annulee: 'upd_cancelled',
    };
    const stateText = (s) => (STATES[s] ? t(STATES[s]) : (s === 'idle' ? '' : s));
    async function pollUpdate() {
      try {
        const r = await fetch('api.php?do=update_log', { cache: 'no-store', credentials: 'same-origin' });
        if (r.status === 401) { location.reload(); return; }
        const d = await r.json();
        $('u-progress').classList.remove('hidden');
        $('u-state').textContent = stateText(d.state);
        const lg = $('u-log');
        lg.textContent = d.log;
        lg.scrollTop = lg.scrollHeight;
        if (d.state === 'running') {
          updTimer = setTimeout(pollUpdate, 2000);
        } else {
          updTimer = null;
          $('u-run').disabled = false;
          refresh();
        }
      } catch (err) {
        updTimer = setTimeout(pollUpdate, 3000);   // le bot redémarre : on réessaie
      }
    }
    $('u-run').addEventListener('click', async () => {
      if (!confirm($('u-run').dataset.confirm)) return;
      $('u-run').disabled = true;
      const d = await post({ do: 'update' });
      if (!d) return;
      toast(msgOf(d), d.ok ? 'good' : 'bad');
      if (d.ok) {
        $('u-progress').classList.remove('hidden');
        $('u-state').textContent = stateText('running');
        setTimeout(pollUpdate, 1500);
      } else {
        $('u-run').disabled = false;
      }
    });
  }

  // Changement de langue : on réaffiche tout de suite les dernières données
  I.onChange(() => { if (lastData) { if (has('log')) $('log').dataset.first = ''; render(lastData); } });
  I.ready.then(() => {
    refresh();
    setInterval(refresh, REFRESH);
  });
})();

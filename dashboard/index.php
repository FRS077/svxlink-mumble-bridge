<?php
// =========================================================================
//  SvxLink <-> Mumble Bridge - Dashboard : page publique (lecture seule)
//  Créateur : FRS077 Romuald - Réseau RNFA
//  Copyright (c) 2026-2027 FRS077 Romuald - Licence MIT
// =========================================================================
declare(strict_types=1);
require __DIR__ . '/lib.php';

header('X-Frame-Options: SAMEORIGIN');
header('X-Content-Type-Options: nosniff');
header('Referrer-Policy: same-origin');

if (empty($CFG['public_view'])) {
    header('Location: admin.php');
    exit;
}
?><!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Passerelle SvxLink ↔ Mumble</title>
<link rel="stylesheet" href="assets/style.css?v=<?= DASH_VERSION ?>">
</head>
<body>
<header class="top">
  <div class="brand">
    <span class="dot" id="dot"></span>
    <div>
      <h1 data-i18n="app_title">Passerelle SvxLink ↔ Mumble</h1>
      <p class="muted"><span data-i18n="sub_public">État en direct</span> · <span id="clock">…</span></p>
    </div>
  </div>
  <div class="top-right">
    <div class="lang-picker"></div>
    <a class="btn ghost" href="admin.php" data-i18n="btn_admin">Administration</a>
  </div>
</header>

<main class="wrap" data-mode="public" data-refresh="<?= (int) $CFG['refresh_seconds'] ?>">

  <section class="grid stats">
    <div class="card stat"><span class="label" data-i18n="st_gateway">Passerelle</span><span class="value" id="s-mumble">…</span><span class="sub" id="s-user"></span></div>
    <div class="card stat"><span class="label" data-i18n="st_tx">Passages Mumble → réseau (aujourd'hui)</span><span class="value" id="s-tx">…</span></div>
    <div class="card stat"><span class="label" data-i18n="st_rx">Passages réseau → Mumble (aujourd'hui)</span><span class="value" id="s-rx">…</span><span class="sub" id="s-lastrx"></span></div>
    <div class="card stat"><span class="label" data-i18n="st_services">Services</span><span class="value small-value" id="s-svc">…</span><span class="sub" id="s-squelch"></span></div>
  </section>

  <section class="grid two">
    <div class="card">
      <h2 data-i18n="talkers_title">Derniers à parler depuis Mumble</h2>
      <ul class="talkers" id="talkers"><li class="muted">…</li></ul>
    </div>
    <div class="card">
      <h2 data-i18n="recent_title">Activité récente</h2>
      <div class="log short" id="log"></div>
    </div>
  </section>
</main>

<footer class="foot">
  SvxLink ↔ Mumble Bridge · <span id="v-foot">v<?= DASH_VERSION ?></span> · © 2026-2027 FRS077 Romuald · Réseau RNFA ·
  <a href="https://github.com/FRS077/svxlink-mumble-bridge" target="_blank" rel="noopener">GitHub</a>
</footer>
<script src="assets/i18n.js?v=<?= DASH_VERSION ?>"></script>
<script src="assets/app.js?v=<?= DASH_VERSION ?>"></script>
</body>
</html>

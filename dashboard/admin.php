<?php
// =========================================================================
//  SvxLink <-> Mumble Bridge - Dashboard
//  Créateur : FRS077 Romuald - Réseau RNFA
//  Copyright (c) 2026-2027 FRS077 Romuald - Licence MIT
// =========================================================================
declare(strict_types=1);
require __DIR__ . '/lib.php';
start_session();

header('X-Frame-Options: DENY');
header('X-Content-Type-Options: nosniff');
header('Referrer-Policy: same-origin');

$error = '';
if (!is_logged() && $_SERVER['REQUEST_METHOD'] === 'POST') {
    $error = try_login(trim((string) ($_POST['user'] ?? '')), (string) ($_POST['pass'] ?? ''));
    if ($error === '') {
        header('Location: admin.php');
        exit;
    }
}
?><!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow">
<title>Passerelle SvxLink ↔ Mumble</title>
<link rel="stylesheet" href="assets/style.css?v=<?= DASH_VERSION ?>">
</head>
<body>
<?php if (!is_logged()): ?>
<main class="login-wrap">
  <form class="card login" method="post" autocomplete="on">
    <div class="brand">
      <span class="dot"></span>
      <div>
        <h1>Passerelle SvxLink ↔ Mumble</h1>
        <p class="muted">Administration · Réseau RNFA</p>
      </div>
    </div>
    <?php if ($error): ?><div class="alert"><?= h($error) ?></div><?php endif; ?>
    <label>Identifiant<input name="user" required autofocus autocomplete="username"></label>
    <label>Mot de passe<input name="pass" type="password" required autocomplete="current-password"></label>
    <button class="btn primary" type="submit">Se connecter</button>
    <p class="credit">© 2026-2027 FRS077 Romuald · Réseau RNFA</p>
  </form>
</main>
<?php else: ?>
<header class="top">
  <div class="brand">
    <span class="dot" id="dot"></span>
    <div>
      <h1>Passerelle SvxLink ↔ Mumble</h1>
      <p class="muted">Administration · <span id="clock">…</span></p>
    </div>
  </div>
  <div class="top-right">
    <span class="muted">Connecté : <?= h((string) $_SESSION['user']) ?></span>
    <?php if (!empty($CFG['public_view'])): ?><a class="btn ghost" href="./">Page publique</a><?php endif; ?>
    <a class="btn ghost" href="logout.php">Déconnexion</a>
  </div>
</header>

<main class="wrap" data-mode="admin" data-csrf="<?= h(csrf_token()) ?>" data-refresh="<?= (int) $CFG['refresh_seconds'] ?>">

  <section class="grid stats">
    <div class="card stat"><span class="label">Bot Mumble</span><span class="value" id="s-mumble">…</span><span class="sub" id="s-user"></span></div>
    <div class="card stat"><span class="label">Passages Mumble → réseau (aujourd'hui)</span><span class="value" id="s-tx">…</span></div>
    <div class="card stat"><span class="label">Passages réseau → Mumble (aujourd'hui)</span><span class="value" id="s-rx">…</span><span class="sub" id="s-lastrx"></span></div>
    <div class="card stat"><span class="label">Erreurs (aujourd'hui)</span><span class="value" id="s-err">…</span><span class="sub" id="s-squelch"></span></div>
  </section>

  <section class="grid services">
    <div class="card svc" data-svc="bot">
      <div class="svc-head"><h2>Bot passerelle</h2><span class="badge" id="b-bot">…</span></div>
      <p class="muted small" id="t-bot"></p>
      <div class="actions">
        <button class="btn ok" data-target="bot" data-action="start">Démarrer</button>
        <button class="btn warn" data-target="bot" data-action="restart">Redémarrer</button>
        <button class="btn danger" data-target="bot" data-action="stop" data-confirm="Arrêter la passerelle ? Mumble et le réseau ne seront plus reliés.">Arrêter</button>
        <button class="btn ghost" data-status="bot">Statut</button>
      </div>
    </div>
    <div class="card svc" data-svc="svxlink">
      <div class="svc-head"><h2>SvxLink</h2><span class="badge" id="b-svxlink">…</span></div>
      <p class="muted small" id="t-svxlink"></p>
      <div class="actions">
        <button class="btn warn" data-target="svxlink" data-action="restart" data-confirm="Redémarrer SvxLink ? Toutes les liaisons du nœud seront coupées quelques secondes.">Redémarrer</button>
        <button class="btn ghost" data-status="svxlink">Statut</button>
      </div>
    </div>
    <div class="card svc" data-svc="mumble">
      <div class="svc-head"><h2>Serveur Mumble</h2><span class="badge" id="b-mumble">…</span></div>
      <p class="muted small" id="t-mumble"></p>
      <p class="muted small">Lecture seule</p>
    </div>
  </section>

  <section class="card update hidden" id="update-box">
    <h2>Mise à jour disponible</h2>
    <p class="muted small">Une nouvelle version est disponible sur GitHub : <b id="u-latest"></b> (installée : <span id="u-installed"></span>).
    À lancer sur le serveur, en SSH :</p>
    <pre class="event" id="u-cmd"></pre>
    <p class="muted small">Sauvegarde automatique avant la mise à jour. Votre configuration, votre certificat et vos identifiants sont conservés.</p>
    <div class="actions hidden" id="u-actions">
      <button class="btn primary-sm" id="u-run" data-confirm="Lancer la mise à jour maintenant ? Une sauvegarde est faite d'abord. Seul le bot redémarre (quelques secondes sans passerelle).">Mettre à jour maintenant</button>
    </div>
  </section>

  <section class="card hidden" id="u-progress">
    <h2>Mise à jour</h2>
    <p class="muted small" id="u-state">…</p>
    <pre class="event" id="u-log"></pre>
  </section>

  <section class="grid two">
    <div class="card">
      <h2>Derniers à parler depuis Mumble</h2>
      <ul class="talkers" id="talkers"><li class="muted">…</li></ul>
    </div>
    <div class="card">
      <h2>Dernier événement</h2>
      <pre class="event" id="event">Aucune erreur récente.</pre>
      <pre class="event hidden" id="status-out"></pre>
    </div>
  </section>

  <section class="card">
    <div class="log-head">
      <h2>Journal de la passerelle</h2>
      <div class="filters" id="filters">
        <button class="chip active" data-filter="all">Tout</button>
        <button class="chip" data-filter="mumble">Mumble → réseau</button>
        <button class="chip" data-filter="svx">Réseau → Mumble</button>
        <button class="chip" data-filter="err">Erreurs</button>
        <label class="chip check"><input type="checkbox" id="autoscroll" checked> Défilement auto</label>
        <label class="chip check"><input type="checkbox" id="pause"> Pause</label>
      </div>
    </div>
    <div class="log" id="log"></div>
  </section>

  <div class="toast hidden" id="toast"></div>
</main>

<footer class="foot">
  SvxLink ↔ Mumble Bridge · <span id="v-foot">Dashboard v<?= DASH_VERSION ?></span> · © 2026-2027 FRS077 Romuald · Réseau RNFA ·
  <a href="https://github.com/FRS077/svxlink-mumble-bridge" target="_blank" rel="noopener">GitHub</a>
</footer>
<script src="assets/app.js?v=<?= DASH_VERSION ?>"></script>
<?php endif; ?>
</body>
</html>

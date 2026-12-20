<?php
// =========================================================================
//  SvxLink <-> Mumble Bridge - Dashboard                         v1.1.0
//  Créateur : FRS077 Romuald - Réseau RNFA
//  Copyright (c) 2026-2027 FRS077 Romuald - Licence MIT
// =========================================================================

declare(strict_types=1);

const DASH_VERSION = '1.1.0';

// ------------------------------------------------------------------------
// Configuration (hors du dossier web)
// ------------------------------------------------------------------------
$cfgFile = getenv('SVX_MUMBLE_DASH_CONFIG') ?: '/etc/svx-mumble-dashboard/config.php';
if (!is_readable($cfgFile)) {
    $cfgFile = __DIR__ . '/config.php';            // secours (tests)
}
if (!is_readable($cfgFile)) {
    http_response_code(500);
    exit('Configuration introuvable : /etc/svx-mumble-dashboard/config.php');
}
$CFG = array_merge([
    'user'            => 'admin',
    'password_hash'   => '',
    'log_file'        => '/var/log/svxlink-mumble-bridge.log',
    'svxlink_log'     => '/var/log/svxlink',
    'bot_service'     => 'svx-mumble',
    'svxlink_service' => 'svxlink',
    'mumble_service'  => 'mumble-server',
    'systemctl'       => '/usr/bin/systemctl',
    'sudo'            => '/usr/bin/sudo',
    'max_lines'       => 300,
    'refresh_seconds' => 5,
], require $cfgFile);

// ------------------------------------------------------------------------
// Session sécurisée
// ------------------------------------------------------------------------
function start_session(): void
{
    if (session_status() === PHP_SESSION_ACTIVE) {
        return;
    }
    $https = !empty($_SERVER['HTTPS']) && $_SERVER['HTTPS'] !== 'off';
    session_name('svxmumbledash');
    session_set_cookie_params([
        'lifetime' => 0,
        'path'     => '/',
        'secure'   => $https,
        'httponly' => true,
        'samesite' => 'Strict',
    ]);
    session_start();
    // Expiration après 8 h d'inactivité
    if (isset($_SESSION['last']) && time() - $_SESSION['last'] > 8 * 3600) {
        $_SESSION = [];
        session_destroy();
        session_start();
    }
    $_SESSION['last'] = time();
}

function is_logged(): bool
{
    return !empty($_SESSION['auth']);
}

function csrf_token(): string
{
    if (empty($_SESSION['csrf'])) {
        $_SESSION['csrf'] = bin2hex(random_bytes(32));
    }
    return $_SESSION['csrf'];
}

function check_csrf(?string $t): bool
{
    return is_string($t) && !empty($_SESSION['csrf']) && hash_equals($_SESSION['csrf'], $t);
}

function h(string $s): string
{
    return htmlspecialchars($s, ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8');
}

// ------------------------------------------------------------------------
// Protection contre les essais de mot de passe (5 échecs / 15 min par IP)
// ------------------------------------------------------------------------
function throttle_file(): string
{
    return sys_get_temp_dir() . '/svxmumbledash_login.json';
}

function throttle_load(): array
{
    $f = throttle_file();
    $d = is_readable($f) ? json_decode((string) file_get_contents($f), true) : [];
    $now = time();
    foreach ((array) $d as $ip => $list) {
        $d[$ip] = array_values(array_filter((array) $list, fn($t) => $now - (int) $t < 900));
        if (!$d[$ip]) {
            unset($d[$ip]);
        }
    }
    return (array) $d;
}

function throttle_blocked(string $ip): bool
{
    return count(throttle_load()[$ip] ?? []) >= 5;
}

function throttle_fail(string $ip): void
{
    $d = throttle_load();
    $d[$ip][] = time();
    @file_put_contents(throttle_file(), json_encode($d), LOCK_EX);
    @chmod(throttle_file(), 0600);
}

function throttle_reset(string $ip): void
{
    $d = throttle_load();
    unset($d[$ip]);
    @file_put_contents(throttle_file(), json_encode($d), LOCK_EX);
}

function try_login(string $user, string $pass): string
{
    global $CFG;
    $ip = $_SERVER['REMOTE_ADDR'] ?? '?';
    if (throttle_blocked($ip)) {
        return 'Trop d\'essais. Réessayez dans 15 minutes.';
    }
    $ok = $CFG['password_hash'] !== ''
        && hash_equals((string) $CFG['user'], $user)
        && password_verify($pass, (string) $CFG['password_hash']);
    if (!$ok) {
        throttle_fail($ip);
        sleep(2);
        return 'Identifiant ou mot de passe incorrect.';
    }
    throttle_reset($ip);
    session_regenerate_id(true);
    $_SESSION['auth'] = true;
    $_SESSION['user'] = $user;
    csrf_token();
    return '';
}

// ------------------------------------------------------------------------
// Services systemd
// ------------------------------------------------------------------------
function run(array $cmd): array
{
    $line = implode(' ', array_map('escapeshellarg', $cmd));
    $out = [];
    $code = 0;
    exec($line . ' 2>&1', $out, $code);
    return [$code, implode("\n", $out)];
}

function service_state(string $svc): array
{
    global $CFG;
    [, $active] = run([$CFG['systemctl'], 'is-active', $svc]);
    [, $since] = run([$CFG['systemctl'], 'show', $svc, '-p', 'ActiveEnterTimestamp', '--value']);
    $active = trim($active);
    $since = trim($since);
    if (!preg_match('/^[a-z-]{3,20}$/', $active)) {
        $active = 'inconnu';                      // systemd injoignable
    }
    if (!preg_match('/^\w{3} \d{4}-\d{2}-\d{2} [\d:]+/', $since)) {
        $since = '';
    }
    return ['name' => $svc, 'active' => $active, 'since' => $since];
}

// Actions autorisées (doivent correspondre au fichier sudoers)
function allowed_actions(): array
{
    global $CFG;
    return [
        'bot'     => ['service' => $CFG['bot_service'],     'actions' => ['start', 'stop', 'restart']],
        'svxlink' => ['service' => $CFG['svxlink_service'], 'actions' => ['restart']],
    ];
}

function service_action(string $target, string $action): array
{
    global $CFG;
    $map = allowed_actions();
    if (!isset($map[$target]) || !in_array($action, $map[$target]['actions'], true)) {
        return [false, 'Action non autorisée.'];
    }
    [$code, $out] = run([$CFG['sudo'], '-n', $CFG['systemctl'], $action, $map[$target]['service']]);
    if ($code !== 0) {
        return [false, "Échec ($code) : " . ($out ?: 'vérifiez /etc/sudoers.d/svx-mumble-dashboard')];
    }
    return [true, "$action {$map[$target]['service']} : OK"];
}

function service_status_text(string $target): string
{
    global $CFG;
    $map = allowed_actions();
    if (!isset($map[$target])) {
        return 'Service inconnu.';
    }
    [, $out] = run([$CFG['systemctl'], 'status', $map[$target]['service'], '--no-pager', '-n', '0']);
    return $out;
}

// ------------------------------------------------------------------------
// Lecture des logs
// ------------------------------------------------------------------------
function tail_lines(string $file, int $n): array
{
    if (!is_readable($file)) {
        return [];
    }
    $fp = fopen($file, 'rb');
    if (!$fp) {
        return [];
    }
    $chunk = 8192;
    $pos = filesize($file);
    $buf = '';
    while ($pos > 0 && substr_count($buf, "\n") <= $n) {
        $read = min($chunk, $pos);
        $pos -= $read;
        fseek($fp, $pos);
        $buf = fread($fp, $read) . $buf;
    }
    fclose($fp);
    $lines = preg_split('/\r?\n/', rtrim($buf, "\r\n"));
    return array_slice($lines, -$n);
}

function classify(string $line): string
{
    if (str_contains($line, 'ERREUR') || str_contains($line, 'Arrêt') || str_contains($line, 'perdue')) {
        return 'err';
    }
    if (str_contains($line, 'Mumble -> SvxLink')) {
        return 'mumble';
    }
    if (str_contains($line, 'SvxLink -> Mumble')) {
        return 'svx';
    }
    if (str_contains($line, 'Connecté') || str_contains($line, 'PTY squelch connecté')) {
        return 'ok';
    }
    return 'info';
}

function bridge_summary(): array
{
    global $CFG;
    $lines = tail_lines($CFG['log_file'], 5000);
    $today = date('Y-m-d');
    $s = [
        'log_readable' => is_readable($CFG['log_file']),
        'version' => '?', 'squelch' => '?', 'user' => '?', 'mumble' => 'inconnu',
        'last_event' => '', 'tx_today' => 0, 'rx_today' => 0, 'err_today' => 0,
        'talkers' => [], 'last_rx' => '', 'resolved' => '',
    ];
    $talk = [];
    foreach ($lines as $l) {
        if (preg_match('/Bridge v([\d.]+)/', $l, $m)) {
            $s['version'] = $m[1];
        }
        if (preg_match('/Squelch : (\w+)/u', $l, $m)) {
            $s['squelch'] = $m[1];
        }
        if (preg_match('/Connecté à Mumble .* en tant que (.+)$/u', $l, $m)) {
            $s['user'] = trim($m[1]);
            $s['mumble'] = 'connecté';
            if ($s['last_event'] !== '') {
                $s['resolved'] = substr($l, 0, 19);   // reconnecté après l'erreur
            }
        }
        if (str_contains($l, 'ERREUR : Mumble') || str_contains($l, 'Arrêt du bot') || str_contains($l, 'Connexion Mumble perdue')) {
            $s['mumble'] = 'déconnecté';
            $s['last_event'] = $l;
            $s['resolved'] = '';
        }
        $isToday = str_starts_with($l, $today);
        if (preg_match('/^(\S+ \S+) Mumble -> SvxLink : (.+) parle$/u', $l, $m)) {
            $talk[] = ['time' => $m[1], 'name' => $m[2]];
            if ($isToday) {
                $s['tx_today']++;
            }
        }
        if (preg_match('/^(\S+ \S+) SvxLink -> Mumble/u', $l, $m)) {
            $s['last_rx'] = $m[1];
            if ($isToday) {
                $s['rx_today']++;
            }
        }
        if ($isToday && str_contains($l, 'ERREUR')) {
            $s['err_today']++;
        }
    }
    $s['talkers'] = array_slice(array_reverse($talk), 0, 10);
    return $s;
}

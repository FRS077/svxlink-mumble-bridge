<?php
// =========================================================================
//  SvxLink <-> Mumble Bridge - Dashboard : API JSON
//  Créateur : FRS077 Romuald - Réseau RNFA - (c) 2026-2027 - Licence MIT
// =========================================================================
declare(strict_types=1);
require __DIR__ . '/lib.php';
start_session();

header('Content-Type: application/json; charset=utf-8');
header('Cache-Control: no-store');
header('X-Content-Type-Options: nosniff');

function out(array $d, int $code = 200): void
{
    http_response_code($code);
    echo json_encode($d, JSON_UNESCAPED_UNICODE | JSON_INVALID_UTF8_SUBSTITUTE);
    exit;
}

$do = $_GET['do'] ?? $_POST['do'] ?? '';

// Vue publique (lecture seule, sans identifiant) si l'option est activée
if ($do === 'public') {
    if (empty($CFG['public_view'])) {
        out(['error' => 'Page publique désactivée.'], 403);
    }
    $sum = bridge_summary();
    $sum['last_event'] = '';
    $sum['resolved'] = '';
    $v = version_info();
    unset($v['command']);
    $svc = fn($n) => ['active' => service_state($n)['active']];
    out([
        'time'     => date('Y-m-d H:i:s'),
        'services' => ['bot' => $svc($CFG['bot_service']), 'svxlink' => $svc($CFG['svxlink_service']),
                       'mumble' => $svc($CFG['mumble_service'])],
        'summary'  => $sum,
        'versions' => $v,
        'log'      => array_slice(public_log(tail_lines($CFG['log_file'], 400)), -60),
    ]);
}

if (!is_logged()) {
    out(['error' => 'Session expirée, reconnectez-vous.', 'code' => 'session_expired'], 401);
}

if ($do === 'state') {
    $filter = $_GET['filter'] ?? 'all';
    $lines = tail_lines($CFG['log_file'], (int) $CFG['max_lines']);
    $log = [];
    foreach ($lines as $l) {
        $c = classify($l);
        if ($filter === 'all' || $filter === $c) {
            $log[] = ['t' => $l, 'c' => $c];
        }
    }
    out([
        'time'     => date('Y-m-d H:i:s'),
        'services' => [
            'bot'     => service_state($CFG['bot_service']),
            'svxlink' => service_state($CFG['svxlink_service']),
            'mumble'  => service_state($CFG['mumble_service']),
        ],
        'summary'  => bridge_summary(),
        'versions' => version_info() + ['can_update' => update_allowed()],
        'log'      => $log,
    ]);
}

if ($do === 'update_log') {
    out(update_log_text());
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST' || !check_csrf($_POST['csrf'] ?? null)) {
    out(['error' => 'Requête refusée.'], 403);
}

if ($do === 'action') {
    [$ok, $msg] = service_action((string) ($_POST['target'] ?? ''), (string) ($_POST['action'] ?? ''));
    $code = $ok ? 'action_ok' : (str_contains($msg, 'non autorisée') ? 'action_denied' : 'action_failed');
    out(['ok' => $ok, 'message' => $msg, 'code' => $code], $ok ? 200 : 500);
}

if ($do === 'update') {
    [$ok, $msg] = start_update();
    $code = $ok ? 'update_started'
        : (str_contains($msg, 'désactivée') ? 'update_disabled'
        : (str_contains($msg, 'déjà en cours') ? 'update_already' : 'update_failed'));
    out(['ok' => $ok, 'message' => $msg, 'code' => $code], $ok ? 200 : 500);
}

if ($do === 'status') {
    out(['ok' => true, 'message' => service_status_text((string) ($_POST['target'] ?? ''))]);
}

out(['error' => 'Commande inconnue.'], 400);

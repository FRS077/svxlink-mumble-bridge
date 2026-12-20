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

if (!is_logged()) {
    out(['error' => 'Session expirée, reconnectez-vous.'], 401);
}

$do = $_GET['do'] ?? $_POST['do'] ?? '';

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
        'log'      => $log,
    ]);
}

if ($_SERVER['REQUEST_METHOD'] !== 'POST' || !check_csrf($_POST['csrf'] ?? null)) {
    out(['error' => 'Requête refusée.'], 403);
}

if ($do === 'action') {
    [$ok, $msg] = service_action((string) ($_POST['target'] ?? ''), (string) ($_POST['action'] ?? ''));
    out(['ok' => $ok, 'message' => $msg], $ok ? 200 : 500);
}

if ($do === 'status') {
    out(['ok' => true, 'message' => service_status_text((string) ($_POST['target'] ?? ''))]);
}

out(['error' => 'Commande inconnue.'], 400);

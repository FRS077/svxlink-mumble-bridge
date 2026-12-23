<?php
// SvxLink <-> Mumble Bridge - Dashboard - FRS077 Romuald - Réseau RNFA - (c) 2026-2027 - MIT
declare(strict_types=1);
require __DIR__ . '/lib.php';
start_session();
$_SESSION = [];
session_destroy();
header('Location: ' . (!empty($CFG['public_view']) ? './' : 'admin.php'));
exit;

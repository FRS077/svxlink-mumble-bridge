<?php
// =========================================================================
//  SvxLink <-> Mumble Bridge - Dashboard : configuration
//  Créateur : FRS077 Romuald - Réseau RNFA - (c) 2026-2027 - Licence MIT
//
//  Emplacement : /etc/svx-mumble-dashboard/config.php  (créé par l'installateur)
//  NE PAS publier : contient l'empreinte du mot de passe.
//
//  Changer le mot de passe :
//    php -r 'echo password_hash(trim(fgets(STDIN)), PASSWORD_DEFAULT), "\n";'
//    (taper le mot de passe + Entrée, puis coller le résultat ci-dessous)
// =========================================================================
return [
    'user'            => 'admin',
    'password_hash'   => '',          // empreinte password_hash(), jamais le mot de passe en clair

    'log_file'        => '/var/log/svxlink-mumble-bridge.log',
    'svxlink_log'     => '/var/log/svxlink',

    'bot_service'     => 'svx-mumble',
    'svxlink_service' => 'svxlink',
    'mumble_service'  => 'mumble-server',

    'systemctl'       => '/usr/bin/systemctl',
    'sudo'            => '/usr/bin/sudo',

    'max_lines'       => 300,         // lignes de log affichées
    'refresh_seconds' => 5,           // rafraîchissement automatique

    // Page publique en lecture seule (index.php). L'administration (admin.php)
    // reste toujours protégée par le mot de passe.
    'public_view'     => true,

    // Bouton « Mettre à jour » dans admin.php : désactivé par défaut.
    // À activer avec installer-dashboard.sh (il ajoute la règle sudo correspondante
    // et vérifie que le script de mise à jour n'est modifiable que par root).
    'allow_update'    => false,
    'update_command'  => [],
];

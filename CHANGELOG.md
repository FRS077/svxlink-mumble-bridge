# Historique des versions

SvxLink ↔ Mumble Bridge, par FRS077 Romuald pour le réseau RNFA.

## [1.0.0] - 2026-12-20

Première version publique.

- Passerelle audio SvxLink ↔ Mumble sans carte son (périphérique audio UDP de SvxLink).
- Bot Python basé sur pymumble, avec configuration séparée (`config.ini`).
- Squelch au choix : VOX (SvxLink) ou PTY commandé par le bot (« O » / « Z »).
- Fichier log /var/log/svxlink-mumble-bridge.log (qui parle, réception réflecteur, erreurs)
  avec rotation automatique (logrotate), en plus de journalctl.
- Certificat client du bot créé automatiquement (enregistrement Mumble possible).
- Compatibilité Python 3.12+ (`ssl.wrap_socket`) et correctif protobuf automatique.
- `installer.sh` : garde le `svxlink.conf` existant, sauvegarde avant chaque étape,
  retour automatique si SvxLink ne redémarre pas.
- `restaurer.sh` et `desinstaller.sh`.
- Documentation PDF : installation, utilisation, réglages, certificat, dépannage.

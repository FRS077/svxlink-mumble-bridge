# Historique des versions

SvxLink ↔ Mumble Bridge, par FRS077 Romuald pour le réseau RNFA.

## [1.0.1] - 2026-12-20

Corrections après la première mise en service sur le nœud RNFA-GW.

- **Squelch PTY** : le bot ouvre directement la cible du PTY (`/dev/pts/N`).
  Corrige « Permission denied » sur `/tmp` (protection `protected_symlinks` de Linux).
- **Refus du serveur Mumble** : message clair dans le log avec la cause et la solution
  (mot de passe incorrect, nom déjà enregistré, certificat exigé, bannissement, nom déjà utilisé).
  Le bot s'arrête proprement au lieu de rester figé, et affiche « Connecté » seulement
  quand la connexion est réellement établie.
- **Service** : 30 s entre deux essais (au lieu de 5 s) pour éviter le bannissement
  automatique du serveur Mumble après trop d'échecs.
- **Installateur** : si les sections Mumble sont déjà dans `svxlink.conf`, elles sont conservées
  et aucun `svxlink.d/mumble.conf` n'est ajouté (un éventuel doublon est retiré et sauvegardé).
  On peut donc relancer `installer.sh` sans risque pour mettre à jour.
- **Documentation** : choix de la logique reliée à Mumble, salon du bot, serveur qui exige
  un certificat, nouvelles entrées de dépannage.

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

# Historique des versions

SvxLink ↔ Mumble Bridge, par FRS077 Romuald pour le réseau RNFA.

## [1.4.0] - 2026-12-23

- **Dashboard en deux parties** :
  - `index.php` : page **publique** en lecture seule, sans mot de passe (état de la passerelle,
    passages du jour, derniers à parler, activité récente). Option, activée par défaut.
  - `admin.php` : **administration** protégée par mot de passe (boutons, journal complet,
    mise à jour).
- **Mise à jour depuis le dashboard** : bouton « Mettre à jour maintenant » dans `admin.php`,
  avec confirmation, progression en direct et commande de retour en arrière. Même script
  qu'en SSH (`mettre-a-jour.sh --dashboard`), même sauvegarde automatique. **Désactivé par
  défaut** ; l'installateur du dashboard refuse de l'activer si le script ou l'un de ses
  dossiers parents est modifiable par un autre utilisateur que root.
- **Dashboard multilingue** : français, anglais, italien, espagnol, portugais, allemand,
  néerlandais. Sélecteur à drapeaux (dessinés en SVG : ils s'affichent aussi sous Windows),
  langue du navigateur par défaut puis choix mémorisé. Dates et heures au format de chaque
  langue, jour de la semaine compris (en français : « mercredi 23/12/2026 11:41:05 »).
  Seule la langue choisie est chargée (fichier de 4 Ko).
- `mettre-a-jour.sh --dashboard` : mode sans question, journal
  `/var/log/svxlink-mumble-bridge-update.log`, ligne de résultat finale.

## [1.3.0] - 2026-12-23

- **Mise à jour depuis GitHub** : `mettre-a-jour.sh` met à jour le bot et le dashboard
  (git pull, ou archive GitHub sans git), avec sauvegarde, sans toucher à `svxlink.conf`,
  au certificat ni aux identifiants. Ajoute seulement les nouveaux réglages absents de
  `config.ini`. Refuse de revenir à une version plus ancienne sans confirmation.
  `--verifier` affiche seulement les versions.
- **Dashboard** : versions du bot et du dashboard, encadré « Mise à jour disponible »
  avec la commande à lancer (vérification sur GitHub toutes les 6 h).
- **Installateur** : pour une nouvelle installation, choix de la logique SvxLink reliée
  à Mumble, et option `MUTE_FIRST_TX_LOC=0`. Noms par défaut génériques (`SvxLink-GW`).
- Fichier `VERSION` à la racine du dépôt.

## [1.2.0] - 2026-12-22

Stabilité, après les essais en service.

- **Flux audio continu vers SvxLink** : le bot envoie une trame toutes les 20 ms,
  la voix ou du silence. Corrige le squelch VOX qui restait **bloqué ouvert**
  (ce qui coupait ensuite tout le sens réseau → Mumble) ou qui **hachait** les passages.
- **Tampon anti-gigue** de 60 ms au début de chaque parole : plus de micro-coupures.
- **Durée minimale de passage** en PTY (`min_tx_ms`, 2500 ms par défaut) : même un
  clic de PTT dure au moins 2,5 s. Évite les « PTT courts » qu'un réflecteur protégé
  (anti-PTT intempestif) peut sanctionner par un bannissement de la passerelle.
- **Squelch PTY par défaut** pour les nouvelles installations (VOX reste possible).
- **Documentation** : réglage `MUTE_FIRST_TX_LOC=0` des logiques réflecteur (plus besoin
  d'un « coup de PTT » avant de parler quand le TG a été désélectionné), réflecteurs avec
  protection anti-PTT intempestif, autre bot Mumble dans le même salon, flux continu,
  nouvelles entrées de dépannage.

## [1.1.0] - 2026-12-20

- **Dashboard web PHP** (`dashboard/`) avec identifiant et mot de passe :
  - état du bot, de SvxLink et du serveur Mumble ;
  - statistiques du jour (passages Mumble → réseau, réseau → Mumble, erreurs) ;
  - derniers à avoir parlé depuis Mumble ;
  - journal en direct avec filtres (tout, Mumble → réseau, réseau → Mumble, erreurs) ;
  - boutons Démarrer / Redémarrer / Arrêter le bot, Redémarrer SvxLink, Statut.
- Sécurité : mot de passe haché, 5 essais maximum par 15 minutes, jeton anti-CSRF,
  session expirée après 8 h, configuration hors du dossier web, et le serveur web
  ne peut lancer que 4 commandes précises (sudoers).
- `dashboard/installer-dashboard.sh` : installation avec sauvegarde avant chaque étape,
  et `--supprimer` pour tout retirer.

## [1.0.1] - 2026-12-20

Corrections après les premières mises en service.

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

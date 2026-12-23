# SvxLink ↔ Mumble Bridge

**🇫🇷 [Français](#-français) · 🇬🇧 [English](#-english)**

**Créateur / Author : FRS077 Romuald, réseau RNFA / RNFA network**
📧 Contact : [contact.amc62@orange.fr](mailto:contact.amc62@orange.fr)
🔗 Dépôt / Repository : [github.com/FRS077/svxlink-mumble-bridge](https://github.com/FRS077/svxlink-mumble-bridge)
© 2026-2027 FRS077 Romuald. [Licence MIT / MIT License](LICENSE) · Version 1.4.0

---

## 🇫🇷 Français

Passerelle audio entre **SvxLink** et un serveur **Mumble**, **sans carte son**.
Prévue pour un serveur Linux ou un VPS sur lequel SvxLink et Mumble tournent ensemble.

### Principe

```
  Utilisateurs Mumble
          │  (Opus, port 64738)
          ▼
  Bot « SvxLink-GW »  (bridge.py, service svx-mumble)
     │ envoie vers 127.0.0.1:10000         ▲ reçoit sur 127.0.0.1:10001
     ▼                                      │
  SvxLink  [MumbleRx]  ──  MumbleLogic  ──  [MumbleTx]
                              │
                         MumbleLink
                              │
                       ReflectorLogic  (réflecteur, TG 59)
```

- SvxLink utilise son **périphérique audio UDP** (`AUDIO_DEV=udp:…`) à la place d'une carte son.
- Un bot Python ([pymumble](https://github.com/azlux/pymumble)) se connecte à Mumble et fait le pont.
- Audio : PCM 16 bits, 48 000 Hz, mono, uniquement en local (127.0.0.1).
- Deux ports, un par sens (10000 et 10001). Un seul port enverrait le son de SvxLink à SvxLink lui-même.

### Fonctionnalités

- Aucune carte son nécessaire, ni réelle ni virtuelle.
- Squelch au choix : **VOX** (SvxLink) ou **PTY** commandé par le bot (« O » / « Z »).
- Certificat client du bot créé automatiquement, pour pouvoir l'enregistrer dans Mumble.
- Fichier log `/var/log/svxlink-mumble-bridge.log` avec rotation automatique.
- Installation qui **garde votre `svxlink.conf`** et fait une **sauvegarde avant chaque étape**.
- Retour automatique à l'ancienne config si SvxLink ne redémarre pas.
- Scripts de restauration et de désinstallation.
- **Dashboard web PHP** avec identifiant et mot de passe : état, statistiques, journal en direct,
  démarrer / arrêter / redémarrer.

### Prérequis

- Debian 11/12/13 ou Ubuntu 22.04/24.04 (x86_64)
- SvxLink avec le périphérique audio `udp` (version récente)
- Un serveur Mumble (mumble-server / murmur) joignable
- Un accès root

### Installation

```bash
git clone https://github.com/FRS077/svxlink-mumble-bridge.git
cd svxlink-mumble-bridge
sudo bash installer.sh
```

L'installateur :

1. demande les réglages Mumble (adresse, port, nom du bot, mot de passe, salon) ;
2. **garde votre `svxlink.conf`** : il ajoute seulement `MumbleLogic`, `MumbleLink` et
   `CARD_CHANNELS=1` dans `[GLOBAL]`, et copie les sections dans `/etc/svxlink/svxlink.d/mumble.conf` ;
3. installe Python, pymumble et libopus dans un environnement isolé (`/opt/svx-mumble/venv`) ;
4. crée la configuration privée `/opt/svx-mumble/config.ini` et le certificat client du bot ;
5. installe le service `svx-mumble` et la rotation du log, puis démarre le bot.

**Une sauvegarde datée est faite avant chaque étape**, dans `/root/sauvegardes/`.

Sans git : bouton **Code → Download ZIP** sur GitHub, puis décompresser sur le serveur.

### Mise à jour

```bash
cd svxlink-mumble-bridge
sudo bash mettre-a-jour.sh              # met à jour le bot et le dashboard
sudo bash mettre-a-jour.sh --verifier   # affiche seulement les versions
```

Le script récupère la dernière version sur GitHub (git, ou archive si pas de git), fait une
sauvegarde, puis met à jour le bot et le dashboard. Il ne touche pas à `svxlink.conf`, au
certificat ni aux identifiants, et ajoute seulement les nouveaux réglages absents de `config.ini`.
Seul le bot redémarre. Le dashboard signale aussi quand une nouvelle version est disponible.
Si vous avez mis les sections Mumble directement dans `svxlink.conf`, l'installateur les garde
et n'ajoute rien dans `svxlink.d/`.

### Utilisation

```bash
systemctl status svxlink svx-mumble          # état
tail -f /var/log/svxlink-mumble-bridge.log   # log du bot en direct
grep "parle" /var/log/svxlink-mumble-bridge.log   # qui a parlé depuis Mumble
journalctl -u svx-mumble -u svxlink -f       # logs système (bot + SvxLink)
systemctl restart svx-mumble                 # redémarrer le bot
```

Rejoignez le salon du bot dans Mumble et parlez. Le trafic du réflecteur est joué dans ce salon.
⚠️ Mumble ne fait entendre que les personnes **du même salon** : pour entendre le bot, soyez dans son salon.

### Dashboard web

Petit tableau de bord PHP en deux parties :

- **`index.php`** : page **publique** en lecture seule, sans mot de passe (état de la passerelle,
  passages du jour, derniers à parler). Option, activée par défaut.
- **`admin.php`** : **administration** protégée par mot de passe (démarrer, arrêter, redémarrer,
  statut, journal complet) et, en option, bouton **« Mettre à jour »**.

Le dashboard est disponible en **7 langues** (🇫🇷 FR, 🇺🇸 EN, 🇮🇹 IT, 🇪🇸 ES, 🇧🇷 PT, 🇩🇪 DE, 🇳🇱 NL),
avec les dates et heures au format de chaque langue. La langue du navigateur est choisie
automatiquement, puis le choix est mémorisé. Ajouter une langue = ajouter un fichier `dashboard/lang/xx.json`.

![Dashboard](docs/dashboard.png)

```bash
sudo bash dashboard/installer-dashboard.sh
```

L'installateur demande le dossier web (par défaut `/var/www/html/mumble-bridge`), l'identifiant
et le mot de passe, la page publique (oui par défaut) et la mise à jour depuis le dashboard
(**non** par défaut), puis fait une sauvegarde avant chaque étape. La mise à jour depuis le
dashboard n'est acceptée que si le script et ses dossiers ne sont modifiables que par root. Le serveur web reçoit le droit
de lancer **uniquement** 4 commandes : démarrer, arrêter et redémarrer le bot, et redémarrer SvxLink.
Pour le retirer : `sudo bash dashboard/installer-dashboard.sh --supprimer`.

### Squelch : VOX ou PTY

| | VOX | PTY (par défaut, commandé par le bot) |
|---|---|---|
| `svxlink.d/mumble.conf` | `SQL_DET=VOX` | `SQL_DET=PTY` + `PTY_PATH=/tmp/svx_mumble_sql` |
| `config.ini` | `mode = vox` | `mode = pty` |
| Avantage | Simple | Conseillé : net, jamais bloqué, durée minimale anti PTT court |

Les deux exemples se trouvent dans `svxlink/mumble.conf`. Après un changement, redémarrez SvxLink d'abord, puis le bot.

### Régler les volumes

Dans les sections Mumble de SvxLink (`svxlink.d/mumble.conf` ou `svxlink.conf`), en dB, par pas de 3 :

| Sens | Section | Paramètre |
|---|---|---|
| Mumble → réseau | `[MumbleRx]` | `PREAMP=0` |
| Réseau → Mumble | `[MumbleTx]` | `MASTER_GAIN=0` |

Puis `systemctl restart svxlink`. En VOX, monter `PREAMP` rend aussi le squelch plus sensible.

### Réglages conseillés côté réflecteur

Dans vos sections `[ReflectorLogic…]` de `svxlink.conf` :

```ini
MUTE_FIRST_TX_LOC=0
```

Sans ce réglage, SvxLink coupe le premier passage après une resélection du TG (au bout de
`TG_SELECT_TIMEOUT` sans trafic) : il faut alors un « coup de PTT » avant de parler.

Si votre réflecteur bannit les PTT trop courts (protection anti-PTT intempestif), gardez le
squelch **PTY** avec `min_tx_ms = 2500` : aucun passage venant de Mumble ne dure moins de 2,5 s.

### Certificat Mumble

`installer.sh` crée un certificat client (`/opt/svx-mumble/bot.crt` et `bot.key`, valable 10 ans) qui sert
d'identité au bot. Pour réserver son nom et lui donner des droits (ACL), enregistrez-le une fois
depuis un client Mumble administrateur : clic droit sur le bot, puis **Enregistrer**.

### Sauvegardes, restauration, désinstallation

```bash
sudo bash restaurer.sh                       # liste les sauvegardes
sudo bash restaurer.sh /root/sauvegardes/<dossier>
sudo bash desinstaller.sh                    # retire la passerelle (sauvegarde d'abord)
```

### Documentation

La documentation complète (réglages, certificat, log, dépannage, aide-mémoire) est dans
[`docs/Passerelle-SvxLink-Mumble-Documentation.pdf`](docs/Passerelle-SvxLink-Mumble-Documentation.pdf).

### Sécurité

- Ne publiez jamais `config.ini`, `bot.key` / `bot.crt` ni un `svxlink.conf` contenant vos `AUTH_KEY`.
  Le fichier `.gitignore` les exclut déjà.
- Les ports 10000 et 10001 n'écoutent que sur 127.0.0.1 : ne les ouvrez pas dans le pare-feu.

### Auteur et licence

**FRS077 Romuald, réseau RNFA**. Copyright © 2026-2027 FRS077 Romuald.

Projet sous licence MIT : vous pouvez l'utiliser, le modifier et le redistribuer, à condition de
**conserver la mention du créateur et la licence**.

Contact : **[contact.amc62@orange.fr](mailto:contact.amc62@orange.fr)**

Merci de signaler les bugs et suggestions dans l'onglet *Issues* du dépôt, ou par e-mail.

---

## 🇬🇧 English

Audio bridge between **SvxLink** and a **Mumble** server, **without any sound card**.
Designed for a Linux server or VPS running both SvxLink and Mumble.

### How it works

```
  Mumble users
          │  (Opus, port 64738)
          ▼
  "SvxLink-GW" bot  (bridge.py, svx-mumble service)
     │ sends to 127.0.0.1:10000            ▲ receives on 127.0.0.1:10001
     ▼                                      │
  SvxLink  [MumbleRx]  ──  MumbleLogic  ──  [MumbleTx]
                              │
                         MumbleLink
                              │
                       ReflectorLogic  (reflector, TG 59)
```

- SvxLink uses its **UDP audio device** (`AUDIO_DEV=udp:…`) instead of a sound card.
- A Python bot ([pymumble](https://github.com/azlux/pymumble)) connects to Mumble and bridges the audio.
- Audio: 16-bit PCM, 48,000 Hz, mono, local only (127.0.0.1).
- Two ports, one per direction (10000 and 10001). With a single port, SvxLink would send its audio back to itself.

### Features

- No sound card needed, real or virtual.
- Choice of squelch: **VOX** (SvxLink) or **PTY** controlled by the bot ("O" / "Z").
- Bot client certificate created automatically, so the bot can be registered on Mumble.
- Log file `/var/log/svxlink-mumble-bridge.log` with automatic rotation.
- The installer **keeps your `svxlink.conf`** and **makes a backup before each step**.
- Automatic rollback if SvxLink fails to restart.
- Restore and uninstall scripts.
- **PHP web dashboard** with login and password: status, statistics, live log,
  start / stop / restart.

### Requirements

- Debian 11/12/13 or Ubuntu 22.04/24.04 (x86_64)
- SvxLink with the `udp` audio device (recent version)
- A reachable Mumble server (mumble-server / murmur)
- Root access

### Installation

```bash
git clone https://github.com/FRS077/svxlink-mumble-bridge.git
cd svxlink-mumble-bridge
sudo bash installer.sh
```

The installer:

1. asks for the Mumble settings (address, port, bot name, password, channel);
2. **keeps your `svxlink.conf`**: it only adds `MumbleLogic`, `MumbleLink` and
   `CARD_CHANNELS=1` to `[GLOBAL]`, and copies the sections to `/etc/svxlink/svxlink.d/mumble.conf`;
3. installs Python, pymumble and libopus in an isolated environment (`/opt/svx-mumble/venv`);
4. creates the private configuration `/opt/svx-mumble/config.ini` and the bot client certificate;
5. installs the `svx-mumble` service and log rotation, then starts the bot.

**A dated backup is made before each step**, in `/root/sauvegardes/`.

Without git: **Code → Download ZIP** button on GitHub, then unzip on the server.

### Update

```bash
cd svxlink-mumble-bridge
sudo bash mettre-a-jour.sh              # updates the bot and the dashboard
sudo bash mettre-a-jour.sh --verifier   # only shows the versions
```

The script fetches the latest version from GitHub (git, or archive without git), makes a
backup, then updates the bot and the dashboard. It does not touch `svxlink.conf`, the
certificate or the credentials, and only adds new settings missing from `config.ini`.
Only the bot restarts. The dashboard also shows when a new version is available.
If you put the Mumble sections directly in `svxlink.conf`, the installer keeps them
and adds nothing to `svxlink.d/`.

### Usage

```bash
systemctl status svxlink svx-mumble          # status
tail -f /var/log/svxlink-mumble-bridge.log   # live bot log
grep "parle" /var/log/svxlink-mumble-bridge.log   # who talked from Mumble
journalctl -u svx-mumble -u svxlink -f       # system logs (bot + SvxLink)
systemctl restart svx-mumble                 # restart the bot
```

Join the bot's channel in Mumble and talk. Reflector traffic is played in that channel.
⚠️ Mumble only plays audio from users **in the same channel**: join the bot's channel to hear it.

### Web dashboard

A small PHP dashboard in two parts:

- **`index.php`**: read-only **public** page, no password (bridge status, today's traffic,
  last talkers). Optional, enabled by default.
- **`admin.php`**: password-protected **administration** (start, stop, restart, status,
  full log) and, optionally, an **"Update"** button.

The dashboard is available in **7 languages** (🇫🇷 FR, 🇺🇸 EN, 🇮🇹 IT, 🇪🇸 ES, 🇧🇷 PT, 🇩🇪 DE, 🇳🇱 NL),
with dates and times in each language's format. The browser language is picked automatically,
then the choice is remembered. Adding a language = adding a `dashboard/lang/xx.json` file.

![Dashboard](docs/dashboard.png)

```bash
sudo bash dashboard/installer-dashboard.sh
```

The installer asks for the web folder (default `/var/www/html/mumble-bridge`), the login and the
password, the public page (yes by default) and updates from the dashboard (**no** by default),
and makes a backup before each step. Updating from the dashboard is only accepted when the
script and its folders can only be modified by root. The web server is allowed to run **only** 4 commands:
start, stop and restart the bot, and restart SvxLink.
To remove it: `sudo bash dashboard/installer-dashboard.sh --supprimer`.

### Squelch: VOX or PTY

| | VOX | PTY (default, controlled by the bot) |
|---|---|---|
| `svxlink.d/mumble.conf` | `SQL_DET=VOX` | `SQL_DET=PTY` + `PTY_PATH=/tmp/svx_mumble_sql` |
| `config.ini` | `mode = vox` | `mode = pty` |
| Benefit | Simple | Recommended: clean, never stuck, minimum duration against short PTT |

Both examples are in `svxlink/mumble.conf`. After a change, restart SvxLink first, then the bot.

### Adjusting volume

In the SvxLink Mumble sections (`svxlink.d/mumble.conf` or `svxlink.conf`), in dB, in steps of 3:

| Direction | Section | Setting |
|---|---|---|
| Mumble → network | `[MumbleRx]` | `PREAMP=0` |
| Network → Mumble | `[MumbleTx]` | `MASTER_GAIN=0` |

Then `systemctl restart svxlink`. With VOX, raising `PREAMP` also makes the squelch more sensitive.

### Recommended reflector settings

In your `[ReflectorLogic…]` sections of `svxlink.conf`:

```ini
MUTE_FIRST_TX_LOC=0
```

Without it, SvxLink mutes the first transmission after the TG is selected again (after
`TG_SELECT_TIMEOUT` without traffic): users must "kerchunk" before talking.

If your reflector bans very short PTTs (anti-kerchunk protection), keep the **PTY** squelch
with `min_tx_ms = 2500`: no transmission coming from Mumble lasts less than 2.5 s.

### Mumble certificate

`installer.sh` creates a client certificate (`/opt/svx-mumble/bot.crt` and `bot.key`, valid 10 years) that
serves as the bot's identity. To reserve its name and give it rights (ACL), register it once
from a Mumble admin client: right-click the bot, then **Register**.

### Backup, restore, uninstall

```bash
sudo bash restaurer.sh                       # list backups
sudo bash restaurer.sh /root/sauvegardes/<folder>
sudo bash desinstaller.sh                    # remove the bridge (backup first)
```

### Documentation

The full documentation (settings, certificate, log, troubleshooting, cheat sheet) is in
[`docs/Passerelle-SvxLink-Mumble-Documentation.pdf`](docs/Passerelle-SvxLink-Mumble-Documentation.pdf) (in French).

### Security

- Never publish `config.ini`, `bot.key` / `bot.crt`, or a `svxlink.conf` containing your `AUTH_KEY`s.
  The `.gitignore` file already excludes them.
- Ports 10000 and 10001 listen on 127.0.0.1 only: do not open them in the firewall.

### Author and license

**FRS077 Romuald, RNFA network**. Copyright © 2026-2027 FRS077 Romuald.

MIT licensed project: you may use, modify and redistribute it, provided that you
**keep the author credit and the license**.

Contact: **[contact.amc62@orange.fr](mailto:contact.amc62@orange.fr)**

Please report bugs and suggestions in the repository's *Issues* tab, or by e-mail.

---

## 📁 Arborescence / Repository layout

```
svxlink-mumble-bridge/
├── README.md
├── LICENSE
├── CHANGELOG.md
├── .gitignore
├── VERSION
├── installer.sh            installation (avec sauvegardes / with backups)
├── mettre-a-jour.sh        mise à jour depuis GitHub / update from GitHub
├── restaurer.sh            restauration / restore
├── desinstaller.sh         désinstallation / uninstall
├── dashboard/              dashboard web PHP / PHP web dashboard
│   ├── installer-dashboard.sh
│   ├── index.php (public), admin.php (administration)
│   ├── api.php, lib.php, logout.php
│   ├── lang/ (fr, en, it, es, pt, de, nl .json)
│   ├── config.example.php
│   └── assets/ (style.css, app.js, i18n.js)
├── bridge/
│   ├── bridge.py           le bot / the bot
│   └── config.example.ini  modèle de configuration / config template
├── svxlink/
│   ├── mumble.conf         sections SvxLink (-> /etc/svxlink/svxlink.d/)
│   └── svxlink.conf.exemple  exemple complet / full example
├── systemd/
│   ├── svx-mumble.service
│   └── svxlink-mumble-bridge.logrotate
└── docs/
    ├── Passerelle-SvxLink-Mumble-Documentation.pdf
    ├── dashboard.png
    └── dashboard-public.png
```

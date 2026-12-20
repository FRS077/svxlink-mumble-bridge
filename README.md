# SvxLink ↔ Mumble Bridge

Passerelle audio entre **SvxLink** et un serveur **Mumble**, **sans carte son**.
Prévue pour un VPS (OVH ou autre) sur lequel SvxLink et Mumble tournent ensemble.

**Créateur : FRS077 Romuald, pour le réseau RNFA**
© 2026-2027 FRS077 Romuald. Distribué sous [licence MIT](LICENSE).

---

## Principe

```
  Utilisateurs Mumble
          │  (Opus, port 64738)
          ▼
  Bot « RNFA-GW »  (bridge.py, service svx-mumble)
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

## Prérequis

- Debian 11/12/13 ou Ubuntu 22.04/24.04 (x86_64)
- SvxLink avec le périphérique audio `udp` (version récente)
- Un serveur Mumble (mumble-server / murmur) joignable
- Un accès root

## Installation

```bash
git clone https://github.com/VOTRE_COMPTE/svxlink-mumble-bridge.git
cd svxlink-mumble-bridge
sudo bash installer.sh
```

L'installateur :

1. demande les réglages Mumble (adresse, port, nom du bot, mot de passe, salon) ;
2. **garde votre `svxlink.conf`** : il ajoute seulement `MumbleLogic`, `MumbleLink` et
   `CARD_CHANNELS=1` dans `[GLOBAL]`, et copie les sections dans `/etc/svxlink/svxlink.d/mumble.conf` ;
3. installe Python, pymumble et libopus dans un environnement isolé (`/opt/svx-mumble/venv`) ;
4. crée la configuration privée `/opt/svx-mumble/config.ini` et le certificat client du bot ;
5. installe et démarre le service `svx-mumble`.

**Une sauvegarde datée est faite avant chaque étape**, dans `/root/sauvegardes/`.
Si SvxLink ne redémarre pas, l'ancienne configuration est remise automatiquement.

## Utilisation

```bash
systemctl status svxlink svx-mumble          # état
tail -f /var/log/svxlink-mumble-bridge.log   # log du bot en direct
journalctl -u svx-mumble -u svxlink -f       # logs système (bot + SvxLink)
systemctl restart svx-mumble                 # redémarrer le bot
```

Rejoignez le salon du bot dans Mumble et parlez. Le trafic du réflecteur est joué dans ce salon.

## Certificat Mumble

`installer.sh` crée un certificat client (`/opt/svx-mumble/bot.crt` et `bot.key`) qui sert
d'identité au bot. Pour réserver son nom et lui donner des droits (ACL), enregistrez-le une fois
depuis un client Mumble administrateur : clic droit sur le bot, puis **Enregistrer**.

## Sauvegardes, restauration, désinstallation

```bash
sudo bash restaurer.sh                       # liste les sauvegardes
sudo bash restaurer.sh /root/sauvegardes/<dossier>
sudo bash desinstaller.sh                    # retire la passerelle (sauvegarde d'abord)
```

## Arborescence

```
svxlink-mumble-bridge/
├── README.md
├── LICENSE
├── CHANGELOG.md
├── installer.sh            installation (avec sauvegardes)
├── restaurer.sh            retour à une sauvegarde
├── desinstaller.sh         désinstallation propre
├── bridge/
│   ├── bridge.py           le bot passerelle
│   └── config.example.ini  modèle de configuration
├── svxlink/
│   ├── mumble.conf         sections SvxLink (-> /etc/svxlink/svxlink.d/)
│   └── svxlink.conf.exemple  exemple complet (valeurs à remplacer)
├── systemd/
│   ├── svx-mumble.service
│   └── svxlink-mumble-bridge.logrotate
└── docs/
    └── Passerelle-SvxLink-Mumble-Documentation.pdf
```

## Documentation

La documentation complète (réglages, certificat, dépannage, aide-mémoire) est dans
[`docs/Passerelle-SvxLink-Mumble-Documentation.pdf`](docs/Passerelle-SvxLink-Mumble-Documentation.pdf).

## Sécurité

- Ne publiez jamais `config.ini`, `bot.key` ni un `svxlink.conf` contenant vos `AUTH_KEY`.
  Le fichier `.gitignore` les exclut déjà.
- Les ports 10000 et 10001 n'écoutent que sur 127.0.0.1 : ne les ouvrez pas dans le pare-feu.

## Auteur et licence

**FRS077 Romuald, réseau RNFA**. Copyright © 2026-2027 FRS077 Romuald.

Projet sous licence MIT : vous pouvez l'utiliser, le modifier et le redistribuer, à condition de
**conserver la mention du créateur et la licence**.

Merci de signaler les bugs et suggestions dans l'onglet *Issues* du dépôt.

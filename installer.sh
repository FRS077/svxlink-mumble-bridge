#!/bin/bash
# =========================================================================
#  SvxLink <-> Mumble Bridge - installation
#  Créateur : FRS077 Romuald - Réseau RNFA
#  Copyright (c) 2026-2027 FRS077 Romuald - Licence MIT (voir LICENSE)
#
#  - garde VOTRE svxlink.conf : n'ajoute que MumbleLogic / MumbleLink /
#    CARD_CHANNELS dans [GLOBAL], les sections vont dans svxlink.d/
#  - sauvegarde AVANT chaque modification dans /root/sauvegardes/
#  - retour automatique à l'ancienne config si SvxLink ne redémarre pas
#
#  Usage :  sudo bash installer.sh
# =========================================================================
set -u
VERSION="$(cat "$(dirname "$0")/VERSION" 2>/dev/null || echo "?")"
SRC="$(cd "$(dirname "$0")" && pwd)"
BK_ROOT=/root/sauvegardes
CONF=/etc/svxlink/svxlink.conf
APP=/opt/svx-mumble
MARK_BEGIN="# >>> svx-mumble >>>"
MARK_END="# <<< svx-mumble <<<"

echo "=================================================================="
echo " SvxLink <-> Mumble Bridge v$VERSION"
echo " Créateur : FRS077 Romuald - Réseau RNFA - (c) 2026-2027"
echo "=================================================================="

[ "$(id -u)" -eq 0 ] || { echo "Lancer en root : sudo bash $0"; exit 1; }
for f in bridge/bridge.py bridge/config.example.ini svxlink/mumble.conf systemd/svx-mumble.service systemd/svxlink-mumble-bridge.logrotate; do
  [ -f "$SRC/$f" ] || { echo "Fichier manquant : $SRC/$f"; exit 1; }
done
[ -f "$CONF" ] || { echo "Introuvable : $CONF (SvxLink est-il installé ?)"; exit 1; }

# ------------------------------------------------------------------------
sauve() {
  local d="$BK_ROOT/$(date +%F_%H%M%S)_$1"
  mkdir -p "$d"
  cp -a /etc/svxlink "$d/"
  if [ -d "$APP" ]; then
    mkdir -p "$d/svx-mumble"
    find "$APP" -mindepth 1 -maxdepth 1 ! -name venv -exec cp -a {} "$d/svx-mumble/" \;
  fi
  [ -f /etc/systemd/system/svx-mumble.service ] && cp -a /etc/systemd/system/svx-mumble.service "$d/"
  echo "$d"
}

restore_svxlink() {
  echo "  !! SvxLink ne démarre pas : restauration de $1"
  rm -rf /etc/svxlink
  cp -a "$1/svxlink" /etc/svxlink
  systemctl restart svxlink
  journalctl -u svxlink -n 30 --no-pager
  exit 1
}

# Dossier CFG_DIR (svxlink.d) déclaré dans svxlink.conf
CFG_DIR=$(grep -E '^[[:space:]]*CFG_DIR=' "$CONF" | head -n1 | cut -d= -f2- | tr -d '"[:space:]')
if [ -n "$CFG_DIR" ]; then
  case "$CFG_DIR" in /*) ;; *) CFG_DIR="/etc/svxlink/$CFG_DIR" ;; esac
fi

# ------------------------------------------------------------------------
echo
echo "=== Étape 1/5 : réglages du bot Mumble ==="
if [ -f "$APP/config.ini" ]; then
  echo "  $APP/config.ini existe déjà : conservé."
else
  read -r -p "  Adresse du serveur Mumble [127.0.0.1] : " M_HOST; M_HOST=${M_HOST:-127.0.0.1}
  read -r -p "  Port Mumble [64738] : " M_PORT;               M_PORT=${M_PORT:-64738}
  read -r -p "  Nom du bot dans Mumble [SvxLink-GW] : " M_USER;  M_USER=${M_USER:-SvxLink-GW}
  read -r -s -p "  Mot de passe du serveur Mumble (caché) : " M_PASS; echo
  read -r -p "  Salon à rejoindre (vide = racine) : " M_CHAN
fi


# Logique SvxLink à relier à Mumble (nouvelle installation seulement)
LINK_LOGIC=""; MUTE_FIRST="non"
ALREADY=0
grep -qE '^\[MumbleLogic\]' "$CONF" && ALREADY=1
[ -n "$CFG_DIR" ] && [ -f "$CFG_DIR/mumble.conf" ] && ALREADY=1
if [ "$ALREADY" -eq 0 ]; then
  LOGIC_LIST=$(grep -E '^LOGICS=' "$CONF" | head -n1 | cut -d= -f2- | tr -d '"[:space:]' | tr ',' '\n' | grep -v '^MumbleLogic$' | grep .)
  DEFAULT_LOGIC=$(echo "$LOGIC_LIST" | grep -i reflector | head -n1)
  [ -z "$DEFAULT_LOGIC" ] && DEFAULT_LOGIC=$(echo "$LOGIC_LIST" | head -n1)
  echo
  echo "  Logiques SvxLink trouvées : $(echo $LOGIC_LIST)"
  read -r -p "  Logique à relier à Mumble [${DEFAULT_LOGIC:-ReflectorLogic}] : " LINK_LOGIC
  LINK_LOGIC=${LINK_LOGIC:-${DEFAULT_LOGIC:-ReflectorLogic}}
  if ! grep -qE "^\[$LINK_LOGIC\]" "$CONF"; then
    echo "  !! Section [$LINK_LOGIC] introuvable dans $CONF : vérifiez le nom."; exit 1
  fi
  echo
  echo "  Conseillé : MUTE_FIRST_TX_LOC=0 dans [$LINK_LOGIC]. Sans ce réglage, SvxLink coupe"
  echo "  le 1er passage après une resélection du TG (il faut un « coup de PTT » avant de parler)."
  read -r -p "  Ajouter MUTE_FIRST_TX_LOC=0 dans [$LINK_LOGIC] ? (oui/non) [non] : " MUTE_FIRST
  MUTE_FIRST=${MUTE_FIRST:-non}
fi

# ------------------------------------------------------------------------
echo
echo "=== Étape 2/5 : sauvegarde + configuration SvxLink ==="
BK1=$(sauve avant_svxlink)
echo "  Sauvegarde : $BK1"

# Sections Mumble
if grep -qE '^\[MumbleLogic\]' "$CONF"; then
  # Sections Mumble déjà présentes dans svxlink.conf : on n'y touche pas
  echo "  Sections Mumble déjà présentes dans $CONF : conservées telles quelles"
  if [ -n "$CFG_DIR" ] && [ -f "$CFG_DIR/mumble.conf" ]; then
    mv "$CFG_DIR/mumble.conf" "$BK1/mumble.conf.doublon"
    echo "  Doublon $CFG_DIR/mumble.conf retiré (copie dans $BK1)"
  fi
elif [ -n "$CFG_DIR" ] && [ -d "$CFG_DIR" ]; then
  sed "s/^CONNECT_LOGICS=MumbleLogic,.*/CONNECT_LOGICS=MumbleLogic,$LINK_LOGIC/" "$SRC/svxlink/mumble.conf" > "$CFG_DIR/mumble.conf"
  echo "  Sections installées dans $CFG_DIR/mumble.conf (Mumble relié à $LINK_LOGIC)"
else
  { echo; echo "$MARK_BEGIN"; sed "s/^CONNECT_LOGICS=MumbleLogic,.*/CONNECT_LOGICS=MumbleLogic,$LINK_LOGIC/" "$SRC/svxlink/mumble.conf"; echo "$MARK_END"; } >> "$CONF"
  echo "  Sections ajoutées à la fin de $CONF (pas de CFG_DIR, Mumble relié à $LINK_LOGIC)"
fi

# MUTE_FIRST_TX_LOC=0 dans la logique reliée (si demandé)
if [ "$MUTE_FIRST" = "oui" ] && [ -n "$LINK_LOGIC" ]; then
  if awk -v S="[$LINK_LOGIC]" '$0==S{f=1;next} /^\[/{f=0} f&&/^MUTE_FIRST_TX_LOC=/{x=1} END{exit x}' "$CONF"; then
    sed -i "/^\[$LINK_LOGIC\]$/a MUTE_FIRST_TX_LOC=0" "$CONF"
  else
    sed -i "/^\[$LINK_LOGIC\]$/,/^\[/ s/^MUTE_FIRST_TX_LOC=.*/MUTE_FIRST_TX_LOC=0/" "$CONF"
  fi
  echo "  MUTE_FIRST_TX_LOC=0 réglé dans [$LINK_LOGIC]"
fi

# [GLOBAL] : LOGICS, LINKS, CARD_SAMPLE_RATE, CARD_CHANNELS
sed -i 's/\r$//' "$CONF"
if grep -qE '^LOGICS=' "$CONF"; then
  grep -qE '^LOGICS=.*\bMumbleLogic\b' "$CONF" || sed -i -E '/^LOGICS=/ s/[[:space:]]*$/,MumbleLogic/' "$CONF"
else
  sed -i '/^\[GLOBAL\]/a LOGICS=MumbleLogic' "$CONF"
fi
if grep -qE '^LINKS=' "$CONF"; then
  grep -qE '^LINKS=.*\bMumbleLink\b' "$CONF" || sed -i -E '/^LINKS=/ s/[[:space:]]*$/,MumbleLink/' "$CONF"
else
  sed -i '/^\[GLOBAL\]/a LINKS=MumbleLink' "$CONF"
fi
if grep -qE '^CARD_SAMPLE_RATE=' "$CONF"; then
  sed -i -E 's/^CARD_SAMPLE_RATE=.*/CARD_SAMPLE_RATE=48000/' "$CONF"
else
  sed -i '/^\[GLOBAL\]/a CARD_SAMPLE_RATE=48000' "$CONF"
fi
if grep -qE '^CARD_CHANNELS=' "$CONF"; then
  sed -i -E 's/^CARD_CHANNELS=.*/CARD_CHANNELS=1/' "$CONF"
else
  sed -i '/^CARD_SAMPLE_RATE=/a CARD_CHANNELS=1' "$CONF"
fi
echo "  [GLOBAL] mis à jour :"
grep -E '^(LOGICS|LINKS|CARD_SAMPLE_RATE|CARD_CHANNELS)=' "$CONF" | sed 's/^/    /'

systemctl restart svxlink
sleep 4
systemctl is-active --quiet svxlink || restore_svxlink "$BK1"
echo "  SvxLink OK."

# ------------------------------------------------------------------------
echo
echo "=== Étape 3/5 : sauvegarde + dépendances Python ==="
BK2=$(sauve avant_dependances)
echo "  Sauvegarde : $BK2"
apt-get update -qq
apt-get install -y python3-venv python3-pip libopus0 openssl
mkdir -p "$APP"
[ -d "$APP/venv" ] || python3 -m venv "$APP/venv"
"$APP/venv/bin/pip" install -q --upgrade pip
"$APP/venv/bin/pip" install -q pymumble || { echo "  !! échec installation pymumble"; exit 1; }
if ! "$APP/venv/bin/python" -c "import pymumble_py3" 2>/dev/null; then
  echo "  Correction de compatibilité protobuf"
  "$APP/venv/bin/pip" install -q "protobuf==3.20.3"
fi
"$APP/venv/bin/python" -c "import pymumble_py3" || { echo "  !! pymumble ne se charge pas"; exit 1; }

# ------------------------------------------------------------------------
echo
echo "=== Étape 4/5 : sauvegarde + bot, configuration et certificat ==="
BK3=$(sauve avant_bot)
echo "  Sauvegarde : $BK3"
cp "$SRC/bridge/bridge.py" "$APP/bridge.py"
cp "$SRC/bridge/config.example.ini" "$APP/config.example.ini"
for doc in README.md LICENSE CHANGELOG.md VERSION; do
  [ -f "$SRC/$doc" ] && cp "$SRC/$doc" "$APP/"
done
chmod 755 "$APP/bridge.py"
echo "$SRC" > "$APP/source_dir"

if [ ! -f "$APP/config.ini" ]; then
  cat > "$APP/config.ini" <<EOF
# SvxLink <-> Mumble Bridge - FRS077 Romuald - Réseau RNFA - (c) 2026-2027
# Fichier privé : ne pas publier.

[mumble]
host = $M_HOST
port = $M_PORT
user = $M_USER
password = $M_PASS
channel = $M_CHAN
certfile = $APP/bot.crt
keyfile = $APP/bot.key

[svxlink]
rx_host = 127.0.0.1
rx_port = 10000
listen_host = 127.0.0.1
listen_port = 10001
continuous_audio = yes

[squelch]
# pty (conseillé) ou vox : doit correspondre à SQL_DET de [MumbleRx]
mode = pty
pty_path = /tmp/svx_mumble_sql
hangtime_ms = 600
min_tx_ms = 2500

[log]
file = /var/log/svxlink-mumble-bridge.log
EOF
  echo "  Configuration créée : $APP/config.ini"
fi
chmod 600 "$APP/config.ini"

if [ ! -f "$APP/bot.crt" ] || [ ! -f "$APP/bot.key" ]; then
  CN=$(grep -E '^[[:space:]]*user[[:space:]]*=' "$APP/config.ini" | head -n1 | cut -d= -f2- | xargs)
  echo "  Création du certificat client du bot (CN=${CN:-SvxLink-GW}, 10 ans)"
  openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$APP/bot.key" -out "$APP/bot.crt" \
    -subj "/CN=${CN:-SvxLink-GW}/O=SvxLink-Mumble-Bridge" 2>/dev/null
  chmod 600 "$APP/bot.key" "$APP/bot.crt"
else
  echo "  Certificat existant conservé ($APP/bot.crt)"
fi

# ------------------------------------------------------------------------
echo
echo "=== Étape 5/5 : sauvegarde + service systemd ==="
BK4=$(sauve avant_service)
echo "  Sauvegarde : $BK4"
cp "$SRC/systemd/svx-mumble.service" /etc/systemd/system/svx-mumble.service
cp "$SRC/systemd/svxlink-mumble-bridge.logrotate" /etc/logrotate.d/svxlink-mumble-bridge
chmod 644 /etc/logrotate.d/svxlink-mumble-bridge
touch /var/log/svxlink-mumble-bridge.log && chmod 640 /var/log/svxlink-mumble-bridge.log
systemctl daemon-reload
systemctl enable svx-mumble >/dev/null 2>&1
systemctl restart svx-mumble
sleep 5
systemctl --no-pager status svx-mumble | head -n 12
echo
journalctl -u svx-mumble -n 12 --no-pager
echo
echo "Ports UDP :"
ss -ulpn | grep -E ':1000[01]' | sed 's/^/  /'
echo
echo "=================================================================="
echo " Terminé. Sauvegarde d'origine : $BK1"
echo " Log du bot     : tail -f /var/log/svxlink-mumble-bridge.log"
echo " Logs en direct : journalctl -u svx-mumble -u svxlink -f"
echo " Tout annuler   : sudo bash $SRC/restaurer.sh $BK1"
echo " Mettre à jour  : sudo bash $SRC/mettre-a-jour.sh"
echo " Désinstaller   : sudo bash $SRC/desinstaller.sh"
echo "=================================================================="

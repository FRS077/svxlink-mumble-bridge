#!/bin/bash
# =========================================================================
#  SvxLink <-> Mumble Bridge - désinstallation
#  Créateur : FRS077 Romuald - Réseau RNFA - (c) 2026-2027 - Licence MIT
#
#  Retire la passerelle et remet SvxLink sans Mumble.
#  Une sauvegarde complète est faite avant (certificat et config.ini inclus).
#  Usage : sudo bash desinstaller.sh
# =========================================================================
BK_ROOT=/root/sauvegardes
CONF=/etc/svxlink/svxlink.conf
APP=/opt/svx-mumble

[ "$(id -u)" -eq 0 ] || { echo "Lancer en root : sudo bash $0"; exit 1; }

read -r -p "Désinstaller la passerelle SvxLink <-> Mumble ? (oui/non) " R
[ "$R" = "oui" ] || { echo "Annulé."; exit 0; }

D="$BK_ROOT/$(date +%F_%H%M%S)_avant_desinstallation"
mkdir -p "$D"
cp -a /etc/svxlink "$D/"
if [ -d "$APP" ]; then
  mkdir -p "$D/svx-mumble"
  find "$APP" -mindepth 1 -maxdepth 1 ! -name venv -exec cp -a {} "$D/svx-mumble/" \;
fi
[ -f /etc/systemd/system/svx-mumble.service ] && cp -a /etc/systemd/system/svx-mumble.service "$D/"
echo "Sauvegarde : $D"

# Service
systemctl disable --now svx-mumble 2>/dev/null
rm -f /etc/systemd/system/svx-mumble.service
rm -f /etc/logrotate.d/svxlink-mumble-bridge
systemctl daemon-reload
echo "Note : /var/log/svxlink-mumble-bridge.log est conservé (historique)."

# Sections SvxLink
CFG_DIR=$(grep -E '^[[:space:]]*CFG_DIR=' "$CONF" | head -n1 | cut -d= -f2- | tr -d '"[:space:]')
if [ -n "$CFG_DIR" ]; then
  case "$CFG_DIR" in /*) ;; *) CFG_DIR="/etc/svxlink/$CFG_DIR" ;; esac
  rm -f "$CFG_DIR/mumble.conf"
fi
sed -i '/# >>> svx-mumble >>>/,/# <<< svx-mumble <<</d' "$CONF"

# [GLOBAL]
sed -i -E '/^LOGICS=/ { s/,MumbleLogic\b//; s/=MumbleLogic,/=/; }' "$CONF"
sed -i -E '/^LINKS=/  { s/,MumbleLink\b//;  s/=MumbleLink,/=/;  }' "$CONF"
sed -i -E '/^LOGICS=MumbleLogic[[:space:]]*$/d; /^LINKS=MumbleLink[[:space:]]*$/d' "$CONF"
echo "Note : CARD_CHANNELS=1 est laissé en place (sans effet sans carte son)."

systemctl restart svxlink
sleep 3
systemctl is-active --quiet svxlink && echo "SvxLink redémarré sans la passerelle." \
  || echo "!! SvxLink ne démarre pas : sudo bash restaurer.sh $D"

# Fichiers du bot (déjà sauvegardés, sauf le venv)
rm -rf "$APP"
echo "Passerelle désinstallée. Certificat et config.ini conservés dans $D/svx-mumble/"

#!/bin/bash
# =========================================================================
#  SvxLink <-> Mumble Bridge - restauration d'une sauvegarde
#  Créateur : FRS077 Romuald - Réseau RNFA - (c) 2026-2027 - Licence MIT
#
#  Usage : sudo bash restaurer.sh                 (liste les sauvegardes)
#          sudo bash restaurer.sh <dossier>       (restaure)
# =========================================================================
BK_ROOT=/root/sauvegardes
APP=/opt/svx-mumble

[ "$(id -u)" -eq 0 ] || { echo "Lancer en root : sudo bash $0"; exit 1; }

if [ $# -eq 0 ]; then
  echo "Sauvegardes disponibles :"
  ls -1 "$BK_ROOT" 2>/dev/null | sed 's/^/  /'
  echo
  echo "Usage : sudo bash $0 $BK_ROOT/<nom>"
  exit 0
fi

D="${1%/}"
[ -d "$D/svxlink" ] || { echo "Sauvegarde invalide : $D"; exit 1; }

# Sauvegarde de l'état actuel avant de restaurer
NOW="$BK_ROOT/$(date +%F_%H%M%S)_avant_restauration"
mkdir -p "$NOW"
cp -a /etc/svxlink "$NOW/"
if [ -d "$APP" ]; then
  mkdir -p "$NOW/svx-mumble"
  find "$APP" -mindepth 1 -maxdepth 1 ! -name venv -exec cp -a {} "$NOW/svx-mumble/" \;
fi
[ -f /etc/systemd/system/svx-mumble.service ] && cp -a /etc/systemd/system/svx-mumble.service "$NOW/"
echo "État actuel sauvegardé dans $NOW"

# Bot
systemctl stop svx-mumble 2>/dev/null
if [ -f "$D/svx-mumble.service" ]; then
  cp -a "$D/svx-mumble.service" /etc/systemd/system/svx-mumble.service
  [ -d "$D/svx-mumble" ] && mkdir -p "$APP" && cp -a "$D/svx-mumble/." "$APP/"
  systemctl daemon-reload
  [ -d "$APP/venv" ] && systemctl start svx-mumble
else
  systemctl disable svx-mumble 2>/dev/null
  rm -f /etc/systemd/system/svx-mumble.service
  systemctl daemon-reload
fi

# SvxLink : remplacement complet de /etc/svxlink par la sauvegarde
rm -rf /etc/svxlink
cp -a "$D/svxlink" /etc/svxlink
systemctl restart svxlink
sleep 3
if systemctl is-active --quiet svxlink; then
  echo "SvxLink restauré depuis $D"
else
  echo "!! SvxLink ne démarre pas : journalctl -u svxlink -n 50"
fi

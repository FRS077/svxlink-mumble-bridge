#!/bin/bash
# =========================================================================
#  SvxLink <-> Mumble Bridge - mise à jour depuis GitHub
#  Créateur : FRS077 Romuald - Réseau RNFA
#  Copyright (c) 2026-2027 FRS077 Romuald - Licence MIT (voir LICENSE)
#
#  Met à jour le bot et, s'il est installé, le dashboard web :
#  - récupère la dernière version sur GitHub (git pull, ou archive si pas de git)
#  - sauvegarde AVANT toute modification dans /root/sauvegardes/
#  - NE TOUCHE PAS à svxlink.conf, ni à config.ini (seuls les réglages
#    nouveaux et absents y sont ajoutés avec leur valeur par défaut),
#    ni au certificat, ni aux identifiants du dashboard
#  - redémarre uniquement le bot (pas SvxLink)
#
#  Usage :  sudo bash mettre-a-jour.sh             (mise à jour)
#           sudo bash mettre-a-jour.sh --verifier  (affiche les versions, ne change rien)
#           sudo bash mettre-a-jour.sh --dashboard (lancé par le dashboard : sans
#                                                   question, journal dans ULOG)
# =========================================================================
set -u
# Le script se copie avant de s'exécuter : un « git pull » peut le remplacer en cours de route
if [ -z "${SVXM_REEXEC:-}" ]; then
  T=$(mktemp /tmp/svxm-maj.XXXXXX.sh); cp "$0" "$T"
  SVXM_REEXEC=1 SVXM_HERE="${SVXM_HERE:-$(cd "$(dirname "$0")" && pwd)}" exec bash "$T" "$@"
fi
MODE="${1:-}"
ULOG=/var/log/svxlink-mumble-bridge-update.log
DONE=0
on_exit() {
  if [ "$MODE" = "--dashboard" ] && [ "$DONE" -eq 0 ]; then
    echo "=== FIN ERREUR ==="
  fi
  rm -f "$0"
}
trap on_exit EXIT
if [ "$MODE" = "--dashboard" ]; then
  # Journal lu par la page d'administration du dashboard
  : > "$ULOG"
  WG=$(stat -c %G /etc/svx-mumble-dashboard 2>/dev/null || echo root)
  chgrp "$WG" "$ULOG" 2>/dev/null; chmod 640 "$ULOG"
  exec >>"$ULOG" 2>&1
  echo "Mise à jour lancée depuis le dashboard le $(date '+%F %T')"
fi
# Question oui/non : en mode dashboard, on prend toujours la réponse prudente « non »
ask() {
  local q="$1" def="$2" r
  if [ "$MODE" = "--dashboard" ]; then echo "$q -> non (mode dashboard)"; REPLY_ASK="non"; return; fi
  read -r -p "$q" r; REPLY_ASK=${r:-$def}
}
REPO_URL="https://github.com/FRS077/svxlink-mumble-bridge"
ARCHIVE_URL="$REPO_URL/archive/refs/heads/main.tar.gz"
RAW_VERSION="https://raw.githubusercontent.com/FRS077/svxlink-mumble-bridge/main/VERSION"
HERE="${SVXM_HERE:-$(cd "$(dirname "$0")" && pwd)}"
APP=/opt/svx-mumble
BK_ROOT=/root/sauvegardes
DASH_CFG_DIR=/etc/svx-mumble-dashboard

echo "=================================================================="
echo " SvxLink <-> Mumble Bridge - mise à jour"
echo " Créateur : FRS077 Romuald - Réseau RNFA - (c) 2026-2027"
echo "=================================================================="
[ "$(id -u)" -eq 0 ] || { echo "Lancer en root : sudo bash $0"; exit 1; }
[ -f "$APP/bridge.py" ] || { echo "Passerelle non installée ($APP/bridge.py absent) : lancez d'abord installer.sh"; exit 1; }

installed_version() {
  grep -m1 -oE '__version__ = "[^"]+"' "$APP/bridge.py" 2>/dev/null | cut -d'"' -f2
}
latest_version() {
  curl -fsSL --max-time 10 "$RAW_VERSION" 2>/dev/null | head -n1 | tr -d '[:space:]'
}

CUR=$(installed_version); CUR=${CUR:-?}
NEW=$(latest_version)
echo " Version installée      : $CUR"
echo " Dernière version GitHub : ${NEW:-impossible à joindre}"

if [ "$MODE" = "--verifier" ]; then
  if [ -n "$NEW" ] && [ "$NEW" != "$CUR" ]; then
    echo " -> Mise à jour disponible : sudo bash $0"
  elif [ -n "$NEW" ]; then
    echo " -> Vous êtes à jour."
  fi
  exit 0
fi

if [ -n "$NEW" ] && [ "$NEW" = "$CUR" ]; then
  ask " Déjà à jour. Réinstaller quand même les fichiers ? (oui/non) [non] : " non
  if [ "$REPLY_ASK" != "oui" ]; then
    echo " Rien à faire."
    [ "$MODE" = "--dashboard" ] && { DONE=1; echo "=== FIN DEJA A JOUR ==="; }
    exit 0
  fi
fi

# ------------------------------------------------------------------------
echo
echo "=== Étape 1/5 : récupération de la nouvelle version ==="
SRC=""
if [ -d "$HERE/.git" ] && command -v git >/dev/null; then
  echo "  Dépôt git : $HERE"
  if ! git -C "$HERE" pull --ff-only; then
    echo "  !! git pull impossible (fichiers modifiés localement ?)."
    echo "     Voir : git -C $HERE status"
    exit 1
  fi
  SRC="$HERE"
else
  echo "  Pas de dépôt git : téléchargement de l'archive GitHub"
  TMP=$(mktemp -d)
  if ! curl -fsSL --max-time 60 "$ARCHIVE_URL" -o "$TMP/main.tar.gz"; then
    echo "  !! Téléchargement impossible : $ARCHIVE_URL"; rm -rf "$TMP"; exit 1
  fi
  tar -xzf "$TMP/main.tar.gz" -C "$TMP" || { echo "  !! Archive illisible"; rm -rf "$TMP"; exit 1; }
  SRC=$(find "$TMP" -mindepth 1 -maxdepth 1 -type d | head -n1)
fi
for f in bridge/bridge.py bridge/config.example.ini systemd/svx-mumble.service; do
  [ -f "$SRC/$f" ] || { echo "  !! Fichier manquant dans la nouvelle version : $f"; exit 1; }
done
NEWV=$(cat "$SRC/VERSION" 2>/dev/null | head -n1 | tr -d '[:space:]')
[ -z "$NEWV" ] && NEWV=$(grep -m1 -oE '__version__ = "[^"]+"' "$SRC/bridge/bridge.py" | cut -d'"' -f2)
echo "  Version récupérée : ${NEWV:-?}"
# Protection : ne jamais revenir à une version plus ancienne sans le confirmer
if [ "$CUR" != "?" ] && [ -n "$NEWV" ] && [ "$NEWV" != "$CUR" ] \
   && [ "$(printf '%s\n%s\n' "$CUR" "$NEWV" | sort -V | tail -n1)" = "$CUR" ]; then
  echo "  !! La version récupérée ($NEWV) est PLUS ANCIENNE que la version installée ($CUR)."
  ask "  Revenir quand même à $NEWV ? (oui/non) [non] : " non
  if [ "$REPLY_ASK" != "oui" ]; then
    echo "  Mise à jour annulée, rien n'a été modifié."
    [ -n "${TMP:-}" ] && rm -rf "$TMP"
    [ "$MODE" = "--dashboard" ] && { DONE=1; echo "=== FIN ANNULEE ==="; }
    exit 0
  fi
fi

# ------------------------------------------------------------------------
echo
echo "=== Étape 2/5 : sauvegarde ==="
B="$BK_ROOT/$(date +%F_%H%M%S)_avant_maj_v${NEWV}"
mkdir -p "$B/svx-mumble"
find "$APP" -mindepth 1 -maxdepth 1 ! -name venv -exec cp -a {} "$B/svx-mumble/" \;
cp -a /etc/systemd/system/svx-mumble.service "$B/" 2>/dev/null
cp -a /etc/logrotate.d/svxlink-mumble-bridge "$B/" 2>/dev/null
[ -d "$DASH_CFG_DIR" ] && cp -a "$DASH_CFG_DIR" "$B/"
if [ -f "$DASH_CFG_DIR/install_dir" ]; then
  W=$(cat "$DASH_CFG_DIR/install_dir"); [ -d "$W" ] && cp -a "$W" "$B/dashboard-web"
fi
echo "  Sauvegarde : $B"

# ------------------------------------------------------------------------
echo
echo "=== Étape 3/5 : mise à jour du bot ==="
cp "$SRC/bridge/bridge.py" "$APP/bridge.py"; chmod 755 "$APP/bridge.py"
cp "$SRC/bridge/config.example.ini" "$APP/config.example.ini"
for doc in README.md LICENSE CHANGELOG.md VERSION; do
  [ -f "$SRC/$doc" ] && cp "$SRC/$doc" "$APP/"
done
cp "$SRC/systemd/svx-mumble.service" /etc/systemd/system/svx-mumble.service
if [ -f "$SRC/systemd/svxlink-mumble-bridge.logrotate" ]; then
  # garde le groupe du log (www-data si le dashboard est installé)
  GRP=$(stat -c %G /var/log/svxlink-mumble-bridge.log 2>/dev/null || echo adm)
  sed -E "s/^([[:space:]]*create[[:space:]]+[0-7]+[[:space:]]+root)[[:space:]]+[a-z_-]+/\1 $GRP/" \
    "$SRC/systemd/svxlink-mumble-bridge.logrotate" > /etc/logrotate.d/svxlink-mumble-bridge
  chmod 644 /etc/logrotate.d/svxlink-mumble-bridge
fi
systemctl daemon-reload
# Dépendances Python (mise à jour de pymumble si besoin)
if [ -x "$APP/venv/bin/pip" ]; then
  "$APP/venv/bin/pip" install -q --upgrade pymumble >/dev/null 2>&1
  "$APP/venv/bin/python" -c "import pymumble_py3" 2>/dev/null || "$APP/venv/bin/pip" install -q "protobuf==3.20.3"
fi
echo "  Bot mis à jour"

# Réglages nouveaux : ajoutés à config.ini seulement s'ils sont absents
if [ -f "$APP/config.ini" ] && [ -x "$APP/venv/bin/python" ]; then
  "$APP/venv/bin/python" - "$APP/config.ini" "$SRC/bridge/config.example.ini" <<'PYEOF'
import configparser, sys
cur_path, ex_path = sys.argv[1], sys.argv[2]
cur = configparser.ConfigParser(interpolation=None); cur.read(cur_path, encoding="utf-8")
ex = configparser.ConfigParser(interpolation=None); ex.read(ex_path, encoding="utf-8")
lines = open(cur_path, encoding="utf-8").read().splitlines()
added = []
for sec in ex.sections():
    if sec == "mumble":
        continue                       # identifiants : jamais touchés
    # « mode » doit correspondre à SvxLink : jamais ajouté automatiquement
    missing = [(k, v) for k, v in ex.items(sec)
               if not cur.has_option(sec, k) and not (sec == "squelch" and k == "mode")]
    if not missing:
        continue
    new = [f"{k} = {v}" for k, v in missing]
    if cur.has_section(sec):
        idx = next(i for i, l in enumerate(lines) if l.strip() == f"[{sec}]")
        end = next((j for j in range(idx + 1, len(lines)) if lines[j].strip().startswith("[")), len(lines))
        while end > idx + 1 and not lines[end - 1].strip():
            end -= 1
        lines[end:end] = new
    else:
        lines += ["", f"[{sec}]"] + new
    added += [f"[{sec}] {k} = {v}" for k, v in missing]
open(cur_path, "w", encoding="utf-8").write("\n".join(lines) + "\n")
for a in added:
    print("  Réglage ajouté (valeur par défaut) :", a)
if not added:
    print("  config.ini : rien à ajouter")
PYEOF
  chmod 600 "$APP/config.ini"
fi

# ------------------------------------------------------------------------
echo
echo "=== Étape 4/5 : mise à jour du dashboard web ==="
if [ -f "$DASH_CFG_DIR/install_dir" ] && [ -d "$SRC/dashboard" ]; then
  W=$(cat "$DASH_CFG_DIR/install_dir")
  if [ -d "$W" ]; then
    mkdir -p "$W/assets" "$W/lang"
    for f in index.php admin.php api.php lib.php logout.php; do
      [ -f "$SRC/dashboard/$f" ] && cp "$SRC/dashboard/$f" "$W/$f"
    done
    for f in style.css app.js i18n.js; do
      [ -f "$SRC/dashboard/assets/$f" ] && cp "$SRC/dashboard/assets/$f" "$W/assets/"
    done
    [ -d "$SRC/dashboard/lang" ] && cp "$SRC"/dashboard/lang/*.json "$W/lang/"
    WEB_GROUP=$(stat -c %G "$DASH_CFG_DIR" 2>/dev/null || echo www-data)
    chown -R root:"$WEB_GROUP" "$W"
    find "$W" -type d -exec chmod 755 {} \;
    find "$W" -type f -exec chmod 644 {} \;
    echo "  Dashboard mis à jour dans $W (identifiants conservés)"
  else
    echo "  Dossier du dashboard introuvable ($W) : ignoré"
  fi
else
  echo "  Dashboard non installé : ignoré"
fi

# ------------------------------------------------------------------------
echo
echo "=== Étape 5/5 : redémarrage du bot ==="
systemctl restart svx-mumble
sleep 5
tail -n 8 /var/log/svxlink-mumble-bridge.log 2>/dev/null || journalctl -u svx-mumble -n 8 --no-pager

[ -n "${TMP:-}" ] && rm -rf "$TMP"
echo
echo "=================================================================="
echo " Mise à jour terminée : $CUR -> $(installed_version)"
echo " SvxLink n'a pas été redémarré et svxlink.conf n'a pas été modifié."
echo " Nouveautés : $APP/CHANGELOG.md"
echo " Revenir en arrière :"
echo "   sudo cp -a $B/svx-mumble/. $APP/ && sudo systemctl restart svx-mumble"
echo "=================================================================="
DONE=1
[ "$MODE" = "--dashboard" ] && echo "=== FIN OK ==="

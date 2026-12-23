#!/bin/bash
# =========================================================================
#  SvxLink <-> Mumble Bridge - installation du dashboard web
#  Créateur : FRS077 Romuald - Réseau RNFA
#  Copyright (c) 2026-2027 FRS077 Romuald - Licence MIT (voir LICENSE)
#
#  - copie le dashboard PHP dans le dossier web choisi
#  - crée /etc/svx-mumble-dashboard/config.php (identifiant + mot de passe haché)
#  - page publique en lecture seule (index.php, option) et administration
#    protégée par mot de passe (admin.php)
#  - autorise le serveur web à lancer UNIQUEMENT 4 commandes (sudoers) :
#      systemctl start|stop|restart svx-mumble  et  systemctl restart svxlink
#    + en option (désactivée par défaut) : la mise à jour depuis le dashboard
#  - rend le log de la passerelle lisible par le serveur web
#  - sauvegarde AVANT toute modification dans /root/sauvegardes/
#
#  Usage :  sudo bash dashboard/installer-dashboard.sh
#           sudo bash dashboard/installer-dashboard.sh --supprimer
# =========================================================================
set -u
SRC="$(cd "$(dirname "$0")" && pwd)"
BK_ROOT=/root/sauvegardes
CFG_DIR=/etc/svx-mumble-dashboard
CFG=$CFG_DIR/config.php
SUDOERS=/etc/sudoers.d/svx-mumble-dashboard
LOG=/var/log/svxlink-mumble-bridge.log
LOGROTATE=/etc/logrotate.d/svxlink-mumble-bridge
DEFAULT_DIR=/var/www/html/mumble-bridge
WEB_USER=www-data

echo "=================================================================="
echo " SvxLink <-> Mumble Bridge - Dashboard web"
echo " Créateur : FRS077 Romuald - Réseau RNFA - (c) 2026-2027"
echo "=================================================================="
[ "$(id -u)" -eq 0 ] || { echo "Lancer en root : sudo bash $0"; exit 1; }

sauve() {
  local d="$BK_ROOT/$(date +%F_%H%M%S)_$1"
  mkdir -p "$d"
  [ -d "$CFG_DIR" ] && cp -a "$CFG_DIR" "$d/"
  [ -f "$SUDOERS" ] && cp -a "$SUDOERS" "$d/"
  [ -f "$LOGROTATE" ] && cp -a "$LOGROTATE" "$d/"
  [ -f "$CFG_DIR/install_dir" ] && { local w; w=$(cat "$CFG_DIR/install_dir"); [ -d "$w" ] && cp -a "$w" "$d/web"; }
  echo "$d"
}

# ------------------------------------------------------------------------
if [ "${1:-}" = "--supprimer" ]; then
  read -r -p "Supprimer le dashboard web ? (oui/non) " R
  [ "$R" = "oui" ] || { echo "Annulé."; exit 0; }
  B=$(sauve avant_suppression_dashboard); echo "Sauvegarde : $B"
  [ -f "$CFG_DIR/install_dir" ] && rm -rf "$(cat "$CFG_DIR/install_dir")"
  rm -f "$SUDOERS"
  rm -rf "$CFG_DIR"
  echo "Dashboard supprimé. La passerelle continue de fonctionner."
  exit 0
fi

# ------------------------------------------------------------------------
echo
echo "=== Étape 1/6 : vérifications ==="
command -v php >/dev/null || { echo "  !! PHP introuvable : installez votre serveur web avec PHP d'abord"; exit 1; }
id "$WEB_USER" >/dev/null 2>&1 || { echo "  !! Utilisateur web $WEB_USER introuvable"; exit 1; }
if ! command -v sudo >/dev/null; then
  echo "  Installation de sudo"
  apt-get install -y -qq sudo >/dev/null || { echo "  !! échec installation sudo"; exit 1; }
fi
SYSTEMCTL=$(command -v systemctl)
SUDO=$(command -v sudo)
echo "  PHP $(php -r 'echo PHP_VERSION;') · utilisateur web : $WEB_USER · $SYSTEMCTL"

# ------------------------------------------------------------------------
echo
echo "=== Étape 2/6 : emplacement et identifiants ==="
OLD_DIR=""; [ -f "$CFG_DIR/install_dir" ] && OLD_DIR=$(cat "$CFG_DIR/install_dir")
read -r -p "  Dossier web du dashboard [${OLD_DIR:-$DEFAULT_DIR}] : " WEB_DIR
WEB_DIR=${WEB_DIR:-${OLD_DIR:-$DEFAULT_DIR}}
WEB_DIR=${WEB_DIR%/}

KEEP="non"
if [ -f "$CFG" ]; then
  read -r -p "  Garder l'identifiant et le mot de passe actuels ? (oui/non) [oui] : " KEEP
  KEEP=${KEEP:-oui}
fi
if [ "$KEEP" != "oui" ]; then
  read -r -p "  Identifiant administrateur [admin] : " DUSER; DUSER=${DUSER:-admin}
  while true; do
    read -r -s -p "  Mot de passe (8 caractères minimum, caché) : " P1; echo
    read -r -s -p "  Confirmer le mot de passe : " P2; echo
    [ "$P1" != "$P2" ] && { echo "  Les deux mots de passe sont différents."; continue; }
    [ ${#P1} -lt 8 ] && { echo "  Trop court (8 caractères minimum)."; continue; }
    break
  done
  HASH=$(printf '%s\n' "$P1" | php -r 'echo password_hash(rtrim(fgets(STDIN), "\n"), PASSWORD_DEFAULT);')
  unset P1 P2
  [ -n "$HASH" ] || { echo "  !! échec du hachage du mot de passe"; exit 1; }
fi

# Identifiants actuels conservés : on les relit depuis la config existante
if [ "$KEEP" = "oui" ]; then
  DUSER=$(php -r '$c = require $argv[1]; echo $c["user"] ?? "admin";' "$CFG")
  HASH=$(php -r '$c = require $argv[1]; echo $c["password_hash"] ?? "";' "$CFG")
  [ -n "$HASH" ] || { echo "  !! empreinte du mot de passe introuvable dans $CFG : relancez et choisissez « non »"; exit 1; }
fi

echo
echo "  Page publique (index.php) : état, passages et derniers à parler, sans mot de passe."
echo "  L'administration (admin.php) reste protégée par le mot de passe."
read -r -p "  Activer la page publique ? (oui/non) [oui] : " PUBLIC; PUBLIC=${PUBLIC:-oui}

UPD_SCRIPT="$(cd "$SRC/.." && pwd)/mettre-a-jour.sh"
echo
echo "  Mise à jour depuis le dashboard : un bouton dans admin.php lance $UPD_SCRIPT"
echo "  en root (sauvegarde automatique). Toute personne connectée à admin.php pourra le faire."
read -r -p "  Autoriser la mise à jour depuis le dashboard ? (oui/non) [non] : " ALLOW_UPD; ALLOW_UPD=${ALLOW_UPD:-non}

# Sécurité : le script et TOUS ses dossiers parents doivent appartenir à root
# et n'être modifiables par personne d'autre (sinon le serveur web pourrait
# faire exécuter un autre script en root).
path_safe() {
  local p="$1" st owner mode
  while :; do
    st=$(stat -L -c '%u %a' "$p" 2>/dev/null) || { echo "  !! introuvable : $p"; return 1; }
    owner=${st%% *}; mode=${st##* }
    if [ "$owner" != "0" ]; then echo "  !! $p n'appartient pas à root"; return 1; fi
    if (( 8#$mode & 8#022 )); then echo "  !! $p est modifiable par d'autres utilisateurs (droits $mode)"; return 1; fi
    [ "$p" = "/" ] && return 0
    p=$(dirname "$p")
  done
}
if [ "$ALLOW_UPD" = "oui" ]; then
  if [ ! -f "$UPD_SCRIPT" ]; then
    echo "  !! $UPD_SCRIPT introuvable : option désactivée"; ALLOW_UPD="non"
  elif ! path_safe "$UPD_SCRIPT"; then
    echo "  !! Option désactivée par sécurité. Corrigez les droits ci-dessus (par ex. chmod 755 sur le dossier)"
    echo "     puis relancez cet installateur."
    ALLOW_UPD="non"
  else
    echo "  OK : $UPD_SCRIPT et ses dossiers ne sont modifiables que par root"
  fi
fi

# ------------------------------------------------------------------------
echo
echo "=== Étape 3/6 : sauvegarde + fichiers du dashboard ==="
B1=$(sauve avant_dashboard); echo "  Sauvegarde : $B1"
mkdir -p "$WEB_DIR/assets" "$WEB_DIR/lang"
for f in index.php admin.php api.php lib.php logout.php; do cp "$SRC/$f" "$WEB_DIR/$f"; done
cp "$SRC/assets/style.css" "$SRC/assets/app.js" "$SRC/assets/i18n.js" "$WEB_DIR/assets/"
cp "$SRC"/lang/*.json "$WEB_DIR/lang/"
# Bloque l'accès direct à lib.php (Apache) ; voir la doc pour nginx
cat > "$WEB_DIR/.htaccess" <<'EOF'
<Files "lib.php">
  Require all denied
</Files>
Options -Indexes
EOF
chown -R root:"$WEB_USER" "$WEB_DIR"
find "$WEB_DIR" -type d -exec chmod 755 {} \;
find "$WEB_DIR" -type f -exec chmod 644 {} \;
echo "  Copié dans $WEB_DIR"

# ------------------------------------------------------------------------
echo
echo "=== Étape 4/6 : sauvegarde + configuration ==="
B2=$(sauve avant_config_dashboard); echo "  Sauvegarde : $B2"
mkdir -p "$CFG_DIR"
SYSTEMD_RUN=$(command -v systemd-run || echo /usr/bin/systemd-run)
BASH_BIN=$(command -v bash)
HASH_ESC=$(printf '%s' "$HASH" | sed "s/'/\\\\'/g")
DUSER_ESC=$(printf '%s' "$DUSER" | sed "s/'/\\\\'/g")
[ "$PUBLIC" = "oui" ] && PUB_PHP=true || PUB_PHP=false
if [ "$ALLOW_UPD" = "oui" ]; then
  UPD_PHP=true
  UPD_CMD_PHP="['$SYSTEMD_RUN', '--unit=svx-mumble-update', '--collect', '$BASH_BIN', '$UPD_SCRIPT', '--dashboard']"
else
  UPD_PHP=false
  UPD_CMD_PHP="[]"
fi
cat > "$CFG" <<EOF
<?php
// SvxLink <-> Mumble Bridge - Dashboard - FRS077 Romuald - Réseau RNFA - (c) 2026-2027
// Fichier privé : ne pas publier. Relancer installer-dashboard.sh pour changer les options.
return [
    'user'            => '$DUSER_ESC',
    'password_hash'   => '$HASH_ESC',
    'log_file'        => '$LOG',
    'svxlink_log'     => '/var/log/svxlink',
    'bot_service'     => 'svx-mumble',
    'svxlink_service' => 'svxlink',
    'mumble_service'  => 'mumble-server',
    'systemctl'       => '$SYSTEMCTL',
    'sudo'            => '$SUDO',
    'max_lines'       => 300,
    'refresh_seconds' => 5,
    'public_view'     => $PUB_PHP,
    'allow_update'    => $UPD_PHP,
    'update_command'  => $UPD_CMD_PHP,
];
EOF
echo "  Configuration écrite : $CFG (page publique : $PUBLIC, mise à jour depuis le dashboard : $ALLOW_UPD)"
echo "$WEB_DIR" > "$CFG_DIR/install_dir"
chown -R root:"$WEB_USER" "$CFG_DIR"
chmod 750 "$CFG_DIR"; chmod 640 "$CFG" "$CFG_DIR/install_dir"

# ------------------------------------------------------------------------
echo
echo "=== Étape 5/6 : sauvegarde + droits limités (sudoers) ==="
B3=$(sauve avant_sudoers); echo "  Sauvegarde : $B3"
TMP=$(mktemp)
cat > "$TMP" <<EOF
# SvxLink <-> Mumble Bridge - Dashboard - FRS077 Romuald - Réseau RNFA
# Le serveur web peut lancer UNIQUEMENT ces commandes, rien d'autre.
$WEB_USER ALL=(root) NOPASSWD: $SYSTEMCTL start svx-mumble, $SYSTEMCTL stop svx-mumble, $SYSTEMCTL restart svx-mumble, $SYSTEMCTL restart svxlink
EOF
if [ "$ALLOW_UPD" = "oui" ]; then
  cat >> "$TMP" <<EOF
# Option : mise à jour depuis le dashboard (cette commande exacte, rien d'autre)
$WEB_USER ALL=(root) NOPASSWD: $SYSTEMD_RUN --unit=svx-mumble-update --collect $BASH_BIN $UPD_SCRIPT --dashboard
EOF
fi
if visudo -cf "$TMP" >/dev/null; then
  install -m 440 -o root -g root "$TMP" "$SUDOERS"
  echo "  Droits installés : $SUDOERS"
else
  echo "  !! fichier sudoers invalide, rien n'a été installé"; rm -f "$TMP"; exit 1
fi
rm -f "$TMP"

# ------------------------------------------------------------------------
echo
echo "=== Étape 6/6 : sauvegarde + accès au log ==="
B4=$(sauve avant_log_dashboard); echo "  Sauvegarde : $B4"
touch "$LOG"
chgrp "$WEB_USER" "$LOG" && chmod 640 "$LOG"
touch /var/log/svxlink-mumble-bridge-update.log
chgrp "$WEB_USER" /var/log/svxlink-mumble-bridge-update.log && chmod 640 /var/log/svxlink-mumble-bridge-update.log
if [ -f "$LOGROTATE" ]; then
  sed -i -E "s/^([[:space:]]*create[[:space:]]+[0-7]+[[:space:]]+root)[[:space:]]+[a-z_-]+/\1 $WEB_USER/" "$LOGROTATE"
  grep -E "create" "$LOGROTATE" | sed 's/^/  logrotate :/'
fi

# ------------------------------------------------------------------------
echo
echo "=== Vérification ==="
sudo -u "$WEB_USER" test -r "$LOG"  && echo "  OK  log lisible par $WEB_USER"   || echo "  !!  log NON lisible par $WEB_USER"
sudo -u "$WEB_USER" test -r "$CFG"  && echo "  OK  config lisible par $WEB_USER" || echo "  !!  config NON lisible par $WEB_USER"
sudo -l -U "$WEB_USER" 2>/dev/null | grep -q "restart svx-mumble" && echo "  OK  droits systemctl en place" || echo "  !!  droits systemctl absents"
if [ "$ALLOW_UPD" = "oui" ]; then
  sudo -l -U "$WEB_USER" 2>/dev/null | grep -q -- "--dashboard" && echo "  OK  mise à jour depuis le dashboard autorisée" || echo "  !!  droit de mise à jour absent"
fi

URL_PATH=${WEB_DIR#/var/www/html}
echo
echo "=================================================================="
echo " Dashboard installé dans $WEB_DIR"
if [ "$URL_PATH" != "$WEB_DIR" ]; then
  [ "$PUBLIC" = "oui" ] && echo " Page publique  : https://VOTRE_SITE${URL_PATH}/"
  echo " Administration : https://VOTRE_SITE${URL_PATH}/admin.php"
fi
echo " Sauvegarde d'origine : $B1"
echo " Supprimer : sudo bash $SRC/installer-dashboard.sh --supprimer"
echo " Mise à jour : sudo bash $SRC/../mettre-a-jour.sh (bot + dashboard)"
echo "=================================================================="

#!/usr/bin/env python3
# -*- coding: utf-8 -*-
# =========================================================================
#  SvxLink <-> Mumble Bridge                                    v1.3.0
#  Créateur : FRS077 Romuald - Réseau RNFA
#  Copyright (c) 2026-2027 FRS077 Romuald - Licence MIT (voir LICENSE)
# =========================================================================
"""
Passerelle SvxLink <-> Mumble, sans carte son.

  Mumble  --(bot pymumble)-->  UDP rx_host:rx_port         -->  SvxLink [MumbleRx]
  SvxLink [MumbleTx]  -->  UDP listen_host:listen_port  -->  bot  -->  Mumble

Audio : PCM brut, 16 bits signé little-endian, 48000 Hz, mono
(identique des deux côtés : CARD_SAMPLE_RATE=48000 / CARD_CHANNELS=1)

Squelch de MumbleRx, au choix ([squelch] mode dans config.ini) :
  vox : SvxLink ouvre le squelch sur le niveau audio (SQL_DET=VOX)
  pty : le bot commande le squelch (SQL_DET=PTY) en écrivant
        « O » quand quelqu'un parle dans Mumble et « Z » au silence

Usage : bridge.py [chemin/vers/config.ini]
        (défaut : /opt/svx-mumble/config.ini)
"""

import configparser
import errno
import logging
import logging.handlers
import os
import socket
import ssl
import sys
import threading
import time

__version__ = "1.4.0"
__author__ = "FRS077 Romuald - Réseau RNFA"

DEFAULT_CONFIG = "/opt/svx-mumble/config.ini"


_file_logger = None


def log(msg):
    line = time.strftime("%Y-%m-%d %H:%M:%S") + " " + msg
    print(line, flush=True)                      # journal système (journalctl)
    if _file_logger:
        try:
            _file_logger.info(line)              # fichier svxlink-mumble-bridge.log
        except Exception:
            pass


def open_log_file(path):
    """Fichier log compatible logrotate (réouvert automatiquement après rotation)."""
    global _file_logger
    if not path:
        return
    try:
        os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
        handler = logging.handlers.WatchedFileHandler(path, encoding="utf-8")
        handler.setFormatter(logging.Formatter("%(message)s"))
        lg = logging.getLogger("svxlink-mumble-bridge")
        lg.setLevel(logging.INFO)
        lg.propagate = False
        lg.addHandler(handler)
        _file_logger = lg
    except OSError as e:
        print(f"Impossible d'écrire le log {path} : {e}", flush=True)


# ------------------------------------------------------------------------
# Lecture de la configuration
# ------------------------------------------------------------------------
cfg_path = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_CONFIG
if not os.path.isfile(cfg_path):
    log(f"ERREUR : fichier de configuration introuvable : {cfg_path}")
    log("Copiez config.example.ini en config.ini et complétez-le.")
    sys.exit(1)

cfg = configparser.ConfigParser(interpolation=None)
cfg.read(cfg_path, encoding="utf-8")

MUMBLE_HOST = cfg.get("mumble", "host", fallback="127.0.0.1")
MUMBLE_PORT = cfg.getint("mumble", "port", fallback=64738)
MUMBLE_USER = cfg.get("mumble", "user", fallback="SvxLink-GW")
MUMBLE_PASS = cfg.get("mumble", "password", fallback="")
MUMBLE_CHAN = cfg.get("mumble", "channel", fallback="").strip() or None
CERT_FILE = cfg.get("mumble", "certfile", fallback="/opt/svx-mumble/bot.crt")
KEY_FILE = cfg.get("mumble", "keyfile", fallback="/opt/svx-mumble/bot.key")

SVX_RX = (cfg.get("svxlink", "rx_host", fallback="127.0.0.1"),
          cfg.getint("svxlink", "rx_port", fallback=10000))
BOT_LISTEN = (cfg.get("svxlink", "listen_host", fallback="127.0.0.1"),
              cfg.getint("svxlink", "listen_port", fallback=10001))

LOG_FILE = cfg.get("log", "file", fallback="/var/log/svxlink-mumble-bridge.log").strip()
open_log_file(LOG_FILE)

SQL_MODE = cfg.get("squelch", "mode", fallback="vox").strip().lower()
MIN_TX = cfg.getint("squelch", "min_tx_ms", fallback=2500) / 1000.0
CONTINUOUS = cfg.getboolean("svxlink", "continuous_audio", fallback=True)
PTY_PATH = cfg.get("squelch", "pty_path", fallback="/tmp/svx_mumble_sql")
PTY_HANG = cfg.getint("squelch", "hangtime_ms", fallback=300) / 1000.0
if SQL_MODE not in ("vox", "pty"):
    print(f"ERREUR : [squelch] mode doit être vox ou pty (lu : {SQL_MODE})", flush=True)
    sys.exit(1)

log("=" * 60)
log(f"SvxLink <-> Mumble Bridge v{__version__} - {__author__}")
if LOG_FILE:
    log(f"Fichier log : {LOG_FILE}")
log(f"Squelch : {SQL_MODE.upper()}" + (f" ({PTY_PATH}, relâche {int(PTY_HANG*1000)} ms, "
                                       f"passage mini {int(MIN_TX*1000)} ms)" if SQL_MODE == "pty" else ""))
log("Flux audio vers SvxLink : " + ("continu (silence entre les paroles)" if CONTINUOUS else "uniquement pendant la parole"))

# ------------------------------------------------------------------------
# Compatibilité Python 3.12+ : ssl.wrap_socket a été supprimé,
# mais pymumble l'utilise encore.
# ------------------------------------------------------------------------
if not hasattr(ssl, "wrap_socket"):
    def _wrap_socket(sock, keyfile=None, certfile=None, server_side=False,
                     cert_reqs=ssl.CERT_NONE, ssl_version=None, ca_certs=None,
                     do_handshake_on_connect=True, suppress_ragged_eofs=True,
                     ciphers=None, **kwargs):
        ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_CLIENT)
        ctx.check_hostname = False
        ctx.verify_mode = ssl.CERT_NONE
        if certfile:
            ctx.load_cert_chain(certfile, keyfile)
        return ctx.wrap_socket(sock, server_side=server_side,
                               do_handshake_on_connect=do_handshake_on_connect,
                               suppress_ragged_eofs=suppress_ragged_eofs)
    ssl.wrap_socket = _wrap_socket

import pymumble_py3 as pymumble
from pymumble_py3.callbacks import PYMUMBLE_CLBK_SOUNDRECEIVED

# ------------------------------------------------------------------------
# Squelch commandé (PTY) : « O » = ouvert, « Z » = fermé
# ------------------------------------------------------------------------
class PtySquelch:
    def __init__(self, path, hang, min_tx):
        self.path, self.hang, self.min_tx = path, hang, min_tx
        self.fd = None
        self.is_open = False
        self.opened_at = 0.0
        self.last_audio = 0.0
        self.lock = threading.Lock()
        self._warned = False
        threading.Thread(target=self._watchdog, daemon=True).start()

    def _write(self, cmd):
        for _ in range(2):                     # 2 essais : réouverture si SvxLink a redémarré
            if self.fd is None:
                try:
                    self.fd = os.open(os.path.realpath(self.path), os.O_WRONLY | os.O_NOCTTY | os.O_NONBLOCK)
                    log(f"PTY squelch connecté : {self.path}")
                    self._warned = False
                except OSError as e:
                    if not self._warned:
                        log(f"PTY {self.path} indisponible ({e.strerror}) : SvxLink tourne-t-il avec SQL_DET=PTY ?")
                        self._warned = True
                    return False
            try:
                os.write(self.fd, cmd)
                return True
            except OSError as e:
                if e.errno == errno.EAGAIN:
                    return False
                try:
                    os.close(self.fd)
                except OSError:
                    pass
                self.fd = None
        return False

    def audio(self):
        with self.lock:
            now = time.time()
            self.last_audio = now
            if not self.is_open and self._write(b"O"):
                self.is_open = True
                self.opened_at = now

    def _watchdog(self):
        while True:
            time.sleep(0.05)
            with self.lock:
                now = time.time()
                # Fermeture : silence depuis « hang » ET durée minimale atteinte
                # (évite les PTT courts, vus comme intempestifs par un réflecteur)
                if (self.is_open and now - self.last_audio > self.hang
                        and now - self.opened_at >= self.min_tx):
                    self._write(b"Z")
                    self.is_open = False


squelch = PtySquelch(PTY_PATH, PTY_HANG, MIN_TX) if SQL_MODE == "pty" else None
if squelch:
    squelch._write(b"Z")                       # état initial : fermé

# ------------------------------------------------------------------------
# Socket UDP
# ------------------------------------------------------------------------
sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
try:
    sock.bind(BOT_LISTEN)
except OSError as e:
    log(f"ERREUR : impossible d'écouter sur {BOT_LISTEN[0]}:{BOT_LISTEN[1]} : {e}")
    sys.exit(1)
log(f"Écoute SvxLink sur {BOT_LISTEN[0]}:{BOT_LISTEN[1]}, envoi vers {SVX_RX[0]}:{SVX_RX[1]}")

# ------------------------------------------------------------------------
# Connexion Mumble
# ------------------------------------------------------------------------
cert_args = {}
if os.path.isfile(CERT_FILE) and os.path.isfile(KEY_FILE):
    cert_args = {"certfile": CERT_FILE, "keyfile": KEY_FILE}
    log(f"Certificat client : {CERT_FILE}")
else:
    log("Pas de certificat client : connexion en invité")

mumble = pymumble.Mumble(MUMBLE_HOST, MUMBLE_USER, port=MUMBLE_PORT,
                         password=MUMBLE_PASS, reconnect=True, **cert_args)
mumble.set_application_string(f"SvxLink-Mumble-Bridge {__version__} (RNFA)")
mumble.set_receive_sound(True)
# Refus du serveur Mumble : message clair, puis arrêt (systemd relance après 30 s)
REJECT_HINTS = {
    "invalid server password": "mot de passe du serveur incorrect : vérifiez [mumble] password dans config.ini",
    "wrong certificate or password for existing user": f"le nom « {MUMBLE_USER} » est déjà enregistré avec un autre certificat : "
                                                       "supprimez l'ancien enregistrement dans Mumble ou changez [mumble] user",
    "a certificate is required": "le serveur exige un certificat client : vérifiez certfile / keyfile dans config.ini",
    "banned": "adresse bannie temporairement après trop d'échecs : attendez quelques minutes",
    "username already in use": f"le nom « {MUMBLE_USER} » est déjà utilisé par un autre client connecté",
    "server is full": "le serveur Mumble est plein",
}
_fatal = {"msg": None}


def _thread_hook(args):
    reason = str(args.exc_value)
    hint = next((h for k, h in REJECT_HINTS.items() if k in reason.lower()), None)
    _fatal["msg"] = f"Mumble a refusé la connexion : {reason}" + (f" -> {hint}" if hint else "")
    log(f"ERREUR : {_fatal['msg']}")


threading.excepthook = _thread_hook

mumble.start()
_ready = threading.Event()
threading.Thread(target=lambda: (mumble.is_ready(), _ready.set()), daemon=True).start()
_t0 = time.time()
while not _ready.is_set():
    if not mumble.is_alive() or _fatal["msg"]:
        log("Arrêt du bot (nouvel essai automatique dans 30 s)")
        sys.exit(1)
    if time.time() - _t0 > 30:
        log(f"ERREUR : pas de réponse du serveur Mumble {MUMBLE_HOST}:{MUMBLE_PORT} après 30 s")
        sys.exit(1)
    time.sleep(0.2)
log(f"Connecté à Mumble {MUMBLE_HOST}:{MUMBLE_PORT} en tant que {MUMBLE_USER}")

if MUMBLE_CHAN:
    try:
        mumble.channels.find_by_name(MUMBLE_CHAN).move_in()
        log(f"Entré dans le salon « {MUMBLE_CHAN} »")
    except Exception as e:
        log(f"Salon « {MUMBLE_CHAN} » introuvable ({e}), reste à la racine")

# ------------------------------------------------------------------------
# Mumble -> SvxLink : flux régulier de trames de 20 ms
# ------------------------------------------------------------------------
FRAME = 960 * 2              # 20 ms à 48 kHz, 16 bits mono
PREBUFFER = 3 * FRAME        # 60 ms d'avance au début d'une parole (absorbe la gigue)
MAX_BUFFER = 50 * FRAME      # 1 s maximum (au-delà, on jette le plus ancien)
SILENCE = bytes(FRAME)


class AudioPump:
    """Envoie à SvxLink une trame toutes les 20 ms : la voix si elle est là,
    sinon du silence. SvxLink voit ainsi un vrai silence entre les paroles :
    le VOX se referme correctement et ne reste jamais bloqué ouvert."""

    def __init__(self, continuous):
        self.continuous = continuous
        self.buf = bytearray()
        self.lock = threading.Lock()
        self.playing = False
        threading.Thread(target=self._run, daemon=True).start()

    def push(self, pcm):
        with self.lock:
            self.buf += pcm
            if len(self.buf) > MAX_BUFFER:
                del self.buf[:len(self.buf) - MAX_BUFFER]

    def _next_frame(self):
        with self.lock:
            if not self.playing and len(self.buf) >= PREBUFFER:
                self.playing = True
            if self.playing and self.buf:
                frame = bytes(self.buf[:FRAME])
                del self.buf[:FRAME]
                if len(frame) < FRAME:
                    frame += bytes(FRAME - len(frame))
                if not self.buf:
                    self.playing = False
                return frame
        return SILENCE if self.continuous else None

    def _run(self):
        nxt = time.monotonic()
        while True:
            frame = self._next_frame()
            if frame is not None:
                try:
                    sock.sendto(frame, SVX_RX)
                except OSError as e:
                    log(f"Erreur envoi vers SvxLink : {e}")
                    time.sleep(1)
            nxt += 0.02
            delay = nxt - time.monotonic()
            if delay > 0:
                time.sleep(delay)
            else:
                nxt = time.monotonic()          # retard : on se recale


pump = AudioPump(CONTINUOUS)
_last_speaker = {"name": None, "t": 0.0}


def on_sound(user, chunk):
    if squelch:
        squelch.audio()
    pump.push(chunk.pcm)
    name = user.get("name", "?")
    now = time.time()
    if name != _last_speaker["name"] or now - _last_speaker["t"] > 2:
        log(f"Mumble -> SvxLink : {name} parle")
    _last_speaker["name"], _last_speaker["t"] = name, now


mumble.callbacks.set_callback(PYMUMBLE_CLBK_SOUNDRECEIVED, on_sound)

# ------------------------------------------------------------------------
# SvxLink -> Mumble
# ------------------------------------------------------------------------
def svx_to_mumble():
    last = 0.0
    while True:
        try:
            data, _ = sock.recvfrom(16384)
        except OSError as e:
            log(f"Erreur réception SvxLink : {e}")
            time.sleep(1)
            continue
        if len(data) % 2:          # sécurité : échantillons 16 bits entiers
            data = data[:-1]
        if data:
            mumble.sound_output.add_sound(data)
            now = time.time()
            if now - last > 2:
                log("SvxLink -> Mumble : réception réflecteur")
            last = now


threading.Thread(target=svx_to_mumble, daemon=True).start()

# ------------------------------------------------------------------------
# Boucle principale
# ------------------------------------------------------------------------
try:
    while True:
        time.sleep(1)
        if not mumble.is_alive() or _fatal["msg"]:
            log("Connexion Mumble perdue : arrêt du bot (nouvel essai automatique dans 30 s)")
            sys.exit(1)
except KeyboardInterrupt:
    log("Arrêt demandé")
    mumble.stop()

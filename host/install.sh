#!/usr/bin/env bash
# Lightpath host installer. Run as your normal user from a GNOME desktop session; it asks for
# sudo where needed. Safe to run again (to update or to change settings).
#
#   host/install.sh             full setup: root setup, build patched Sunshine, config, agent
#   host/install.sh --no-build  skip building Sunshine (use the installed sunshine-lightpath)
#
# Settings (environment variables, all optional):
#   LIGHTPATH_NAME       name Moonlight shows for this PC (default: kept, else the hostname)
#   LIGHTPATH_BASE_PORT  Sunshine's base port (default: kept, else 47989, Sunshine's default)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
log() { printf '\033[1;36m[lightpath]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[lightpath]\033[0m %s\n' "$*" >&2; exit 1; }

BUILD=1
case "${1:-}" in
  "") ;;
  --no-build) BUILD=0 ;;
  -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) die "unknown option: $1" ;;
esac

# --------------------------------------------------------------------------- checks
[[ $EUID -ne 0 ]] || die "Run as your normal user, not root."
command -v pacman >/dev/null || die "Lightpath's host scripts need an Arch-based distribution (pacman)."
command -v nvidia-smi >/dev/null || die "No NVIDIA driver found (nvidia-smi). Install the NVIDIA driver first."
command -v gnome-shell >/dev/null || die "GNOME Shell not found. Lightpath needs GNOME on Wayland."
GNOME_MAJOR="$(gnome-shell --version | grep -o '[0-9]\+' | head -1)"
[[ "${GNOME_MAJOR:-0}" -ge 48 ]] || die "GNOME 48 or newer is needed (found $(gnome-shell --version))."
[[ "${XDG_SESSION_TYPE:-}" == wayland ]] \
  || log "Warning: this is not a Wayland session (XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-unset}). Streaming needs GNOME on Wayland."

# --------------------------------------------------------------------------- settings
CONF="$HOME/.config/sunshine"
LP_CONF="$HOME/.config/lightpath"
LOCAL_CONF="$LP_CONF/sunshine.local.conf"
conf_value() { # key: value from the current sunshine.conf, if any (Sunshine uses the first one)
  [[ -f "$CONF/sunshine.conf" ]] || return 0
  sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$CONF/sunshine.conf" | head -1
}
NAME="${LIGHTPATH_NAME:-$(conf_value sunshine_name)}"
NAME="${NAME:-$(uname -n)}"
PORT="${LIGHTPATH_BASE_PORT:-$(conf_value port)}"
PORT="${PORT:-47989}"
if ! [[ "$PORT" =~ ^[0-9]+$ ]] || ((PORT <= 1024 || PORT >= 65000)); then die "Bad port: $PORT"; fi
log "PC name: $NAME, Sunshine base port: $PORT"

log "Root setup (packages, firewall, Tailscale, uinput, sysctl, login-screen streaming)"
sudo LIGHTPATH_NAME="$NAME" LIGHTPATH_BASE_PORT="$PORT" bash "$ROOT/host/setup-root.sh" "$USER"

if ((BUILD)); then
  "$ROOT/host/build-sunshine.sh" --no-restart
fi
command -v sunshine >/dev/null || die "Sunshine is not installed. Run without --no-build."

log "Sunshine configuration"
mkdir -p "$CONF" "$LP_CONF"
chmod 700 "$LP_CONF"
# Keep the app list if it exists: it may have your own apps and the generated Steam games.
[[ -f "$CONF/apps.json" ]] || cp "$ROOT/host/config/apps.json" "$CONF/apps.json"
if [[ -f "$CONF/sunshine.conf" ]]; then
  cp "$CONF/sunshine.conf" "$CONF/sunshine.conf.bak-$(date +%Y%m%d%H%M%S)"
fi
[[ -f "$LOCAL_CONF" ]] || printf '%s\n' \
  "# Your own Sunshine settings (key = value). They win over Lightpath's defaults." \
  "# Run host/install.sh --no-build after a change. Set the name and port with" \
  "# LIGHTPATH_NAME and LIGHTPATH_BASE_PORT instead (see host/install.sh)." > "$LOCAL_CONF"
# Sunshine uses the first value of a key, so your own settings go first.
{
  echo "# Written by Lightpath's host/install.sh. Put changes in $LOCAL_CONF."
  echo "sunshine_name = $NAME"
  echo "port = $PORT"
  echo "file_apps = $CONF/apps.json"
  echo
  echo "# --- $LOCAL_CONF"
  grep -vE '^[[:space:]]*(sunshine_name|port|file_apps)[[:space:]]*=' "$LOCAL_CONF" || true
  echo
  cat "$ROOT/host/config/sunshine.conf"
} > "$CONF/sunshine.conf"

CRED="$LP_CONF/sunshine-web.cred"
if [[ ! -f "$CRED" ]]; then
  PW="$(head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 20)"
  printf 'username=lightpath\npassword=%s\n' "$PW" > "$CRED"
  chmod 600 "$CRED"
  sunshine --creds lightpath "$PW" >/dev/null
fi

log "Agent"
mkdir -p "$HOME/.local/share/lightpath" "$HOME/.config/systemd/user"
install -m 755 "$ROOT/host/agent/lightpath-agent.py" "$HOME/.local/share/lightpath/"
install -m 755 "$ROOT/host/tools/steam-apps.py" "$HOME/.local/share/lightpath/"
install -m 644 "$ROOT"/host/systemd/lightpath-*.service "$ROOT"/host/systemd/lightpath-*.path "$HOME/.config/systemd/user/"
mkdir -p "$HOME/.config/systemd/user/app-dev.lizardbyte.app.Sunshine.service.d"
install -m 644 "$ROOT"/host/systemd/sunshine.d/lightpath.conf "$HOME/.config/systemd/user/app-dev.lizardbyte.app.Sunshine.service.d/"

log "GNOME helper (focused window, for Mac shortcuts in terminals)"
EXT=lightpath@lightpath.local
mkdir -p "$HOME/.local/share/gnome-shell/extensions/$EXT"
install -m 644 "$ROOT/host/gnome-extension/$EXT"/{metadata.json,extension.js} "$HOME/.local/share/gnome-shell/extensions/$EXT/"
# GNOME loads a new extension at the next login; enabling it now makes that automatic.
gnome-extensions enable "$EXT" 2>/dev/null \
  || gsettings set org.gnome.shell enabled-extensions "$(python3 -c 'import ast,sys; l=ast.literal_eval(sys.argv[1] or "[]"); print(l if sys.argv[2] in l else l+[sys.argv[2]])' "$(gsettings get org.gnome.shell enabled-extensions | sed 's/^@as //')" "$EXT")"

systemctl --user daemon-reload
systemctl --user enable --now app-dev.lizardbyte.app.Sunshine.service lightpath-agent.service \
  lightpath-steam-apps.service lightpath-steam-apps.path
systemctl --user restart app-dev.lizardbyte.app.Sunshine.service lightpath-agent.service
log "Done. Sunshine web UI: https://localhost:$((PORT + 1)) (login in $CRED)"
log "Log out and back in once so GNOME loads the Lightpath helper extension."

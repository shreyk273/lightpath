#!/usr/bin/env bash
# Build Lightpath's patched Sunshine as the Arch package "sunshine-lightpath" and install it.
#
#   host/build-sunshine.sh               fetch upstream, apply patches, build, install, restart Sunshine
#   host/build-sunshine.sh --no-restart  same, but leave the running Sunshine alone
#   host/build-sunshine.sh --no-install  build only (package in build/)
#
# Upstream commit: patches/sunshine/UPSTREAM_COMMIT. Patches: patches/sunshine/*.patch.
# CUDA code is built for the GPU in this PC. Set LIGHTPATH_CUDA_ARCH (e.g. 89) to override.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/vendor/sunshine"
OUT="$ROOT/build"
COMMIT="$(cat "$ROOT/patches/sunshine/UPSTREAM_COMMIT")"
INSTALL=1
RESTART=1
for arg in "$@"; do
  case "$arg" in
    --no-install) INSTALL=0; RESTART=0 ;;
    --no-restart) RESTART=0 ;;
    *) echo "unknown option: $arg" >&2; exit 1 ;;
  esac
done

log() { printf '\033[1;36m[lightpath]\033[0m %s\n' "$*"; }

if ((INSTALL)); then
  for other in sunshine sunshine-bin sunshine-git; do
    if pacman -Q "$other" >/dev/null 2>&1; then
      echo "The package '$other' is installed and conflicts with sunshine-lightpath." >&2
      echo "Remove it first: sudo pacman -R $other" >&2
      exit 1
    fi
  done
fi

if [[ ! -d "$SRC/.git" ]]; then
  log "Fetching Sunshine $COMMIT"
  mkdir -p "$(dirname "$SRC")"
  git init -q "$SRC"
  git -C "$SRC" remote add origin https://github.com/LizardByte/Sunshine.git
fi
if ! git -C "$SRC" cat-file -e "$COMMIT^{commit}" 2>/dev/null; then
  git -C "$SRC" fetch -q --depth 1 origin "$COMMIT"
fi

log "Applying patches"
git -C "$SRC" checkout -q --force --detach "$COMMIT"
git -C "$SRC" clean -qfdx -e third-party
for p in "$ROOT"/patches/sunshine/*.patch; do
  git -C "$SRC" -c user.name=lightpath -c user.email=lightpath@localhost am -q --keep-cr "$p"
done
git -C "$SRC" submodule update -q --init --recursive --depth 1 --jobs 8

log "Building (this takes a while)"
mkdir -p "$OUT"
cd "$ROOT/host/pkg"
# --syncdeps installs missing build and runtime dependencies with pacman (asks for sudo).
LIGHTPATH_SUNSHINE_SRC="$SRC" PKGDEST="$OUT" BUILDDIR="$OUT/makepkg" \
  makepkg -f --noconfirm --syncdeps --needed --cleanbuild
PKG="$(ls -t "$OUT"/sunshine-lightpath-*.pkg.tar.zst | head -1)"
log "Built $PKG"

if ((INSTALL)); then
  sudo pacman -U --noconfirm "$PKG"
  log "Installed $(basename "$PKG")"
fi
if ((RESTART)); then
  systemctl --user daemon-reload
  systemctl --user restart app-dev.lizardbyte.app.Sunshine.service || true
  log "Restarted Sunshine"
fi

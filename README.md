# Lightpath

Stream a Linux gaming PC to a MacBook with the lowest latency and the sharpest picture the hardware
allows: at home on the same Wi-Fi, or from anywhere else.

Built on open source ([Sunshine](https://github.com/LizardByte/Sunshine) on the PC,
[Moonlight](https://github.com/moonlight-stream/moonlight-qt) on the Mac,
[Tailscale](https://github.com/tailscale/tailscale) between them), with Lightpath's own changes to
all three layers.

## Use it

**Set up the Mac (once).** Open Terminal and paste:

```sh
curl -fsSL https://raw.githubusercontent.com/shreyk273/lightpath/main/mac/install.sh | bash
```

It asks for your Mac password once, installs everything, and pairs with the PC by itself.

**Stream.** Open **Lightpath** (Spotlight or Applications). It wakes the PC if it's asleep,
picks the fastest route, and opens the PC's desktop full screen at your Mac's exact resolution
and 120 Hz. **Lightpath Steam** goes straight to Steam Big Picture.
Press **Ctrl+Option+Shift+Q** to stop. **Ctrl+Option+Shift+S** shows live performance stats.

**It behaves like a Mac.** Your usual shortcuts work on the PC (Cmd+C / Cmd+V, Cmd+Z, Cmd+Tab,
tap Cmd alone for the Activities overview, Control+Cmd+any key for the PC's own Super shortcuts
(Control+Cmd+T is Super+T), Cmd+Shift+3 / 4 for the PC's screenshots, Cmd+C / Cmd+V copy and
paste in terminals too, Cmd+Space to search, Cmd+Left/Right, Option+arrows to jump words, Cmd+Q to quit an app), copy
and paste works between the Mac and the PC in both directions (text and pictures), and the
trackpad scrolls, pinches to zoom and swipes back/forward the way it does on the Mac. Swipe
between spaces (or Cmd+Tab out of full screen with Ctrl+Option+Shift+Z first) to get back to the Mac.

**Logged out?** Connect anyway: you see the PC's login screen, type your password (unless the PC
logs back in by itself), and the stream follows you to the desktop by itself.

In Terminal, `lightpath status` shows how the PC is reachable and how fast the link is;
`lightpath wake` just wakes it.

## What makes it fast

### On the PC (patched Sunshine, `patches/sunshine/`)

| Change | Why it matters |
|---|---|
| **Virtual display matched to the client** (`capture = mutter`) | For every stream GNOME creates a monitor with exactly the Mac's resolution and refresh rate (3024x1890 @ 120 Hz on a 14" MacBook Pro), makes it the only display, captures it zero-copy (DMA-BUF into NVENC) and removes it afterwards, restoring the projector/monitor. No scaling anywhere, frames come from a 120 Hz compositor clock and are encoded the instant they're rendered. |
| **NVENC split-frame encoding on Linux** | Upstream only offers it on Windows. On GPUs with two NVENC engines (RTX 4090) each frame is encoded as two halves in parallel: **3.6 → 2.2 ms per frame**. |
| **Mac shortcuts on the PC** (`src/mac_keymap.h`) | For Mac clients only, Cmd+key becomes Ctrl+key, Cmd+click Ctrl+click, Cmd+Tab/Cmd+\` the window switcher, Cmd tapped alone Super (Activities), Control+Cmd+key Super+key (the PC's own Super shortcuts), Cmd+Shift+3/4/5 the PC's screenshot shortcuts (read from GNOME's settings), in terminals Cmd+letter Ctrl+Shift+letter (copy/paste/tabs) and Cmd/Option+Backspace kill line/word (the focused window comes from a small GNOME Shell helper), Cmd+Space search, Cmd+arrows line/document edges, Cmd+Backspace delete-to-line-start, Cmd+[ / ] back/forward, Cmd+H/M hide, Option+arrows/Backspace/Delete whole words. Host modifiers are always pressed before stale ones are released, so no app ever sees a stray Alt tap; a randomized stress test proves no key is ever left stuck. |
| **Login-screen streaming** (`host/greeter/`) | After a logout or a desktop crash the desktop Sunshine is gone with the session. A watcher runs a second Sunshine (root, KMS capture straight from the GPU, same identity and paired devices) only while the GDM login screen shows, wakes the login screen if it blanked, and hands the ports back the moment a desktop logs in; the Mac follows to the desktop automatically. The desktop Sunshine is tied to the desktop session, so it always starts fresh with the new login. |
| **Sound back on your speakers** (agent) | While streaming, Sunshine sends the PC's sound to the Mac through its own virtual output. The agent remembers the output you last picked and puts sound back on it whenever no stream is running, even if Sunshine's own switch-back fails or the projector's HDMI output vanished during the stream. |
| **Shared clipboard** (`/lightpath/clipboard`) | Copy on the Mac, paste on the PC and the other way round: text and PNG images up to 16 MB, through GNOME's own remote-desktop clipboard API, over the paired client-certificate HTTPS channel. Syncs the moment you switch between the stream and a Mac app; nothing polls. |
| **Trackpad-quality scrolling** | Mac trackpad deltas are injected as real touchpad scrolling in logical pixels (GNOME remote-desktop API), so content follows the fingers 1:1 with the Mac's own inertia, instead of being turned into mouse-wheel notches. |
| **Bitrate-aware encoder preset** | `nvenc_preset_low_bitrate`: streams at or below 60 Mbps (away from home) use the slower P4 preset for a better picture per bit (+1.2 ms, irrelevant next to Internet latency); home streams keep P1. |
| **Advertise the LAN address over VPNs** | A client that pairs over Tailscale used to learn only the Tailscale address, so at home it kept streaming through the tunnel. The PC now reports its LAN address (and Wi-Fi MAC for Wake-on-LAN) to such clients, so they switch to the direct path whenever they're home. |
| **Route-MTU packet sizing** | Video packets are capped to what fits the route to the client (1280-byte MTU over Tailscale), so they are never IP-fragmented. |
| **PipeWire fixes** | Uninitialized stream state could crash Sunshine on teardown; a format renegotiation right after start was treated as a dead stream (1 s freeze + full re-init). |

### On the Mac (patched Moonlight, `patches/moonlight-qt/`, `patches/moonlight-common-c/`)

| Change | Why it matters |
|---|---|
| **awdl-guard** (`mac/awdl-guard/`) | macOS's AirDrop radio (AWDL) makes Wi-Fi hop channels several times a second, causing periodic lag spikes. A tiny root daemon turns it off only while a stream is running and restores it afterwards. |
| **VPN-aware packet size** | Over Tailscale, packets fill exactly one 1280-byte tunnel MTU (1216-byte payloads) instead of 1024 bytes, in both Moonlight's own VPN detection and the generic path. |
| **Prefer the home network** | Moonlight no longer sticks to the Tailscale route when you're back home. |
| **Latency-critical activity** | macOS never applies App Nap or timer coalescing to Moonlight while streaming. |
| **Mac-native input** (`0004`) | Cmd keys always reach the PC (and Cmd+Q, Cmd+H, Cmd+W no longer quit or hide Moonlight in full screen); precise trackpad and Magic Mouse scrolling with momentum, unclamped; pinch to zoom; two-finger double tap resets zoom; three-finger page swipes go back/forward. The desktop uses the Mac's own pointer acceleration (absolute mouse), games get relative mouse for mouse-look. |
| **Clipboard sync** (`0004`) | Pushes the Mac clipboard when the stream gets focus, fetches the PC's when it loses focus or ends; one ordered worker thread, echo suppression, never blocks rendering. |
| **Native size below the notch** | The stream is sized to the Mac's screen area below the notch, so every pixel maps 1:1. |

### Between them

- **Same Wi-Fi:** direct LAN, HEVC at 150 Mbps.
- **Elsewhere:** Tailscale (WireGuard, peer-to-peer where possible). `lightpath` measures the
  bandwidth from the PC first and sets the bitrate to 65% of it, using AV1 (better quality per bit,
  hardware-decoded on M3 and newer).
- **Pairing without PINs:** the PC's agent approves Moonlight's pairing request only for devices
  signed in to the same Tailscale account.
- **Wake from the Mac, anywhere:** at home, Wake-on-Wi-Fi magic packets straight from the Mac.
  Away, an always-on device at home relays the wake: the Mac posts `wake` to a private
  [ntfy](https://ntfy.sh) topic and an always-on device at home (here a small device running
  a small home hub) sends the magic packets on the LAN. The relay URL lives in `~/.config/lightpath/wake-relay` on the PC
  and reaches the Mac only through the Tailscale-authenticated agent. The PC's global IPv6
  addresses and public IPv4 are tried too.

## Measured

PC streaming to itself (Moonlight on the same machine), 3024x1890 @ 120 fps, 150 Mbps, RTX 4090:

| Encoder setting | Host processing per frame (avg / max) |
|---|---|
| HEVC, preset P1, split-frame **(default)** | **2.2 / 4.0 ms** |
| HEVC, preset P1, single engine (upstream Linux behaviour) | 3.6 / 6.3 ms |
| AV1, preset P1, split-frame (used away from home) | 2.4 / 4.9 ms |
| HEVC, preset P4, split-frame | 4.3 / 9.0 ms |
| AV1, preset P4, split-frame | 3.6 / 6.6 ms |

120 fps sustained, 0 % frames lost to the network, stream start ~0.3 s.
Reproduce with `host/tools/loopback-bench.sh`.

## Tested

- `tests/unit/test_mac_keymap.cpp` (in the Sunshine patch): 30 tests of the shortcut translator,
  23 on the translator itself (including 2,000 random key storms that must never leave a key
  stuck or release one twice) and 7 through Sunshine's real keyboard path.
- `host/tests/clipboard/run.sh`: 17 live checks of clipboard sharing and touchpad scrolling
  against the running GNOME session, under AddressSanitizer/UBSan (UTF-8 text, 300 KB PNG and
  8 MB payloads both ways, parallel requests, echo suppression, size and type limits).
- `tests/lightpath/` (in the Moonlight patch): trackpad unit conversion, pinch thresholds,
  swipe mapping and clipboard ordering/echo rules.

## Layout

```
host/                   Linux host (CachyOS/Arch, GNOME, NVIDIA)
  install.sh            everything below, in order
  setup-root.sh         packages, firewall (ufw/nftables), Tailscale, uinput, sysctl
  build-sunshine.sh     fetch upstream Sunshine, apply patches, build + install as a package
  config/               tuned sunshine.conf and apps.json
  agent/                lightpath-agent: pairing approval, wake intent, host facts, speed test
  pkg/                  PKGBUILD for sunshine-lightpath
  tools/                loopback benchmark
  tests/clipboard/      live clipboard + scrolling self-test
mac/
  install.sh            one-line Mac installer
  lightpath             the Mac command (connect / steam / wake / status / pair / set)
  awdl-guard/           AWDL suppression daemon (C)
  wake/                 magic packet sender (C)
patches/                Lightpath's changes on top of the pinned upstream commits
.github/workflows/      builds the Mac app + helpers and publishes the "mac-latest" release
```

## Ports

Sunshine's ports are shifted by +1000 (47998/udp is taken by another service on the host):
48984/tcp, 48989/tcp, 48990/tcp (web UI), 49010/tcp, 48998-49010/udp. The agent listens on
48900/tcp, reachable only through Tailscale.

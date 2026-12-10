# Lightpath

Lightpath streams the desktop and games of a Linux PC to a Mac.

It is a set of patches and scripts around three existing projects:

- [Sunshine](https://github.com/LizardByte/Sunshine) runs on the PC and sends the picture.
- [Moonlight](https://github.com/moonlight-stream/moonlight-qt) runs on the Mac and shows it.
- [Tailscale](https://tailscale.com) connects the two when the Mac is not on the home network.

What the patches add:

- For each stream, GNOME on the PC creates a virtual monitor at the Mac's exact resolution and
  refresh rate. It becomes the only display while you stream. Your normal monitors come back when
  the stream ends.
- Mac keyboard shortcuts work on the PC. Cmd+C becomes Ctrl+C, Cmd+Tab switches windows, and so
  on. In terminals Cmd+C and Cmd+V copy and paste.
- Copy and paste works between the Mac and the PC, for text and images.
- Trackpad scrolling on the Mac scrolls smoothly on the PC, with pinch to zoom and swipe back.
- You can stream the GDM login screen when nobody is logged in, and type your password from the Mac.
- On the Mac, the `lightpath` command wakes the PC, picks the home network or Tailscale, sets the
  bitrate and codec for that route, and starts Moonlight.
- Pairing needs no PIN. The PC approves pairing requests from devices on your own Tailscale account.

## Requirements

The PC:

- An Arch-based Linux distribution. The scripts use pacman and makepkg. Tested on CachyOS.
- An NVIDIA GPU with NVENC and the NVIDIA driver installed. Encoding is NVENC only.
- GNOME 48 or newer on Wayland. Tested on GNOME 51.
- GDM, if you want to stream the login screen. Everything else works without it.
- A Tailscale account.
- Time and disk space to build Sunshine from source (CUDA, Node.js and the usual build tools
  are installed for you).

The Mac:

- macOS on Apple silicon or Intel. Tested on an Apple silicon MacBook Pro.
- The same Tailscale account as the PC.
- An administrator password, the first time.

## Install on the PC

Log in to your GNOME desktop as the user who will stream. Then:

```sh
git clone https://github.com/shreyk273/lightpath.git
cd lightpath
host/install.sh
```

`host/install.sh` asks for your sudo password and then:

1. Installs packages: Tailscale, CUDA, build tools, ffmpeg.
2. Opens Sunshine's ports in ufw or nftables, if one of them is active. The ports are open to
   private networks and to Tailscale only.
3. Starts `tailscaled` and lets your user control it.
4. Loads the `uinput` module and raises network buffer sizes (`/etc/sysctl.d/90-lightpath.conf`).
5. With GDM, installs the login-screen stream (`lightpath-greeter-watch.service`).
6. Downloads Sunshine at the commit in `patches/sunshine/UPSTREAM_COMMIT`, applies the patch, and
   builds and installs the package `sunshine-lightpath`.
7. Writes `~/.config/sunshine/sunshine.conf` and creates a login for Sunshine's web UI.
8. Installs the Lightpath agent, the Steam game list updater, and a small GNOME Shell extension
   as user services.

If another Sunshine package is installed, remove it first (`sudo pacman -R sunshine`). The build
stops and tells you if it finds one.

Then sign in to Tailscale:

```sh
tailscale up
```

Log out of GNOME and back in once, so GNOME loads the Lightpath extension.

To update later, run `git pull` and `host/install.sh` again. Use `host/install.sh --no-build` to
skip rebuilding Sunshine.

## Install on the Mac

Open Terminal and run:

```sh
curl -fsSL https://raw.githubusercontent.com/shreyk273/lightpath/main/mac/install.sh | bash
```

The installer:

1. Installs Tailscale if it is missing. Sign in with the same account as the PC when it asks.
2. Installs Lightpath's Moonlight build to `/Applications/Moonlight.app`. If that build cannot be
   downloaded, it installs the official Moonlight 6.2.0 instead.
3. Installs the `lightpath` command, and the apps "Lightpath" and "Lightpath Steam".
4. Installs `awdl-guard`, a small root service that turns off AirDrop's Wi-Fi radio (AWDL) during
   a stream. AWDL makes Wi-Fi switch channels, which causes lag spikes.
5. Sets Moonlight's resolution and frame rate to your Mac's screen.
6. Finds the PC on Tailscale and pairs with it. The PC must be on.

The installer finds the PC by looking for an online Linux machine on your Tailscale network that
runs the Lightpath agent. If you have more than one, name it:

```sh
curl -fsSL https://raw.githubusercontent.com/shreyk273/lightpath/main/mac/install.sh | LIGHTPATH_PC=my-pc bash
```

`my-pc` is the PC's machine name in Tailscale.

The Mac app and helpers are built by GitHub Actions (`.github/workflows/mac.yml`) and published
as the `mac-latest` release. They are not signed with an Apple developer certificate. The
installer removes the quarantine flag so macOS opens them.

## Use

Open "Lightpath" from Spotlight or Applications. It wakes the PC if needed and opens the PC's
desktop full screen. "Lightpath Steam" opens Steam Big Picture instead. Installed Steam games
also show up as their own apps in Moonlight.

Keys during a stream:

- Ctrl+Option+Shift+Q stops the stream.
- Ctrl+Option+Shift+S shows performance stats.
- Ctrl+Option+Shift+Z releases the keyboard and mouse so Cmd+Tab goes back to the Mac.
- Ctrl+Option+Shift+M switches between absolute and relative mouse.
- Swiping between spaces also gets you back to the Mac.

Mac shortcuts on the PC:

- Cmd+key works as Ctrl+key: copy, paste, undo, save, find, new tab.
- Cmd+Tab and Cmd+` switch windows.
- Tap Cmd alone to open GNOME's Activities overview.
- Control+Cmd+key sends Super+key, for GNOME's own Super shortcuts.
- Cmd+Shift+3 and Cmd+Shift+4 take screenshots with GNOME's screenshot shortcuts.
- Cmd+Space opens search.
- Cmd+Left and Cmd+Right go to the start and end of the line. Option+Left and Option+Right move
  by word.
- Cmd+Q sends Ctrl+Q, which quits most Linux apps. Cmd+H and Cmd+M minimize the window.
- Cmd+[ and Cmd+] go back and forward.

If the PC is at its login screen, Lightpath shows it. Type your password. When the desktop is
ready, the Mac reconnects to it by itself.

The `lightpath` command in Terminal:

```
lightpath              stream the desktop (same as the Lightpath app)
lightpath steam        stream Steam Big Picture
lightpath wake         wake the PC
lightpath status       show how the PC is reachable and the bandwidth over Tailscale
lightpath pair         pair again
lightpath settings     show settings
lightpath set KEY VAL  change a setting
lightpath update       update Moonlight, the helpers and the command
```

On the home network Lightpath streams HEVC at 150 Mbps. Over Tailscale it measures the bandwidth
from the PC first and uses 65% of it, between 6 and 80 Mbps. It uses AV1 over Tailscale on M3
and newer Macs, which decode AV1 in hardware, and HEVC on older Macs.

## Configuration

### PC

Set these when you run `host/install.sh`:

| Variable | Default | Meaning |
|---|---|---|
| `LIGHTPATH_NAME` | the hostname | The name Moonlight shows for the PC. |
| `LIGHTPATH_BASE_PORT` | 47989 | Sunshine's base port. All other ports follow from it. |

For example: `LIGHTPATH_BASE_PORT=48989 host/install.sh --no-build`. A later run keeps the name
and port from the existing `sunshine.conf` unless you set them again.

Your own Sunshine settings go in `~/.config/lightpath/sunshine.local.conf`, one `key = value` per
line. `host/install.sh` writes them into `sunshine.conf` ahead of Lightpath's defaults, so yours
win. Run `host/install.sh --no-build` after changing that file. The defaults are in
`host/config/sunshine.conf`. Sunshine's options are described in its
[configuration docs](https://github.com/LizardByte/Sunshine/blob/master/docs/configuration.md).
The Lightpath patch adds `capture = mutter`, `nvenc_preset_low_bitrate`,
`nvenc_low_bitrate_kbps`, `mac_shortcuts` and `clipboard_sharing`, and makes
`nvenc_split_encode` work on Linux.

Apps: `~/.config/sunshine/apps.json`. The Steam updater adds one entry per installed Steam game
(native Steam in `~/.local/share/Steam`) and leaves your other entries alone.

Sunshine's web UI is at `https://localhost:47990` (base port + 1). The login is in
`~/.config/lightpath/sunshine-web.cred`.

### Mac

`lightpath set KEY VALUE` changes these. They are stored in
`~/Library/Application Support/Lightpath/config`.

| Key | Default | Meaning |
|---|---|---|
| `PC_NAME` | found at pairing | The PC's machine name in Tailscale. |
| `SUNSHINE_PORT` | `auto` | Sunshine's base port. `auto` uses the port the PC reports. |
| `RESOLUTION` | `auto` | `WIDTHxHEIGHT`. `auto` is the Mac's screen size below the notch. |
| `FPS` | `auto` | Frame rate. `auto` is the Mac screen's refresh rate. |
| `LAN_BITRATE_KBPS` | 150000 | Bitrate on the home network. |
| `LAN_CODEC` | HEVC | Codec on the home network: H.264, HEVC or AV1. |
| `REMOTE_CODEC` | `auto` | Codec over Tailscale. `auto` is AV1 on M3 and newer, else HEVC. |
| `REMOTE_HEADROOM` | 65 | Percent of the measured bandwidth to use over Tailscale. |
| `REMOTE_MIN_KBPS` | 6000 | Lowest bitrate over Tailscale. |
| `REMOTE_MAX_KBPS` | 80000 | Highest bitrate over Tailscale. |
| `WAKE_PORT` | 9 | UDP port for wake packets sent from outside the home network. |
| `WAKE_TIMEOUT` | 75 | Seconds to wait for the PC to wake. |

### Waking the PC

Lightpath sends Wake-on-LAN magic packets. It does not turn Wake-on-LAN on. Turn it on in the
PC's BIOS and for the network connection, for example:

```sh
nmcli connection modify "<connection>" 802-3-ethernet.wake-on-lan magic   # wired
nmcli connection modify "<connection>" 802-11-wireless.wake-on-wlan magic # Wi-Fi
```

Wi-Fi wake only works if the Wi-Fi card and driver support it.

At home the Mac sends the packets to the local network. Away from home it sends them to the PC's
public IPv6 addresses and the home's public IPv4 address on `WAKE_PORT`. For IPv4 that needs a
port forward on your router to the PC; for IPv6 the router's firewall must let the packet through.

There is one more option for waking from anywhere: an always-on device at home that sends the
magic packet when asked. Put an `https://` URL in `~/.config/lightpath/wake-relay` on the PC. The
Mac learns it from the PC and, while waking, sends an HTTP POST with the body `wake` to that URL
every 16 seconds. A private [ntfy](https://ntfy.sh) topic works for this. Lightpath does not
include the device or its software.

## Troubleshooting

Logs on the PC:

```sh
journalctl --user -u app-dev.lizardbyte.app.Sunshine.service -f   # Sunshine
journalctl --user -u lightpath-agent.service -f                   # pairing, speakers, wake
journalctl -u lightpath-greeter-watch.service -u lightpath-greeter.service   # login screen
```

Logs on the Mac: `~/Library/Logs/lightpath.log` and `/tmp/lightpath.log`.

- "No PC running Lightpath found on Tailscale": the PC is off, not signed in to Tailscale, or on
  a different Tailscale account. Check `tailscale status` on both. Or set the name with
  `lightpath set PC_NAME <name>` and run `lightpath pair`.
- Pairing fails: the agent only approves Macs on the same Tailscale account as the PC. Check that
  `lightpath-agent.service` runs on the PC, then run `lightpath pair` again.
- The stream connects but there is no picture, or Sunshine logs that it cannot create a virtual
  monitor: check that you are in a GNOME Wayland session (`echo $XDG_SESSION_TYPE`) and that the
  GNOME version is 48 or newer.
- Cmd+C does not copy in a terminal: the GNOME extension is not loaded. Log out and back in, then
  check `gnome-extensions info lightpath@lightpath.local`.
- After the stream, sound stays on Sunshine's virtual output: the agent moves it back within a few
  seconds. It remembers the output you last chose in `~/.config/lightpath/speakers`.
- The build stops with a package conflict: remove the other Sunshine package and run again.
- The Mac cannot reach the PC at home but works over Tailscale: the firewall on the PC may block
  the LAN. `host/setup-root.sh` opens the ports only for ufw or nftables.

## Limits

- PC: NVIDIA GPUs and GNOME on Wayland only. No AMD or Intel encoding, no KDE, no X11 for the
  virtual display.
- PC scripts: Arch-based distributions only.
- Mac only for the Lightpath features. Other Moonlight clients can still connect and stream, but
  without Mac shortcuts, clipboard sharing or trackpad scrolling.
- The login-screen stream captures the PC's real screen through KMS. It is not matched to the
  Mac's resolution, and it needs a monitor connected and on.
- HDR is off.
- The agent's port (48900) is fixed. It is only reachable over Tailscale, if the firewall is
  set up by `host/setup-root.sh`. Every request is checked against your Tailscale account.
- The Mac app is not notarized.

## Measurements

One PC (RTX 4090, two NVENC engines) streaming to itself at 3024x1890, 120 fps, 150 Mbps. Host
processing time per frame, average and maximum:

| Encoder setting | Avg / max |
|---|---|
| HEVC, preset P1, split-frame | 2.2 / 4.0 ms |
| HEVC, preset P1, one engine (upstream Linux) | 3.6 / 6.3 ms |
| AV1, preset P1, split-frame | 2.4 / 4.9 ms |
| HEVC, preset P4, split-frame | 4.3 / 9.0 ms |
| AV1, preset P4, split-frame | 3.6 / 6.6 ms |

`host/tools/loopback-bench.sh` runs the same test on your PC. It needs the Moonlight Flatpak;
the script's header explains how to pair it.

## Tests

- `tests/unit/test_mac_keymap.cpp`, added by the Sunshine patch: 45 tests of the Mac shortcut
  translation (35 `MacKeymapTest`, 10 `MacKeyboardPassthroughTest`). Build Sunshine with
  `-DBUILD_TESTS=ON` and run `test_sunshine --gtest_filter='Mac*'`.
- `tests/lightpath/lightpath_input_test.cpp`, added by the Moonlight patch: trackpad and clipboard
  logic. The build command is in the file's first lines.
- `host/tests/clipboard/run.sh`: checks clipboard sharing and touchpad scrolling against the
  running GNOME session. Needs a logged-in GNOME session, `python-gobject`, and the patched
  Sunshine source in `vendor/sunshine` (created by `host/build-sunshine.sh`).

## Files

```
host/
  install.sh              PC installer (runs everything below)
  setup-root.sh           packages, firewall, Tailscale, uinput, sysctl, login-screen stream
  build-sunshine.sh       download Sunshine, apply the patch, build and install the package
  config/                 Lightpath's sunshine.conf defaults and the starting apps.json
  agent/                  lightpath-agent: pairing, host facts, speed test, speaker guard
  greeter/                login-screen stream (GDM)
  gnome-extension/        reports the focused window to Sunshine (for terminal shortcuts)
  systemd/                user services
  pkg/                    PKGBUILD for sunshine-lightpath
  tools/                  Steam game list updater, loopback benchmark
  tests/clipboard/        clipboard and scrolling test
mac/
  install.sh              Mac installer
  lightpath               the lightpath command
  awdl-guard/             turns off AWDL during a stream (C)
  wake/                   sends Wake-on-LAN packets (C)
patches/
  sunshine/               the Sunshine patch and the upstream commit it applies to
  moonlight-qt/           Moonlight patches and the upstream commit
  moonlight-common-c/     patch for Moonlight's network library
.github/workflows/mac.yml builds the Mac app and helpers, publishes the mac-latest release
```

## Ports

With the default base port 47989, these are Sunshine's standard ports: 47984, 47989, 47990 and
48010 over TCP, and 47998 to 48010 over UDP. 47990 is the web UI. With another base port they
move by the same amount. The agent uses TCP 48900.

## License

GPL-3.0. Sunshine and Moonlight are GPL-3.0, and this repository contains patches to both. See
[LICENSE](LICENSE).

<p align="center">
  <img src="flutter/assets/icon.png" width="112" alt="Ccc Desk logo">
</p>

<h1 align="center">Ccc Desk</h1>

<p align="center">
  An open-source remote desktop client built on the RustDesk core<br>
  Redesigned desktop &amp; mobile UI · Account and device sync · Fully self-hostable
</p>

<p align="center">
  <a href="https://desk.lccc1991.cn"><b>Official website / downloads: https://desk.lccc1991.cn</b></a><br>
  <a href="https://github.com/Lcccccc/cccDesk">GitHub repository</a> ·
  <b>English</b> | <a href="README.md">简体中文</a>
</p>

<p align="center">
  <a href="LICENCE"><img src="https://img.shields.io/badge/License-AGPL--3.0-blue.svg" alt="License: AGPL-3.0"></a>
  <a href="https://github.com/rustdesk/rustdesk"><img src="https://img.shields.io/badge/Base-RustDesk%201.5.5-orange.svg" alt="Based on RustDesk 1.5.5"></a>
  <img src="https://img.shields.io/badge/Platform-Windows%20%7C%20macOS%20%7C%20Android-success.svg" alt="Platform">
  <img src="https://img.shields.io/badge/Flutter-3.24.5-blue.svg" alt="Flutter">
</p>

> [!IMPORTANT]
> **Fork notice**: Ccc Desk is a fork of [RustDesk](https://github.com/rustdesk/rustdesk) **1.5.5**, licensed under **AGPL-3.0**.
> The remote desktop core (connections, video/audio codecs, input injection, clipboard, file transfer, relay) comes from the
> RustDesk core unmodified. Changes in this project are concentrated in the **front-end UI, branding, account/device
> business logic, platform runners and macOS adaptation**. Ccc Desk is not affiliated with or endorsed by the RustDesk project.

---

## Table of Contents

- [Features](#features)
- [Screenshots](#screenshots)
- [Relationship with RustDesk](#relationship-with-rustdesk)
- [Architecture](#architecture)
- [Project Structure](#project-structure)
- [Building the Client](#building-the-client)
- [Configuring Your Own Server](#configuring-your-own-server)
- [Server Deployment](#server-deployment)
- [Usage](#usage)
- [Auto Update](#auto-update)
- [FAQ](#faq)
- [Security Notes](#security-notes)
- [Contributing](#contributing)
- [License & Credits](#license--credits)

---

## Features

- **Account & device sync**: register / sign in with a phone number; devices bind to the account automatically and report online status in real time; connect to devices on the same account with one click, no pairing code needed.
- **Local mode**: use without an account — enter the peer's 9-digit device ID and password to connect (handy for LAN or ad-hoc assistance).
- **Remote session control center**:
  - Quality presets and custom quality, frame rate, resolution
  - Fit-to-window / original ratio, fullscreen
  - Bidirectional clipboard sync, file transfer window
  - Privacy mode, lock remote screen, send Ctrl+Alt+Del (Windows peers only)
  - Session info (FPS, bitrate, RTT, direct / relay status)
- **Security settings**: connection approval mode (password / local click / either), password type (temporary / permanent / both), permanent password, per-feature toggles (keyboard & mouse, clipboard, file transfer, audio, privacy mode).
- **Network settings**: adaptive bitrate, direct IP access, TCP / UDP hole punching, IPv6 P2P.
- **Self-hosted servers**: talks to your own RustDesk ID / relay servers and the Ccc account service instead of RustDesk public servers; server details are injected at build time and never hard-coded in the source.
- **In-app updates**: Windows (`latest.yml`, silent install), macOS (`latest-mac.yml`, opens dmg/zip), Android (`android-latest.json`, in-app download and installer).
- **macOS support**: menu bar icon, close-to-menu-bar, permission checklist for Screen Recording / Accessibility / Input Monitoring / background service, Apple Silicon (`screencapturekit`) builds.
- **Android app**: a fresh UU-style mobile UI, touch mode by default, with gestures such as one-finger drag, long-press left click and two-finger right click.

## Screenshots

> Screenshots are from the Windows client (v0.8.1) with no real server configured.

| Main window | Start assistance |
| --- | --- |
| ![Main window](docs/images/desktop-main.png) | ![Start assistance](docs/images/desktop-assist.png) |

| Settings · General | Settings · Security |
| --- | --- |
| ![Settings · General](docs/images/desktop-settings.png) | ![Settings · Security](docs/images/desktop-settings-security.png) |

## Relationship with RustDesk

Ccc Desk is a fork of RustDesk 1.5.5 (upstream commit `15624fb`) and is licensed under the same **AGPL-3.0** license.

### What this fork changes

- **Flutter front-end**
  - `flutter/lib/ccc/`: custom desktop UI (main window, device list, remote assistance, settings, session control center, account/device API client, update checks)
  - `flutter/lib/uu/`: UU-style Android UI
  - Entry points and branding changes in `flutter/lib/main.dart`, `flutter/lib/common.dart`, etc.
- **Account & device logic**: phone-number accounts, device presence over WebSocket, connection credential sync, in-app updates (implemented in the client against a companion server over HTTP / WebSocket)
- **Companion server**: `server/` (standalone Rust crate `ccc-server`) implements accounts, device presence, signaling, the admin panel and update file hosting
- **Platform runners & assets**
  - Windows runner title/icon, Android `MainActivity` (in-app APK install), macOS Runner (`Info.plist` / `MainMenu.xib` / icon / permission strings / build script)
  - Brand icons and copy (`res/`, `flutter/assets/`)
- **Only Rust core change**: ~12 lines in `src/core_main.rs` for macOS — spawns a `--tray` helper from the GUI when the background daemon is not installed, so a hidden main window can be restored.

### What is unchanged

The RustDesk core is untouched: protocol and rendezvous, audio/video codecs, screen capture, input injection, clipboard, file transfer, port forwarding, terminal, privacy mode and background service (`src/` except the 12 lines above, and all of `libs/`, match upstream).

### Why the bundle is still named `RustDesk.app`

The macOS bundle keeps the filename `RustDesk.app` (Finder and the menu bar show **Ccc Desk**): the Rust core checks `/Applications/RustDesk.app` to detect installation and derives launchd service and update paths from it. Renaming the `.app` breaks the background service and auto-update.

## Architecture

```
┌──────────────────────── Client (this repo) ────────────────────────┐
│  Flutter UI (flutter/lib/ccc desktop / flutter/lib/uu Android)    │
│        │ Flutter Rust Bridge (FFI)                                 │
│        ▼                                                           │
│  RustDesk 1.5.5 core (librustdesk)                                 │
│  capture · codecs · input injection · file transfer · protocol     │
└───────────────┬──────────────────────────────┬────────────────────┘
                │ wss:// account/signaling (443)│ RustDesk protocol
                ▼                              ▼
        ┌───────────────┐             ┌─────────────────┐
        │   ccc-server  │◀── admin ──▶│ hbbs / hbbr     │
        │ account /     │             │ ID 21116 (TCP/UDP)
        │ devices /     │             │ relay 21127 (TCP)
        │ presence /    │             └─────────────────┘
        │ admin / updates│
        └───────────────┘
```

- **hbbs / hbbr**: RustDesk ID (hole punching) and relay servers; they register devices and establish the end-to-end encrypted data channel.
- **ccc-server**: companion account/device/signaling service (source in this repository under `server/`) providing phone accounts, device list and presence, admin panel and update file hosting.
- Without ccc-server, the client can still be used in "skip sign-in" local mode with device ID + password.

## Project Structure

```
flutter/lib/ccc/        Desktop Ccc Desk UI (Windows / macOS)
  config.dart           Build-time configuration (dart-define) and defaults
  state.dart            Account, device and local info state
  api.dart              Account service HTTP / WebSocket client
  update.dart           Desktop update check and install
  screens/              Main window, all devices, assistance, settings
  session/              Remote session control center (CccRemoteToolbar)
  widgets/              Shared widgets and macOS permission checklist
flutter/lib/uu/         UU-style Android UI
flutter/windows/        Windows runner
flutter/macos/          macOS runner (with macOS adaptation)
flutter/android/        Android runner
src/                    RustDesk 1.5.5 core (Rust)
libs/                   RustDesk core libraries (scrap, enigo, clipboard, ...)
deploy/config/          Client build configuration template (ccc_config.example.json)
deploy/windows/         Windows Inno Setup script
deploy/macos/           macOS build script and notes (build_macos.sh / README.md)
server/                 ccc-server: account / device / signaling / update service (standalone Rust crate)
  src/server/           HTTP API, WebSocket, TCP relay, state store, admin panel page
  Dockerfile            Server image build
  docker-compose.yml    One-command deployment (ccc-server + Caddy)
docs/images/            README screenshots
```

## Building the Client

### Prerequisites

| Platform | Requirements |
| --- | --- |
| Common | Git (with submodules), Flutter **3.24.5**, Rust ≥ 1.81 (`rustup`) |
| Windows | Visual Studio 2022 (Desktop development with C++), Windows 10/11 SDK |
| macOS | Xcode, CocoaPods, `pkg-config`, `vcpkg`; **Apple Silicon requires Flutter 3.44.9** (3.24.5's arm64 engine crashes in text input) |
| Android | Android SDK / NDK (r25c+), JDK 17, `cargo-ndk`, `vcpkg` |

### 1. Get the source

```bash
git clone --recursive https://github.com/Lcccccc/cccDesk.git
cd cccDesk
```

If already cloned without submodules:

```bash
git submodule update --init --recursive
```

### 2. Generate flutter-rust-bridge files

`flutter/lib/generated_bridge.dart`, `src/bridge_generated.rs`, `flutter/macos/Runner/bridge_generated.h` and related files are git-ignored and must be generated once before the first build:

```bash
cargo install cargo-expand --version 1.0.95 --locked
cargo install flutter_rust_bridge_codegen --version 1.80.1 --features uuid --locked

flutter_rust_bridge_codegen \
  --rust-input ./src/flutter_ffi.rs \
  --dart-output ./flutter/lib/generated_bridge.dart \
  --c-output ./flutter/macos/Runner/bridge_generated.h

cd flutter
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

### 3. Server configuration

**Official website downloads** (<https://desk.lccc1991.cn>) are built with the official Ccc Desk server configuration injected (account / signaling URL, hbbs, hbbr, public key and update URLs), so they work immediately after installation.

**Building from GitHub source** does not include official server settings by default (`flutter/lib/ccc/config.dart` defaults are empty and `ccc_config.json` is git-ignored). You can either:

- build without a config file: no server is baked in, and the signaling URL can be entered on the sign-in page;
- self-host: copy `deploy/config/ccc_config.example.json` to `ccc_config.json`, fill in your own server details, and build with `--dart-define-from-file=../ccc_config.json` (or pass `--dart-define` values):

| Field | Description | Example |
| --- | --- | --- |
| `CCC_SIGNALING_URL` | Account / device / signaling endpoint (WebSocket) | `wss://desk.example.com` |
| `CCC_ID_SERVER` | RustDesk hbbs address (`host:port`) | `203.0.113.10:21116` |
| `CCC_RELAY_SERVER` | RustDesk hbbr address (`host:port`) | `203.0.113.10:21127` |
| `CCC_SERVER_KEY` | hbbs public key (`id_ed25519.pub`) | `AbCdEf...=` |
| `CCC_UPDATE_URL` | Windows update manifest | `https://desk.example.com/updates/latest.yml` |
| `CCC_MAC_UPDATE_URL` | macOS update manifest | `https://desk.example.com/updates/latest-mac.yml` |
| `CCC_ANDROID_UPDATE_URL` | Android update manifest | `https://desk.example.com/updates/android-latest.json` |

> Without `CCC_SIGNALING_URL` the sign-in page leaves the server field empty and you can enter it manually; with it, both the sign-in page and backend requests use that address by default.

### 4. Build for Windows

```powershell
# Build the Rust core DLL (target/release/librustdesk.dll)
cargo build --locked --features flutter,hwcodec --lib --release

# Optional: virtual display support
cd libs/virtual_display/dylib
cargo build --locked --release
cd ../../..

# Build the Flutter app (CMake copies librustdesk.dll automatically)
cd flutter
flutter build windows --release --dart-define-from-file=../ccc_config.json
```

Output: `flutter/build/windows/x64/runner/Release/`. Use `deploy/windows/CccDesk.iss` with Inno Setup to build an installer (it expects the Release output and VC runtime DLLs under `dist/stage/`).

### 5. Build for Android

```bash
# 1) Build Android dependencies (requires ANDROID_NDK_HOME and VCPKG_ROOT)
bash flutter/build_android_deps.sh arm64-v8a

# 2) Build the Rust core (target/aarch64-linux-android/release/librustdesk.so)
cargo install cargo-ndk
cd flutter
./ndk_arm64.sh
mkdir -p android/app/src/main/jniLibs/arm64-v8a
cp ../target/aarch64-linux-android/release/librustdesk.so android/app/src/main/jniLibs/arm64-v8a/
cp "$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/<host>/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" \
   android/app/src/main/jniLibs/arm64-v8a/

# 3) Build the APK
flutter build apk --release --target-platform android-arm64 \
  --dart-define-from-file=../ccc_config.json
```

Output: `flutter/build/app/outputs/flutter-apk/app-release.apk`.

### 6. Build for macOS

macOS needs extra tooling and patches; see [`deploy/macos/README.md`](deploy/macos/README.md). In short:

```bash
export VCPKG_ROOT=~/vcpkg
cp deploy/config/ccc_config.example.json ccc_config.json   # fill in your server details
bash deploy/macos/build_macos.sh
```

Output: `flutter/build/macos/Build/Products/Release/RustDesk.app` (shown as **Ccc Desk** in Finder) plus zip / dmg under `dist/macos/`.

## Configuring Your Own Server

The client reads the following values at build time via `ccc_config.json` (Dart `String.fromEnvironment`):

- Account / device / signaling: `CCC_SIGNALING_URL`
- RustDesk ID / relay: `CCC_ID_SERVER`, `CCC_RELAY_SERVER`, `CCC_SERVER_KEY`
- Update manifests: `CCC_UPDATE_URL`, `CCC_MAC_UPDATE_URL`, `CCC_ANDROID_UPDATE_URL`

You can also pass `--dart-define` directly without a config file:

```bash
flutter build windows --release \
  --dart-define=CCC_SIGNALING_URL=wss://desk.example.com \
  --dart-define=CCC_ID_SERVER=203.0.113.10:21116 \
  --dart-define=CCC_RELAY_SERVER=203.0.113.10:21127 \
  --dart-define=CCC_SERVER_KEY=YOUR_HBBS_PUBLIC_KEY
```

## Server Deployment

A complete self-hosted setup has two parts:

1. **RustDesk ID / relay (required)**: `hbbs` + `hbbr`; the open-source [rustdesk-server](https://github.com/rustdesk/rustdesk-server) works as-is.
2. **Ccc account / signaling service (optional, full account experience)**: `ccc-server` provides phone accounts, device list and presence, admin panel and update hosting. Its source lives in this repository under [`server/`](server/) as a standalone Rust crate — see [`server/README.md`](server/README.md).

### Ports

| Port | Protocol | Component | Purpose |
| --- | --- | --- | --- |
| 80 | TCP | Reverse proxy | TLS certificate issuance / renewal |
| 443 | TCP | Reverse proxy → `ccc-server:8877` | Account API, WebSocket signaling, admin panel, update files |
| 21116 | TCP + UDP | `hbbs` | RustDesk ID / hole punching |
| 21127 | TCP | `hbbr` | RustDesk relay (this project uses 21127 to avoid clashing with 21117) |
| 21117 | TCP | `ccc-server` | Legacy client TCP relay (not used by the new RustDesk client) |
| 21120 / 21121 | TCP | `hbbs` / `hbbr` admin API | Bind to `127.0.0.1`; called by the `ccc-server` admin panel |

### 1. Deploy hbbs / hbbr (RustDesk ID / relay)

Start `hbbs` once to generate the key pair (`id_ed25519` / `id_ed25519.pub`) in the data directory:

```bash
mkdir -p data
# Start hbbs once to generate keys (replace your-domain.example with your domain or IP)
docker run --rm --network host -v "$PWD/data:/root" \
  rustdesk/rustdesk-server:latest hbbs -r your-domain.example:21127
# Stop with Ctrl+C, then read the public key for CCC_SERVER_KEY in ccc_config.json
cat data/id_ed25519.pub
```

Recommended `docker-compose.yml`:

```yaml
services:
  hbbs:
    image: rustdesk/rustdesk-server:latest
    container_name: hbbs
    network_mode: host
    command: hbbs -r your-domain.example:21127
    volumes:
      - ./data:/root
    restart: unless-stopped

  hbbr:
    image: rustdesk/rustdesk-server:latest
    container_name: hbbr
    network_mode: host
    command: hbbr -p 21127 -k <YOUR_HBBS_PUBLIC_KEY>
    volumes:
      - ./data:/root
    restart: unless-stopped
```

> If you use the `ccc-rustdesk-server` build with admin APIs (optional), add `ADMIN_TOKEN=<random long string>`,
> `ADMIN_PORT=21120` (hbbs) / `21121` (hbbr) and `ADMIN_BIND=127.0.0.1`, and configure the same `RUSTDESK_ADMIN_TOKEN`
> plus admin URLs in `ccc-server` so the admin panel can inspect and manage hbbs / hbbr.

### 2. Deploy ccc-server (account / device / signaling)

`ccc-server` lives in this repository under `server/` as a standalone Rust service (`axum`, HTTP API + WebSocket) that also serves the admin panel and update files. Full API and configuration notes are in [`server/README.md`](server/README.md).

Environment variables:

| Variable | Default | Description |
| --- | --- | --- |
| `SIGNALING_HOST` | `0.0.0.0` | Listen address (0.0.0.0 inside the container, exposed only via the reverse proxy) |
| `SIGNALING_PORT` | `8877` | HTTP API / WebSocket / admin / updates port |
| `RELAY_PORT` | `21117` | Legacy client TCP relay port |
| `RELAY_PUBLIC_HOST` | empty | Public relay hostname (your domain) |
| `DATA_FILE` | `data/db.json` | User and device database path |
| `UPDATES_DIR` | `updates` | Update manifests and installers directory |
| `ADMIN_PASSWORD` | random, printed to logs when unset | Password for `/admin` — **set it explicitly** |
| `RUSTDESK_HBBS_ADMIN` | empty | hbbs admin URL, e.g. `http://127.0.0.1:21120` (optional) |
| `RUSTDESK_HBBR_ADMIN` | empty | hbbr admin URL, e.g. `http://127.0.0.1:21121` (optional) |
| `RUSTDESK_ADMIN_TOKEN` | empty | Must match `ADMIN_TOKEN` on hbbs / hbbr (optional) |

One-command deployment with Docker Compose (`server/docker-compose.yml` ships both `ccc-server` and a Caddy reverse proxy that obtains TLS certificates automatically):

```bash
cd server
cp .env.example .env
# Edit .env: DOMAIN=your-domain.example, ADMIN_PASSWORD=<strong password>, optional hbbs/hbbr admin URLs
docker compose up -d --build
docker compose ps
docker compose logs -f signal
```

`./data` is mounted as `/app/data` (user/device database `db.json`) and `./updates` as `/app/updates` (manifests and installers, read-only). `signal` binds 8877 on `127.0.0.1` only; public HTTP / WebSocket is exposed by Caddy on 443. `21117/TCP` is the legacy client relay port.

You can also build and run it directly without Docker:

```bash
cd server
ADMIN_PASSWORD=<strong-password> \
SIGNALING_HOST=127.0.0.1 SIGNALING_PORT=8877 RELAY_PORT=21117 \
RELAY_PUBLIC_HOST=your-domain.example \
DATA_FILE=./data/db.json UPDATES_DIR=./updates \
cargo run --release
```

Then put Nginx / Caddy in front of `127.0.0.1:8877` as described in the next section.

### 3. Reverse proxy and TLS

Expose `ccc-server` to the internet only through port 443 (Caddy obtains Let's Encrypt certificates and upgrades WebSocket automatically):

```caddyfile
your-domain.example {
    reverse_proxy 127.0.0.1:8877
}
```

Equivalent Nginx essentials:

```nginx
location / {
    proxy_pass http://127.0.0.1:8877;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_set_header Host $host;
    proxy_read_timeout 3600s;
}
```

Verify:

```bash
curl https://your-domain.example/health
# Expected: Ccc Desk signaling + relay service
curl -I https://your-domain.example/admin
# Expected: 200
```

### 4. Update file hosting

`/updates/*` is served by `ccc-server` (with Range support) from `UPDATES_DIR` (mounted read-only from `./updates`). Upload new manifests and installers to that directory without restarting the service. See [Auto Update](#auto-update) for manifest formats.

### 5. Point the client at your server

1. Official downloads are preconfigured with the official server (`wss://desk.lccc1991.cn`, `175.178.149.91:21116` / `21127` and the matching public key) and work immediately after sign-in.
2. To self-host, copy `deploy/config/ccc_config.example.json` to `ccc_config.json`, fill in `CCC_SIGNALING_URL`, `CCC_ID_SERVER`, `CCC_RELAY_SERVER` and `CCC_SERVER_KEY`, and rebuild the client (see [Configuring Your Own Server](#configuring-your-own-server)).
3. A source build without a config file can enter the signaling URL on the sign-in page.
4. The client registers its ID with `hbbs` and syncs account presence over the configured `wss://` address.

## Usage

### Sign in / register

- Enter an 11-digit phone number and password to sign in, or switch to "Register" to create an account.
- Devices bind to the account automatically and report online status.
- Choose "Skip sign-in, use local mode" to connect with a device ID and password without an account.

### Main window

- **My devices** on the left lists devices on the same account with online status; click one to open its details and connect.
- The **This device** card shows the local 9-digit ID and temporary password, with copy ID / copy temporary password / refresh password / refresh local info.
- **All devices** manages local and same-account devices, including rename and delete.
- **Start assistance** connects by the peer's device ID, trying a direct connection first and falling back to relay when needed.

### Being controlled

- Settings → Security → Connection approval: `Password`, `Local click`, or `Either`.
- Password type: `Temporary`, `Permanent`, or `Both`; the permanent password can be changed in settings.
- "Allow remote actions" toggles keyboard & mouse, clipboard sync, file transfer, audio and privacy mode independently.

### Remote session control center

Once connected, open the control center from the top toolbar:

- **Quality**: quality presets, custom quality, frame rate, resolution
- **Display**: fit to window / original ratio, fullscreen
- **Actions**: privacy mode, lock remote screen, send Ctrl+Alt+Del (shown only for Windows peers)
- **Clipboard**: toggle text clipboard sync
- **Files**: open the file transfer window
- **Session**: FPS, bitrate, RTT, direct / relay status

### Settings

- **General**: account status, local device info, keep this device awake while controlling, share clipboard across sessions
- **Security**: approval mode, password type and permanent password, allowed remote actions
- **Network**: adaptive bitrate, direct IP access, TCP / UDP hole punching, IPv6 P2P
- **About**: version, check for updates, open-source license, self-hosted server notes

### macOS permissions

On first launch a "macOS permissions" card appears at the top of the main window:

- **Screen Recording**: required to capture the screen when being controlled
- **Accessibility**: required to simulate keyboard and mouse when controlling a remote device
- **Input Monitoring**: required to receive global keyboard input when controlling a remote device (restart the app after granting)
- **Background service**: launch at login and unattended access (the app must be in `/Applications`)

The app runs as a menu bar app (no Dock icon); closing the main window hides it to the menu bar, and "Open" in the menu bar icon brings it back.

### Android

- Phone sign-in / registration, device list, recent connections and favorites.
- Touch mode by default: one-finger drag, long-press left click and drag, two-finger tap for right click; switch to mouse mode from the remote toolbar.
- The "Mine" tab lets you change the signaling server, view local device info, and check for / install updates.

## Auto Update

"Settings → About → Check for updates" fetches the manifest for the current platform:

### Windows: `latest.yml`

```yaml
version: 0.8.2
path: CccDesk-Setup-0.8.2.exe
sha512: <base64 SHA-512>
size: 24138802
releaseDate: '2026-12-18T11:40:00.000000Z'
```

The installer is executed silently (`/VERYSILENT`) after download.

### macOS: `latest-mac.yml`

```yaml
version: 0.8.2
path: CccDesk-0.8.2-macOS-arm64.dmg   # or .zip / .pkg
sha512: <base64 SHA-512>
size: 12345678
```

The downloaded package is opened with the default handler (`.dmg` mounts automatically; drag Ccc Desk into Applications).

### Android: `android-latest.json`

```json
{
  "version": "0.8.2",
  "versionCode": 2076,
  "url": "ccc-desk-0.8.2-android-arm64.apk",
  "size": 28771930,
  "sha256": "<hex SHA-256>",
  "notes": "Release notes"
}
```

`url` may be an absolute URL, a `/`-prefixed path, or a filename relative to the manifest directory. The client verifies the download and launches the system installer.

## FAQ

- **"Please enter a signaling server address" on sign-in**: `CCC_SIGNALING_URL` was not set at build time. Enter your `wss://` URL on the sign-in page or rebuild with the config.
- **Stuck on "Connecting"**: signaling works but the data channel does not. Check that `21116/TCP+UDP` (hbbs) and `21127/TCP` (hbbr) are open and that `CCC_SERVER_KEY` matches `hbbs`'s `id_ed25519.pub`.
- **Black screen when controlled on macOS**: grant Screen Recording permission from the card at the top of the window and restart the app.
- **No input when controlling from macOS**: grant Accessibility and Input Monitoring permissions.
- **Why is the macOS app called `RustDesk.app`?**: see [Why the bundle is still named `RustDesk.app`](#why-the-bundle-is-still-named-rustdeskapp); do not rename it.
- **Update check fails**: make sure the manifests referenced by `CCC_UPDATE_URL` / `CCC_MAC_UPDATE_URL` / `CCC_ANDROID_UPDATE_URL` are uploaded to the server's `updates/` directory.
- **`librustdesk.dll` missing on Windows**: run `cargo build --locked --features flutter,hwcodec --lib --release` first.

## Security Notes

- Remote session traffic is end-to-end encrypted by the RustDesk protocol; relay servers only forward encrypted traffic.
- The account service stores phone numbers, salted password hashes and device info. Set a strong `ADMIN_PASSWORD` and keep `ccc-server` and hbbs/hbbr admin ports bound to `127.0.0.1`.
- `ccc_config.json` is git-ignored and is only used when building official packages; source builds do not include the official server settings. Never commit the `id_ed25519` private key, `ADMIN_PASSWORD` or `RUSTDESK_ADMIN_TOKEN`; keep them on the server only.
- To report a security issue, please contact the maintainer privately (or open a GitHub issue without exploit details).

## Contributing

Issues and pull requests are welcome. Before contributing, please read:

- [`AGENTS.md`](AGENTS.md): coding style and change constraints for this repository
- [`docs/CONTRIBUTING.md`](docs/CONTRIBUTING.md): upstream contribution guide (also applies here)

When opening a PR, describe the scope of your change and make sure no private server address, key or account information is included.

## License & Credits

- Licensed under **AGPL-3.0** — see [`LICENCE`](LICENCE).
- Based on [RustDesk](https://github.com/rustdesk/rustdesk) 1.5.5 (AGPL-3.0). Thanks to RustDesk and its contributors.
- Built with Flutter, flutter_rust_bridge, tao, tray-icon and other open-source projects. Thanks to all upstream authors.
- Ccc Desk is not affiliated with the RustDesk project; RustDesk names and logos belong to their respective owners.

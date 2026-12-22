<p align="center">
  <img src="flutter/assets/icon.png" width="112" alt="Ccc Desk logo">
</p>

<h1 align="center">Ccc Desk</h1>

<p align="center">
  基于 RustDesk 内核的开源远程桌面客户端<br>
  重新设计的桌面 / 移动端界面 · 账号与设备同步 · 支持完全自建服务
</p>

<p align="center">
  <a href="https://desk.lccc1991.cn"><b>官方网站 / 下载：https://desk.lccc1991.cn</b></a><br>
  <a href="https://github.com/Lcccccc/cccDesk">GitHub 仓库</a> ·
  <a href="README.en.md">English</a> | <b>简体中文</b>
</p>

<p align="center">
  <a href="LICENCE"><img src="https://img.shields.io/badge/License-AGPL--3.0-blue.svg" alt="License: AGPL-3.0"></a>
  <a href="https://github.com/rustdesk/rustdesk"><img src="https://img.shields.io/badge/Base-RustDesk%201.5.5-orange.svg" alt="Based on RustDesk 1.5.5"></a>
  <img src="https://img.shields.io/badge/Platform-Windows%20%7C%20macOS%20%7C%20Android-success.svg" alt="Platform">
  <img src="https://img.shields.io/badge/Flutter-3.24.5-blue.svg" alt="Flutter">
</p>

> [!IMPORTANT]
> **Fork 说明**：Ccc Desk 是 [RustDesk](https://github.com/rustdesk/rustdesk) **1.5.5** 的衍生项目（fork），遵循 **AGPL-3.0** 协议。
> 远程桌面核心能力（连接、画面编解码、键鼠控制、剪贴板、文件传输、中继）全部来自 RustDesk 内核，未做修改；
> 本项目的改动集中在**前端界面、品牌资源、账号/设备业务逻辑、平台壳与 macOS 适配**。
> Ccc Desk 与 RustDesk 官方没有任何隶属或背书关系。

---

## 目录

- [功能特性](#功能特性)
- [界面截图](#界面截图)
- [与 RustDesk 的关系](#与-rustdesk-的关系)
- [系统架构](#系统架构)
- [项目结构](#项目结构)
- [客户端构建](#客户端构建)
- [配置自己的服务器](#配置自己的服务器)
- [服务端部署](#服务端部署)
- [使用文档](#使用文档)
- [自动更新](#自动更新)
- [常见问题](#常见问题)
- [安全说明](#安全说明)
- [参与贡献](#参与贡献)
- [开源协议与致谢](#开源协议与致谢)

---

## 功能特性

- **账号与设备同步**：手机号注册 / 登录；设备自动绑定到账号并实时显示在线状态；同账号设备一键发起连接，无需手动输入配对码。
- **本地模式**：不登录也可使用，输入对方 9 位设备 ID 和密码即可连接，适合局域网或临时协助。
- **远程会话控制中心**：
  - 画质预设与自定义精细度、帧率、分辨率
  - 适应窗口 / 原始比例、全屏
  - 剪贴板双向同步、文件传输窗口
  - 隐私屏、锁定远端、发送 Ctrl+Alt+Del（Windows 被控端）
  - 会话信息（FPS、码率、RTT、直连 / 中继状态）
- **安全设置**：连接确认方式（密码 / 本机点击 / 两者均可）、密码类型（临时 / 固定 / 两者均可）、永久密码、按功能开关（键鼠控制、剪贴板、文件传输、声音、隐私屏）。
- **网络设置**：自适应码率、允许直连 IP、TCP / UDP 打洞、IPv6 P2P。
- **自建服务器**：默认对接自建的 RustDesk ID / 中继服务器与 Ccc 账号服务，不依赖 RustDesk 公共服务器；服务器信息通过构建配置注入，不硬编码在源码中。
- **应用内更新**：Windows（`latest.yml`，静默安装）、macOS（`latest-mac.yml`，打开 dmg/zip）、Android（`android-latest.json`，应用内下载并调起安装）。
- **macOS 适配**：原生菜单栏图标、关闭窗口最小化到菜单栏、屏幕录制 / 辅助功能 / 输入监控 / 后台服务权限引导卡片、Apple Silicon（`screencapturekit`）构建支持。
- **Android 端**：全新的 UU 风格移动端界面，默认触控模式，支持单指拖动画面、长按左键选中拖动、双指轻触右键等手势。

## 界面截图

> 截图来自 Windows 客户端（v0.8.1），演示环境未配置任何真实服务器。

| 主界面 | 开始协助 |
| --- | --- |
| ![主界面](docs/images/desktop-main.png) | ![开始协助](docs/images/desktop-assist.png) |

| 设置 · 常规 | 设置 · 安全 |
| --- | --- |
| ![设置 · 常规](docs/images/desktop-settings.png) | ![设置 · 安全](docs/images/desktop-settings-security.png) |

## 与 RustDesk 的关系

Ccc Desk 是基于 RustDesk 1.5.5（上游提交 `15624fb`）的 fork，采用与上游一致的 **AGPL-3.0** 协议。

### 本项目修改的部分

- **Flutter 前端**
  - `flutter/lib/ccc/`：桌面端自定义 UI（主界面、设备列表、远程协助、设置、会话控制中心、账号/设备 API 客户端、更新检查）
  - `flutter/lib/uu/`：Android 端 UU 风格移动端 UI
  - `flutter/lib/main.dart`、`flutter/lib/common.dart` 等入口与品牌相关改动
- **账号与设备业务**：手机号账号体系、设备在线状态（WebSocket）、连接凭据同步、应用内更新（纯客户端实现，通过 HTTP / WebSocket 对接配套服务端）
- **配套服务端**：`server/` 目录（独立 Rust crate `ccc-server`）实现账号、设备在线状态、信令、管理后台与更新文件服务
- **平台壳与资源**
  - Windows runner 标题与图标、Android `MainActivity`（应用内 APK 安装）、macOS Runner（`Info.plist` / `MainMenu.xib` / 图标 / 权限说明 / 构建脚本）
  - 品牌图标与文案（`res/`、`flutter/assets/`）
- **Rust 内核唯一改动**：`src/core_main.rs` 中约 12 行 macOS 适配——未安装后台服务时由 GUI 拉起 `--tray` 托盘进程，避免隐藏主窗口后无法恢复。

### 未修改的部分

RustDesk 的核心能力保持上游原样：Rust 协议与信令、音视频编解码、屏幕采集、键鼠输入注入、剪贴板、文件传输、端口转发、终端、隐私屏、后台服务等（`src/` 除上述 12 行外、`libs/` 均与上游一致）。

### 为什么保留 `RustDesk.app` 包名

macOS 端应用包文件名保持 `RustDesk.app`（Finder 和菜单栏显示为 **Ccc Desk**）：Rust 内核按 `/Applications/RustDesk.app` 判断安装状态，并据此生成 launchd 服务与更新路径。重命名 `.app` 会影响后台服务与自动更新。

## 系统架构

```
┌──────────────────────── 客户端（本仓库）────────────────────────┐
│  Flutter UI（flutter/lib/ccc 桌面端 / flutter/lib/uu Android）  │
│        │ Flutter Rust Bridge (FFI)                              │
│        ▼                                                        │
│  RustDesk 1.5.5 内核（librustdesk）                             │
│  屏幕采集 · 编解码 · 输入注入 · 文件传输 · RustDesk 协议          │
└───────────────┬──────────────────────────────┬─────────────────┘
                │ wss:// 账号/信令 (443)        │ RustDesk 协议
                ▼                              ▼
        ┌───────────────┐             ┌─────────────────┐
        │   ccc-server  │◀── admin ──▶│ hbbs / hbbr     │
        │ 账号 / 设备 / │             │ ID 21116 (TCP/UDP)
        │ 在线状态 /    │             │ 中继 21127 (TCP)│
        │ 管理后台 /更新│             └─────────────────┘
        └───────────────┘
```

- **hbbs / hbbr**：RustDesk ID（打洞）与中继服务器，负责设备注册和建立端到端加密的数据通道。
- **ccc-server**：Ccc Desk 配套的账号/设备/信令服务（源码位于本仓库 `server/` 目录），提供手机号账号、设备列表与在线状态、管理后台和更新文件服务。
- 未部署 ccc-server 时，客户端仍可使用「暂不登录」的本地模式，通过设备 ID + 密码连接。

## 项目结构

```
flutter/lib/ccc/        桌面端 Ccc Desk UI（Windows / macOS）
  config.dart           构建时配置读取（dart-define）与默认值
  state.dart            账号、设备、本地信息状态管理
  api.dart              账号服务 HTTP / WebSocket 客户端
  update.dart           桌面端更新检查与安装
  screens/              主界面、全部设备、开始协助、设置
  session/              远程会话控制中心（CccRemoteToolbar）
  widgets/              通用组件与 macOS 权限引导
flutter/lib/uu/         Android 端 UU 风格 UI
flutter/windows/        Windows runner
flutter/macos/          macOS runner（含 macOS 适配）
flutter/android/        Android runner
src/                    RustDesk 1.5.5 内核（Rust）
libs/                   RustDesk 核心库（scrap、enigo、clipboard 等）
deploy/config/          客户端构建配置模板（ccc_config.example.json）
deploy/windows/         Windows Inno Setup 安装脚本
deploy/macos/           macOS 构建脚本与说明（build_macos.sh / README.md）
server/                 ccc-server：账号 / 设备 / 信令 / 更新服务端（独立 Rust crate）
  src/server/           HTTP API、WebSocket、TCP 中继、状态与数据存储、管理后台页面
  Dockerfile            服务端镜像构建
  docker-compose.yml    一键部署（ccc-server + Caddy）
docs/images/            README 截图
```

## 客户端构建

### 环境要求

| 平台 | 依赖 |
| --- | --- |
| 通用 | Git（含子模块）、Flutter **3.24.5**、Rust ≥ 1.81（`rustup`） |
| Windows | Visual Studio 2022（C++ 桌面开发）、Windows 10/11 SDK |
| macOS | Xcode、CocoaPods、`pkg-config`、`vcpkg`；**Apple Silicon 需 Flutter 3.44.9**（3.24.5 的 arm64 引擎有输入法崩溃问题） |
| Android | Android SDK / NDK（r25c+）、JDK 17、`cargo-ndk`、`vcpkg` |

### 1. 获取代码

```bash
git clone --recursive https://github.com/Lcccccc/cccDesk.git
cd cccDesk
```

已克隆但未拉取子模块时：

```bash
git submodule update --init --recursive
```

### 2. 生成 flutter-rust-bridge 文件

`flutter/lib/generated_bridge.dart`、`src/bridge_generated.rs`、`flutter/macos/Runner/bridge_generated.h` 等文件被 `.gitignore` 忽略，首次构建前需生成一次：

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

### 3. 服务器配置

**官网下载包**（<https://desk.lccc1991.cn>）在构建时已经注入了官方服务器配置（账号 / 信令地址、hbbs、hbbr、公钥与更新地址），安装后登录即可直接使用，无需手动填写服务器。

**从 GitHub 源码自行构建**时，仓库默认不包含官方服务器配置（`flutter/lib/ccc/config.dart` 中对应默认值为空，`ccc_config.json` 已加入 `.gitignore`）。可以：

- 不提供配置文件直接构建：客户端不内置任何服务器地址，在登录页手动填写信令服务器地址即可；
- 自建服务器：复制 `deploy/config/ccc_config.example.json` 为 `ccc_config.json`，填入自己的服务器信息后，使用 `--dart-define-from-file=../ccc_config.json` 构建（或直接使用 `--dart-define`）：

| 字段 | 说明 | 示例 |
| --- | --- | --- |
| `CCC_SIGNALING_URL` | 账号 / 设备 / 信令服务地址（WebSocket） | `wss://desk.example.com` |
| `CCC_ID_SERVER` | RustDesk hbbs 地址（`host:port`） | `203.0.113.10:21116` |
| `CCC_RELAY_SERVER` | RustDesk hbbr 地址（`host:port`） | `203.0.113.10:21127` |
| `CCC_SERVER_KEY` | hbbs 公钥（`id_ed25519.pub` 内容） | `AbCdEf...=` |
| `CCC_UPDATE_URL` | Windows 更新清单地址 | `https://desk.example.com/updates/latest.yml` |
| `CCC_MAC_UPDATE_URL` | macOS 更新清单地址 | `https://desk.example.com/updates/latest-mac.yml` |
| `CCC_ANDROID_UPDATE_URL` | Android 更新清单地址 | `https://desk.example.com/updates/android-latest.json` |

> 未配置 `CCC_SIGNALING_URL` 时，登录页服务器地址为空，可手动输入；配置后登录 / 注册页和后台请求都会默认使用该地址。

### 4. 构建 Windows 客户端

```powershell
# 构建 Rust 内核动态库（输出 target/release/librustdesk.dll）
cargo build --locked --features flutter,hwcodec --lib --release

# 可选：虚拟显示器支持
cd libs/virtual_display/dylib
cargo build --locked --release
cd ../../..

# 构建 Flutter 应用（CMake 会自动复制 librustdesk.dll）
cd flutter
flutter build windows --release --dart-define-from-file=../ccc_config.json
```

产物位于 `flutter/build/windows/x64/runner/Release/`。使用 `deploy/windows/CccDesk.iss` 可通过 Inno Setup 生成安装包（脚本期望 `dist/stage/` 下已放置 Release 输出及 VC 运行库 DLL）。

### 5. 构建 Android 客户端

```bash
# 1) 构建 Android 依赖（需设置 ANDROID_NDK_HOME、VCPKG_ROOT）
bash flutter/build_android_deps.sh arm64-v8a

# 2) 构建 Rust 内核（输出 target/aarch64-linux-android/release/librustdesk.so）
cargo install cargo-ndk
cd flutter
./ndk_arm64.sh
mkdir -p android/app/src/main/jniLibs/arm64-v8a
cp ../target/aarch64-linux-android/release/librustdesk.so android/app/src/main/jniLibs/arm64-v8a/
cp "$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/<host>/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" \
   android/app/src/main/jniLibs/arm64-v8a/

# 3) 构建 APK
flutter build apk --release --target-platform android-arm64 \
  --dart-define-from-file=../ccc_config.json
```

产物位于 `flutter/build/app/outputs/flutter-apk/app-release.apk`。

### 6. 构建 macOS 客户端

macOS 的依赖与补丁较多，请直接参考 [`deploy/macos/README.md`](deploy/macos/README.md)，核心步骤：

```bash
export VCPKG_ROOT=~/vcpkg
cp deploy/config/ccc_config.example.json ccc_config.json   # 填入自己的服务器信息
bash deploy/macos/build_macos.sh
```

产物为 `flutter/build/macos/Build/Products/Release/RustDesk.app`（Finder 显示为 **Ccc Desk**）以及 `dist/macos/` 下的 zip / dmg。

## 配置自己的服务器

客户端通过 `ccc_config.json` 在构建时注入以下配置（对应 Dart 的 `String.fromEnvironment`）：

- 账号 / 设备 / 信令：`CCC_SIGNALING_URL`
- RustDesk ID / 中继：`CCC_ID_SERVER`、`CCC_RELAY_SERVER`、`CCC_SERVER_KEY`
- 更新清单：`CCC_UPDATE_URL`、`CCC_MAC_UPDATE_URL`、`CCC_ANDROID_UPDATE_URL`

也可以不传配置文件，直接在构建命令中使用 `--dart-define`，例如：

```bash
flutter build windows --release \
  --dart-define=CCC_SIGNALING_URL=wss://desk.example.com \
  --dart-define=CCC_ID_SERVER=203.0.113.10:21116 \
  --dart-define=CCC_RELAY_SERVER=203.0.113.10:21127 \
  --dart-define=CCC_SERVER_KEY=YOUR_HBBS_PUBLIC_KEY
```

## 服务端部署

Ccc Desk 的完整自建部署包含两个部分：

1. **RustDesk ID / 中继服务（必需）**：`hbbs` + `hbbr`，可以直接使用开源的 [rustdesk-server](https://github.com/rustdesk/rustdesk-server)。
2. **Ccc 账号 / 信令服务（可选，完整账号体验）**：`ccc-server`，提供手机号账号、设备列表与在线状态、管理后台和更新文件服务。源码位于本仓库 [`server/`](server/) 目录，是一个独立的 Rust crate，详见 [`server/README.md`](server/README.md)。

### 端口规划

| 端口 | 协议 | 组件 | 用途 |
| --- | --- | --- | --- |
| 80 | TCP | 反向代理 | 申请 / 续期 TLS 证书 |
| 443 | TCP | 反向代理 → `ccc-server:8877` | 账号 API、WebSocket 信令、管理后台、更新文件 |
| 21116 | TCP + UDP | `hbbs` | RustDesk ID / 打洞 |
| 21127 | TCP | `hbbr` | RustDesk 中继（本项目使用 21127，避免与 21117 冲突） |
| 21117 | TCP | `ccc-server` | 旧版客户端 TCP 中继（新版 RustDesk 客户端不使用） |
| 21120 / 21121 | TCP | `hbbs` / `hbbr` 管理接口 | 仅监听 `127.0.0.1`，供 `ccc-server` 管理后台调用 |

### 1. 部署 hbbs / hbbr（RustDesk ID / 中继）

准备目录并启动 `hbbs`，首次启动会在数据目录生成密钥 `id_ed25519` / `id_ed25519.pub`：

```bash
mkdir -p data
# 先启动 hbbs 生成密钥（your-domain.example 替换为你的公网域名或 IP）
docker run --rm --network host -v "$PWD/data:/root" \
  rustdesk/rustdesk-server:latest hbbs -r your-domain.example:21127
# Ctrl+C 停止后读取公钥，填入 ccc_config.json 的 CCC_SERVER_KEY
cat data/id_ed25519.pub
```

推荐的 `docker-compose.yml`：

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

> 如果使用带管理接口的 `ccc-rustdesk-server` 增强版（可选），可为 `hbbs` / `hbbr` 增加环境变量
> `ADMIN_TOKEN=<随机长字符串>`、`ADMIN_PORT=21120`（hbbs）/ `21121`（hbbr）、`ADMIN_BIND=127.0.0.1`，
> 并在 `ccc-server` 中配置相同的 `RUSTDESK_ADMIN_TOKEN` 与管理接口地址，管理后台即可查看 / 管理 hbbs、hbbr 状态。

### 2. 部署 ccc-server（账号 / 设备 / 信令）

`ccc-server` 源码位于本仓库 `server/` 目录，是一个独立的 Rust 服务（`axum`，HTTP API + WebSocket），同时负责管理后台和更新文件分发。完整的接口与配置说明见 [`server/README.md`](server/README.md)。

环境变量：

| 变量 | 默认值 | 说明 |
| --- | --- | --- |
| `SIGNALING_HOST` | `0.0.0.0` | 监听地址（建议容器内 0.0.0.0，仅通过反向代理暴露） |
| `SIGNALING_PORT` | `8877` | HTTP API / WebSocket / 管理后台 / 更新文件端口 |
| `RELAY_PORT` | `21117` | 旧版客户端 TCP 中继端口 |
| `RELAY_PUBLIC_HOST` | 空 | 对外的中继主机名（填写你的域名） |
| `DATA_FILE` | `data/db.json` | 用户与设备数据库文件路径 |
| `UPDATES_DIR` | `updates` | 更新清单与安装包目录 |
| `ADMIN_PASSWORD` | 未设置时随机生成并打印到日志 | `/admin` 管理后台登录密码，**务必显式设置** |
| `RUSTDESK_HBBS_ADMIN` | 空 | hbbs 管理接口地址，例如 `http://127.0.0.1:21120`（可选） |
| `RUSTDESK_HBBR_ADMIN` | 空 | hbbr 管理接口地址，例如 `http://127.0.0.1:21121`（可选） |
| `RUSTDESK_ADMIN_TOKEN` | 空 | 与 hbbs / hbbr 的 `ADMIN_TOKEN` 保持一致（可选） |

Docker Compose 一键部署（`server/docker-compose.yml` 已包含 `ccc-server` 和自动申请证书的 `Caddy`）：

```bash
cd server
cp .env.example .env
# 编辑 .env：DOMAIN=your-domain.example、ADMIN_PASSWORD=<强密码>，以及可选的 hbbs/hbbr 管理接口
docker compose up -d --build
docker compose ps
docker compose logs -f signal
```

`./data` 挂载为 `/app/data`（用户与设备数据库 `db.json`），`./updates` 挂载为 `/app/updates`（更新清单与安装包，只读）。`signal` 的 8877 只绑定在 `127.0.0.1`，公网 HTTP / WebSocket 由 Caddy 在 443 暴露；`21117/TCP` 为旧版客户端中继端口。

不使用 Docker 时也可以直接构建运行：

```bash
cd server
ADMIN_PASSWORD=<强密码> \
SIGNALING_HOST=127.0.0.1 SIGNALING_PORT=8877 RELAY_PORT=21117 \
RELAY_PUBLIC_HOST=your-domain.example \
DATA_FILE=./data/db.json UPDATES_DIR=./updates \
cargo run --release
```

再按下一节用 Nginx / Caddy 把 `127.0.0.1:8877` 反代到 `https://your-domain.example`。

### 3. 反向代理与 TLS

公网只通过 443 暴露 `ccc-server`（Caddy 会自动申请 Let's Encrypt 证书并支持 WebSocket 升级）：

```caddyfile
your-domain.example {
    reverse_proxy 127.0.0.1:8877
}
```

Nginx 等价配置要点：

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

验证：

```bash
curl https://your-domain.example/health
# 期望返回：Ccc Desk signaling + relay service
curl -I https://your-domain.example/admin
# 期望返回 200
```

### 4. 更新文件服务

`/updates/*` 由 `ccc-server` 提供（支持 Range 断点续传），对应容器内 `UPDATES_DIR`（示例中为 `./updates`）。发布新版本时把清单与安装包上传到该目录即可，无需重启服务。清单格式见[自动更新](#自动更新)。

### 5. 客户端对接

1. 官网下载包已预配置官方服务器（`wss://desk.lccc1991.cn`、`175.178.149.91:21116` / `21127` 及对应公钥），安装后直接登录使用。
2. 自建部署时复制 `deploy/config/ccc_config.example.json` 为 `ccc_config.json`，填写 `CCC_SIGNALING_URL`、`CCC_ID_SERVER`、`CCC_RELAY_SERVER`、`CCC_SERVER_KEY` 后重新构建客户端（见[服务器配置](#3-服务器配置)）。
3. 自行构建且未提供配置时，可在登录页手动填写信令服务器地址。
4. 客户端自动连接 `hbbs` 注册 ID，账号在线状态通过配置的 `wss://` 地址同步。

## 使用文档

### 登录 / 注册

- 启动客户端后输入 11 位手机号和密码登录，或切换到「注册」创建账号。
- 登录后设备会自动绑定到账号并显示在线状态。
- 点击「暂不登录，使用本机模式」可跳过账号，直接用设备 ID + 密码连接。

### 主界面

- 左侧「我的设备」列出同账号设备，显示在线状态；点击即可进入设备详情并发起连接。
- 「本机设备」卡片展示本机 9 位设备 ID 和临时密码，支持复制 ID / 复制临时密码 / 刷新临时密码 / 刷新本机信息。
- 「全部设备」管理本机与同账号下的所有设备，可重命名、删除。
- 「开始协助」输入对方设备 ID 直接发起连接，客户端会自动尝试直连并在需要时回退中继。

### 被控端确认与密码

- 设置 → 安全 → 连接确认方式：`密码验证` / `本机点击确认` / `密码或点击均可`。
- 连接密码类型：`临时密码` / `固定密码` / `两者均可`；固定密码可在设置中修改。
- 「允许远端执行的操作」可分别开关键鼠控制、剪贴板同步、文件传输、声音传输、隐私屏。

### 远程会话控制中心

进入远程桌面后，顶部工具栏可展开控制中心：

- **画质**：质量预设、自定义精细度、帧率、分辨率
- **显示**：适应窗口 / 原始比例、全屏
- **操作**：隐私屏、锁定远端、发送 Ctrl+Alt+Del（仅 Windows 被控端显示）
- **剪贴板**：开启 / 关闭文本剪贴板同步
- **文件**：打开文件传输窗口
- **会话**：查看会话信息（FPS、码率、RTT、直连 / 中继）

### 设置

- **常规**：账号登录状态、本机设备信息、控制远端时保持本机常亮、多会话共享剪贴板
- **安全**：连接确认方式、密码类型与固定密码、允许远端执行的操作
- **网络**：自适应码率、允许直连 IP、TCP / UDP 打洞、IPv6 P2P
- **关于**：版本信息、检查更新、开源许可、自建服务器说明

### macOS 权限

首次启动后主界面顶部会出现「macOS 权限设置」卡片，按提示授权：

- **屏幕录制**：作为被控端捕获屏幕画面
- **辅助功能**：作为控制端模拟键鼠操作
- **输入监控**：作为控制端接收全局键盘输入（授权后建议重启应用）
- **后台服务**：开机自启与无人值守访问（应用需放在「应用程序」目录）

应用以菜单栏方式运行（不显示 Dock 图标），关闭主窗口会隐藏到菜单栏图标，点击菜单栏图标的「打开」可恢复窗口。

### Android 端

- 手机号登录 / 注册，设备列表、最近连接、收藏设备。
- 默认触控模式：单指拖动画面、长按左键选中拖动、双指轻触右键，可在远程工具栏切换鼠标模式。
- 「我的」页面可修改信令服务器、查看本机设备信息、检查更新并下载安装新版本。

## 自动更新

客户端在「设置 → 关于 → 检查更新」中读取对应平台的更新清单：

### Windows：`latest.yml`

```yaml
version: 0.8.2
path: CccDesk-Setup-0.8.2.exe
sha512: <base64 编码的 SHA-512>
size: 24138802
releaseDate: '2026-12-18T11:40:00.000000Z'
```

下载完成后静默执行安装程序（`/VERYSILENT`）。

### macOS：`latest-mac.yml`

```yaml
version: 0.8.2
path: CccDesk-0.8.2-macOS-arm64.dmg   # 也可以是 .zip / .pkg
sha512: <base64 编码的 SHA-512>
size: 12345678
```

下载完成后通过系统默认方式打开安装包（`.dmg` 自动挂载，将 Ccc Desk 拖入「应用程序」即可）。

### Android：`android-latest.json`

```json
{
  "version": "0.8.2",
  "versionCode": 2076,
  "url": "ccc-desk-0.8.2-android-arm64.apk",
  "size": 28771930,
  "sha256": "<hex 编码的 SHA-256>",
  "notes": "更新说明"
}
```

`url` 可以是完整 URL、以 `/` 开头的绝对路径或相对清单目录的文件名。客户端下载校验后调起系统安装器。

## 常见问题

- **登录提示“请填写信令服务器地址”**：客户端构建时未配置 `CCC_SIGNALING_URL`，在登录页填写你的 `wss://` 地址即可，或重新构建并传入配置。
- **一直显示“连接中”**：信令已通但数据通道未建立。检查 `hbbs` 的 `21116/TCP+UDP` 与 `hbbr` 的 `21127/TCP` 是否放行，`CCC_SERVER_KEY` 是否与 `hbbs` 的 `id_ed25519.pub` 一致。
- **macOS 被控端黑屏**：未授予「屏幕录制」权限，按界面顶部权限卡片授权后重启应用。
- **macOS 控制远端无反应**：未授予「辅助功能」或「输入监控」权限。
- **macOS 应用名为什么是 `RustDesk.app`**：见[为什么保留 RustDesk.app 包名](#为什么保留-rustdeskapp-包名)，请勿重命名。
- **更新检查失败**：确认 `CCC_UPDATE_URL` / `CCC_MAC_UPDATE_URL` / `CCC_ANDROID_UPDATE_URL` 指向的清单已上传到服务端 `updates/` 目录。
- **Windows 构建找不到 `librustdesk.dll`**：先执行 `cargo build --locked --features flutter,hwcodec --lib --release`。

## 安全说明

- 远程会话数据使用 RustDesk 协议的端到端加密，中继服务器只转发加密流量。
- 账号服务保存手机号、密码哈希（加盐）与设备信息；部署时请设置强 `ADMIN_PASSWORD`，并将 `ccc-server` 与 hbbs/hbbr 的管理端口限制在 `127.0.0.1`。
- `ccc_config.json` 已加入 `.gitignore`，不会提交到仓库；官网安装包在构建时注入官方服务器地址与 hbbs 公钥，仓库源码默认不包含这些配置。`id_ed25519` 私钥、`ADMIN_PASSWORD`、`RUSTDESK_ADMIN_TOKEN` 只保留在服务端，不要提交到仓库。
- 如果发现安全问题，请通过 GitHub Issues 或仓库主页提供的联系方式私下报告，不要在公开 Issue 中披露利用细节。

## 参与贡献

欢迎提交 Issue 和 Pull Request。参与前请阅读：

- [`AGENTS.md`](AGENTS.md)：本仓库的代码风格与修改约束
- [`docs/CONTRIBUTING.md`](docs/CONTRIBUTING.md)：上游贡献指南（同样适用）

提交 PR 时请说明修改范围，并确认未包含任何私有服务器地址、密钥或账号信息。

## 开源协议与致谢

- 本项目遵循 **AGPL-3.0** 协议，详见 [`LICENCE`](LICENCE)。
- 基于 [RustDesk](https://github.com/rustdesk/rustdesk) 1.5.5（AGPL-3.0）开发，感谢 RustDesk 及其贡献者。
- 使用 Flutter、flutter_rust_bridge、tao、tray-icon 等开源项目，感谢所有上游作者。
- Ccc Desk 与 RustDesk 官方无隶属关系，RustDesk 名称与标识归其各自权利人所有。

# Ccc Desk macOS 构建与运行

Ccc Desk 的 macOS 版本复用 RustDesk 1.5.5 内核 + 自定义 Flutter UI（`flutter/lib/ccc/`）。
macOS 适配已包含在源码里，按下面步骤在 Mac 上构建即可。

## 1. 前置条件

- macOS 12.3+（Apple Silicon）或 macOS 10.14+（Intel）
- Xcode（含命令行工具）与 CocoaPods：`brew install cocoapods pkg-config`
- Rust >= 1.81：`rustup toolchain install 1.81 && rustup override set 1.81`
- Flutter：
  - **Apple Silicon（arm64）**：Flutter **3.44.9**（3.24.5 的 macOS arm64 引擎有输入法崩溃问题）
  - **Intel（x86_64）**：Flutter **3.24.5**（与 `flutter/pubspec.lock` 一致）
  - 示例：`git clone --depth 1 -b 3.44.9 https://github.com/flutter/flutter.git ~/flutter-3.44.9`
    然后把 `~/flutter-3.44.9/bin` 放到 `PATH` 最前面
- vcpkg（编译 ffmpeg / libvpx / aom / libyuv / opus）：
  ```bash
  git clone https://github.com/microsoft/vcpkg ~/vcpkg
  ~/vcpkg/bootstrap-vcpkg.sh
  export VCPKG_ROOT=~/vcpkg
  ```
- 可选：`brew install create-dmg` 用于额外生成 `.dmg`

## 2. 一键构建

```bash
export VCPKG_ROOT=~/vcpkg          # 如果还没设置
cp deploy/config/ccc_config.example.json ccc_config.json   # 填入你自己的服务器信息（可跳过）
bash deploy/macos/build_macos.sh
```

`ccc_config.json` 位于仓库根目录且已加入 `.gitignore`（官网安装包构建时才会注入官方配置），脚本会自动通过
`--dart-define-from-file` 传给 Flutter；也可以用环境变量 `CCC_CONFIG_FILE=/path/to/ccc_config.json` 指定。
字段说明见根目录 `README.md` 的「配置自己的服务器」一节。不提供配置时，客户端以占位符/未配置状态构建，
可在登录页手动填写信令服务器地址。

脚本会：

1. 检查工具链与 Flutter/Rust 版本；
2. 安装 vcpkg 依赖（首次较慢）；
3. 缺少 flutter-rust-bridge 生成文件时调用 `flutter_rust_bridge_codegen`（见下文）；
4. 临时应用上游 CI 的 Flutter 兼容补丁（构建结束后自动还原工作区文件）；
5. `cargo build --release` 编译 Rust 内核（arm64 带 `screencapturekit`）；
6. `flutter build macos --release` 编译 Flutter 应用；
7. 把 `target/release/service` 放进 `RustDesk.app/Contents/MacOS/` 并做 ad-hoc 签名；
8. 输出 `dist/macos/CccDesk-<版本>-macOS-<架构>.zip`（有 `create-dmg` 时再生成 `.dmg`）。

产物在：

```
flutter/build/macos/Build/Products/Release/RustDesk.app
```

> 如果仓库是从 git 全新克隆的，`flutter/lib/generated_bridge.dart`、`src/bridge_generated.rs`
> 等文件被 `.gitignore` 忽略，需要先生成：
> ```bash
> cargo install cargo-expand --version 1.0.95 --locked
> cargo install flutter_rust_bridge_codegen --version 1.80.1 --features uuid --locked
> flutter_rust_bridge_codegen --rust-input ./src/flutter_ffi.rs \
>   --dart-output ./flutter/lib/generated_bridge.dart \
>   --c-output ./flutter/macos/Runner/bridge_generated.h
> ```
> 从 Windows 工作目录直接拷贝整个仓库到 Mac 则已包含这些文件，可跳过。

## 3. 运行

1. 把 `RustDesk.app` 拖进「应用程序」（Finder 中显示为 **Ccc Desk**）。
   - 应用包文件名保持 `RustDesk.app` 是刻意的：Rust 内核按 `/Applications/RustDesk.app` 判断安装状态、
     生成 launchd 服务与更新路径；请**不要重命名** `.app` 文件。
2. 首次打开如果被 Gatekeeper 拦截（ad-hoc 签名），在「系统设置 → 隐私与安全性」里点「仍要打开」，
   或执行 `xattr -dr com.apple.quarantine /Applications/RustDesk.app`。
3. 首次启动后主界面顶部会出现 **macOS 权限设置** 卡片，按提示授权：
   - **屏幕录制**：作为被控端捕获画面必需；
   - **辅助功能**：作为控制端模拟键鼠必需；
   - **输入监控**：作为控制端接收全局键盘输入必需（授权后建议重启应用）；
   - **后台服务**：开机自启与无人值守访问（应用需在「应用程序」目录）。
4. 应用以菜单栏方式运行（`LSUIElement=1`，不显示 Dock 图标），关闭主窗口会隐藏到菜单栏图标；
   点击菜单栏图标的「打开」可重新显示主窗口。

## 4. 自动更新

macOS 端读取更新清单（`CCC_MAC_UPDATE_URL`，通常为）：

```
https://<你的域名>/updates/latest-mac.yml
```

格式与 Windows 的 `latest.yml` 相同：

```yaml
version: 0.8.2
path: CccDesk-0.8.2-macOS-arm64.dmg   # 也可以是 .zip / .pkg
sha512: <base64 sha512>
size: 12345678
```

把清单和安装包上传到服务端 `updates/` 目录后，客户端「设置 → 关于 → 检查更新」即可发现并下载，
下载完成后会用系统默认方式打开安装包（`.dmg` 会挂载，拖动 Ccc Desk 到「应用程序」即可）。

## 5. 常见问题

- **`vcpkg install` 失败**：确认 `VCPKG_ROOT` 指向 vcpkg 根目录，并已执行 `bootstrap-vcpkg.sh`。
- **aom/libvpx 编译报 NASM 错误**：脚本会自动下载 NASM 2.16.03 到 `.tools/`；若手动构建请确保使用 2.16.x。
- **Apple Silicon 上登录框输入崩溃**：说明用的是 Flutter 3.24.5，请换用 3.44.9（脚本会检查）。
- **控制远端无反应**：检查「系统设置 → 隐私与安全性 → 辅助功能 / 输入监控」是否已勾选本应用。
- **被控端黑屏**：检查「屏幕录制」权限；授权后需重启应用。
- **需要分发给其他 Mac**：当前脚本为 ad-hoc 签名，仅适合本机/可信设备使用；对外分发需使用
  Apple Developer ID 签名并公证（参考 `.github/workflows/flutter-build.yml` 的 Codesign 步骤）。

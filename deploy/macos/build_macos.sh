#!/usr/bin/env bash
# Build Ccc Desk (Flutter UI + RustDesk 1.5.5 core) for macOS.
#
# Usage:
#   bash deploy/macos/build_macos.sh
#
# Output:
#   flutter/build/macos/Build/Products/Release/RustDesk.app
#   dist/macos/CccDesk-<version>-macOS-<arch>.zip   (and .dmg if create-dmg is installed)
#
# Notes:
#   - Apple Silicon (arm64) requires Flutter 3.44.9; 3.24.5's macOS arm64 engine
#     crashes in text input. The script applies the same source patches as CI.
#   - Intel (x86_64) requires Flutter 3.24.5, matching flutter/pubspec.lock.
#   - The bundle is named RustDesk.app on purpose: the Rust core resolves
#     /Applications/RustDesk.app, launchd labels and update paths from the app
#     name. Finder and the menu bar show "Ccc Desk" via CFBundleDisplayName.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

log() { printf '\n==> %s\n' "$*"; }
die() { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

# BSD sed (macOS) and GNU sed disagree on -i, and the Flutter 3.44 branch puts
# GNU sed on PATH for the upstream patch script.
sed_inplace() {
  if sed --version >/dev/null 2>&1; then
    sed -i "$@"
  else
    sed -i '' "$@"
  fi
}

[ "$(uname -s)" = "Darwin" ] || die "此脚本只能在 macOS 上运行"

ARCH="$(uname -m)"
case "$ARCH" in
  arm64)
    TRIPLET="arm64-osx"
    DEPLOY_TARGET="12.3"
    NEED_FLUTTER_344=1
    EXPECT_FLUTTER="3.44.9"
    ;;
  x86_64)
    TRIPLET="x64-osx"
    DEPLOY_TARGET="10.14"
    NEED_FLUTTER_344=0
    EXPECT_FLUTTER="3.24.5"
    ;;
  *)
    die "不支持的架构: $ARCH"
    ;;
esac

# ---------------------------------------------------------------- tools ----
command -v xcodebuild >/dev/null 2>&1 \
  || die "未找到 Xcode：请安装 Xcode 并执行 sudo xcode-select -s /Applications/Xcode.app/Contents/Developer"
command -v flutter >/dev/null 2>&1 \
  || die "未找到 flutter：请把 Flutter SDK 的 bin 目录加入 PATH"
command -v pod >/dev/null 2>&1 \
  || die "未找到 CocoaPods：请执行 brew install cocoapods"
command -v cargo >/dev/null 2>&1 \
  || die "未找到 cargo：请先安装 Rust 工具链（https://rustup.rs）"
command -v pkg-config >/dev/null 2>&1 \
  || die "未找到 pkg-config：请执行 brew install pkg-config"

RUSTC_VER="$(rustc --version | awk '{print $2}')"
RUSTC_MAJOR="$(echo "$RUSTC_VER" | cut -d. -f1)"
RUSTC_MINOR="$(echo "$RUSTC_VER" | cut -d. -f2)"
if [ "$RUSTC_MAJOR" -eq 1 ] && [ "$RUSTC_MINOR" -lt 81 ]; then
  die "macOS 构建需要 Rust >= 1.81（当前 $RUSTC_VER），请执行：
  rustup toolchain install 1.81
  rustup override set 1.81"
fi

FLUTTER_VER="$(flutter --version 2>/dev/null | head -n 1 | awk '{print $2}')"
log "架构 $ARCH / Flutter $FLUTTER_VER / Rust $RUSTC_VER"
if [ "$FLUTTER_VER" != "$EXPECT_FLUTTER" ]; then
  if [ "$ARCH" = "arm64" ]; then
    die "Apple Silicon 需要 Flutter $EXPECT_FLUTTER（3.24.5 的 macOS arm64 引擎有输入法崩溃问题），当前为 $FLUTTER_VER。
安装方式示例：
  git clone --depth 1 -b $EXPECT_FLUTTER https://github.com/flutter/flutter.git ~/flutter-$EXPECT_FLUTTER
  export PATH=\"\$HOME/flutter-$EXPECT_FLUTTER/bin:\$PATH\""
  else
    die "Intel Mac 需要 Flutter $EXPECT_FLUTTER，当前为 $FLUTTER_VER。
安装方式示例：
  git clone --depth 1 -b $EXPECT_FLUTTER https://github.com/flutter/flutter.git ~/flutter-$EXPECT_FLUTTER
  export PATH=\"\$HOME/flutter-$EXPECT_FLUTTER/bin:\$PATH\""
  fi
fi

# ---------------------------------------------------------------- vcpkg ----
if [ -z "${VCPKG_ROOT:-}" ]; then
  if command -v brew >/dev/null 2>&1 && brew --prefix vcpkg >/dev/null 2>&1; then
    VCPKG_ROOT="$(brew --prefix vcpkg)"
  elif [ -d "$HOME/vcpkg" ]; then
    VCPKG_ROOT="$HOME/vcpkg"
  else
    die "未找到 vcpkg。请执行：
  git clone https://github.com/microsoft/vcpkg ~/vcpkg
  ~/vcpkg/bootstrap-vcpkg.sh
  export VCPKG_ROOT=~/vcpkg"
  fi
fi
export VCPKG_ROOT
[ -x "$VCPKG_ROOT/vcpkg" ] || die "VCPKG_ROOT=$VCPKG_ROOT 下没有 vcpkg 可执行文件"

if [ ! -d "$VCPKG_ROOT/installed/$TRIPLET/lib" ]; then
  log "安装 vcpkg 依赖（$TRIPLET），首次构建耗时较长"
  "$VCPKG_ROOT/vcpkg" install --triplet "$TRIPLET" --x-install-root="$VCPKG_ROOT/installed"
fi

# --------------------------------------------------------- nasm 2.16.x ----
# vcpkg 的 aom/libvpx 需要 NASM 2.x；Homebrew 的 nasm 3.x 与之不兼容。
if ! command -v nasm >/dev/null 2>&1 || nasm -v 2>/dev/null | grep -q "version 3"; then
  NASM_DIR="$ROOT/.tools/nasm-2.16.03"
  if [ ! -x "$NASM_DIR/nasm" ]; then
    log "下载 NASM 2.16.03"
    mkdir -p "$ROOT/.tools"
    curl -fsSL -o "$ROOT/.tools/nasm.zip" \
      https://www.nasm.us/pub/nasm/releasebuilds/2.16.03/macosx/nasm-2.16.03-macosx.zip
    echo "0d29bcd8a5fc617333f4549c7c1f93d1866a4a0915c40359e0a8585bb1a5aa75  $ROOT/.tools/nasm.zip" \
      | shasum -a 256 -c -
    unzip -q -o "$ROOT/.tools/nasm.zip" -d "$ROOT/.tools"
    rm -f "$ROOT/.tools/nasm.zip"
  fi
  export PATH="$NASM_DIR:$PATH"
fi

# ------------------------------------------- flutter-rust-bridge files ----
if [ ! -f flutter/lib/generated_bridge.dart ] \
  || [ ! -f src/bridge_generated.rs ] \
  || [ ! -f flutter/macos/Runner/bridge_generated.h ]; then
  if command -v flutter_rust_bridge_codegen >/dev/null 2>&1; then
    log "生成 flutter-rust-bridge 代码"
    flutter_rust_bridge_codegen \
      --rust-input ./src/flutter_ffi.rs \
      --dart-output ./flutter/lib/generated_bridge.dart \
      --c-output ./flutter/macos/Runner/bridge_generated.h
  else
    die "缺少 flutter-rust-bridge 生成文件。请先安装并运行代码生成：
  cargo install cargo-expand --version 1.0.95 --locked
  cargo install flutter_rust_bridge_codegen --version 1.80.1 --features uuid --locked
  flutter_rust_bridge_codegen --rust-input ./src/flutter_ffi.rs --dart-output ./flutter/lib/generated_bridge.dart --c-output ./flutter/macos/Runner/bridge_generated.h"
  fi
fi

# ------------------------------------- backup files patched temporarily ----
FLUTTER_ROOT="$(cd "$(dirname "$(command -v flutter)")/.." && pwd)"
BACKUP_DIR="$(mktemp -d)"
SPM_WAS_DISABLED=0
cleanup() {
  set +e
  [ -f "$BACKUP_DIR/common.dart" ] && cp "$BACKUP_DIR/common.dart" "$ROOT/flutter/lib/common.dart"
  [ -f "$BACKUP_DIR/pubspec.yaml" ] && cp "$BACKUP_DIR/pubspec.yaml" "$ROOT/flutter/pubspec.yaml"
  [ -f "$BACKUP_DIR/pubspec.lock" ] && cp "$BACKUP_DIR/pubspec.lock" "$ROOT/flutter/pubspec.lock"
  [ -f "$BACKUP_DIR/dialog.dart" ] && cp "$BACKUP_DIR/dialog.dart" "$ROOT/flutter/lib/common/widgets/dialog.dart"
  [ -f "$BACKUP_DIR/connection_page.dart" ] && cp "$BACKUP_DIR/connection_page.dart" "$ROOT/flutter/lib/desktop/pages/connection_page.dart"
  [ -f "$BACKUP_DIR/Podfile" ] && cp "$BACKUP_DIR/Podfile" "$ROOT/flutter/macos/Podfile"
  [ -f "$BACKUP_DIR/project.pbxproj" ] && cp "$BACKUP_DIR/project.pbxproj" "$ROOT/flutter/macos/Runner.xcodeproj/project.pbxproj"
  [ -f "$BACKUP_DIR/generated_bridge.freezed.dart" ] && cp "$BACKUP_DIR/generated_bridge.freezed.dart" "$ROOT/flutter/lib/generated_bridge.freezed.dart"
  [ -f "$BACKUP_DIR/binding.dart" ] && cp "$BACKUP_DIR/binding.dart" "$FLUTTER_ROOT/packages/flutter/lib/src/scheduler/binding.dart"
  [ -f "$BACKUP_DIR/dropdown_menu.dart" ] && cp "$BACKUP_DIR/dropdown_menu.dart" "$FLUTTER_ROOT/packages/flutter/lib/src/material/dropdown_menu.dart"
  if [ "${NEED_FLUTTER_344:-0}" = "1" ] && [ "$SPM_WAS_DISABLED" = "0" ]; then
    flutter config --enable-swift-package-manager >/dev/null 2>&1 || true
  fi
  rm -rf "$BACKUP_DIR"
}
trap cleanup EXIT

cp flutter/lib/common.dart "$BACKUP_DIR/common.dart"
cp flutter/pubspec.yaml "$BACKUP_DIR/pubspec.yaml"
cp flutter/pubspec.lock "$BACKUP_DIR/pubspec.lock"
cp flutter/lib/common/widgets/dialog.dart "$BACKUP_DIR/dialog.dart"
cp flutter/lib/desktop/pages/connection_page.dart "$BACKUP_DIR/connection_page.dart"
cp flutter/macos/Podfile "$BACKUP_DIR/Podfile"
cp flutter/macos/Runner.xcodeproj/project.pbxproj "$BACKUP_DIR/project.pbxproj"
if [ -f flutter/lib/generated_bridge.freezed.dart ]; then
  cp flutter/lib/generated_bridge.freezed.dart "$BACKUP_DIR/generated_bridge.freezed.dart"
fi
BINDING_FILE="$FLUTTER_ROOT/packages/flutter/lib/src/scheduler/binding.dart"
DROPDOWN_FILE="$FLUTTER_ROOT/packages/flutter/lib/src/material/dropdown_menu.dart"
[ -f "$BINDING_FILE" ] && cp "$BINDING_FILE" "$BACKUP_DIR/binding.dart"
[ -f "$DROPDOWN_FILE" ] && cp "$DROPDOWN_FILE" "$BACKUP_DIR/dropdown_menu.dart"

# -------------------------------------------------- Flutter SDK patches ----
# Workaround for flutter/flutter#133533, same as upstream CI.
if [ -f "$BINDING_FILE" ] \
  && grep -qE '^[[:space:]]*_setFramesEnabledState\(false\);' "$BINDING_FILE"; then
  log "应用 Flutter binding.dart 变通补丁"
  sed_inplace 's/_setFramesEnabledState(false);/\/\/_setFramesEnabledState(false);/g' "$BINDING_FILE"
fi

if [ "$NEED_FLUTTER_344" = "0" ]; then
  if [ -f "$DROPDOWN_FILE" ] && ! grep -q '_enableFilter = false;' "$DROPDOWN_FILE"; then
    log "应用 Flutter DropdownMenu 补丁"
    (cd "$FLUTTER_ROOT" \
      && git apply "$ROOT/.github/patches/flutter_3.24.4_dropdown_menu_enableFilter.diff")
  fi
else
  if flutter config --list 2>/dev/null | grep -i 'enable-swift-package-manager' | grep -qi 'false'; then
    SPM_WAS_DISABLED=1
  fi
  flutter config --no-enable-swift-package-manager >/dev/null 2>&1 || true
  if ! command -v gsed >/dev/null 2>&1; then
    if command -v brew >/dev/null 2>&1 && brew --prefix gnu-sed >/dev/null 2>&1; then
      export PATH="$(brew --prefix gnu-sed)/libexec/gnubin:$PATH"
    else
      die "应用 Flutter 3.44 适配补丁需要 GNU sed，请执行：brew install gnu-sed"
    fi
  fi
  log "应用 Flutter 3.44 源码补丁"
  bash .github/patches/apply_flutter_3.44_source_patches.sh
  sed_inplace "s/platform :osx, '.*'/platform :osx, '${DEPLOY_TARGET}'/" flutter/macos/Podfile
  sed_inplace "s/MACOSX_DEPLOYMENT_TARGET = [0-9]*\.[0-9]*;/MACOSX_DEPLOYMENT_TARGET = ${DEPLOY_TARGET};/" \
    flutter/macos/Runner.xcodeproj/project.pbxproj
fi

# ------------------------------------------------------------- compile ----
FEATURES="flutter,hwcodec,unix-file-copy-paste"
if [ "$NEED_FLUTTER_344" = "1" ]; then
  FEATURES="$FEATURES,screencapturekit"
fi

log "编译 Rust 核心（features: $FEATURES）"
MACOSX_DEPLOYMENT_TARGET="$DEPLOY_TARGET" \
  cargo build --locked --features "$FEATURES" --release
cp target/release/liblibrustdesk.dylib target/release/librustdesk.dylib

log "编译 Flutter macOS 应用"
DART_DEFINE_FILE=""
if [ -n "${CCC_CONFIG_FILE:-}" ]; then
  [ -f "$CCC_CONFIG_FILE" ] || die "CCC_CONFIG_FILE 不存在：$CCC_CONFIG_FILE"
  DART_DEFINE_FILE="$CCC_CONFIG_FILE"
elif [ -f "$ROOT/ccc_config.json" ]; then
  DART_DEFINE_FILE="$ROOT/ccc_config.json"
fi
(
  cd flutter
  flutter pub get --enforce-lockfile
  if [ "$NEED_FLUTTER_344" = "1" ] || [ ! -f lib/generated_bridge.freezed.dart ]; then
    log "生成 freezed 桥接代码"
    dart run build_runner build --delete-conflicting-outputs
  fi
  if [ -n "$DART_DEFINE_FILE" ]; then
    log "使用配置文件：$DART_DEFINE_FILE"
    FLUTTER_XCODE_ARCHS="$ARCH" \
    FLUTTER_XCODE_ONLY_ACTIVE_ARCH=YES \
    FLUTTER_XCODE_MACOSX_DEPLOYMENT_TARGET="$DEPLOY_TARGET" \
      flutter build macos --release --dart-define-from-file="$DART_DEFINE_FILE"
  else
    FLUTTER_XCODE_ARCHS="$ARCH" \
    FLUTTER_XCODE_ONLY_ACTIVE_ARCH=YES \
    FLUTTER_XCODE_MACOSX_DEPLOYMENT_TARGET="$DEPLOY_TARGET" \
      flutter build macos --release
  fi
)

APP="$ROOT/flutter/build/macos/Build/Products/Release/RustDesk.app"
[ -d "$APP" ] || die "未找到构建产物：$APP"
cp -f target/release/service "$APP/Contents/MacOS/service"

log "ad-hoc 签名（本机运行）"
codesign --force --sign - "$APP/Contents/MacOS/service"
codesign --force --deep --sign - "$APP"

VERSION="$(grep -m1 '^version:' flutter/pubspec.yaml | awk '{print $2}' | cut -d+ -f1)"
OUT_DIR="$ROOT/dist/macos"
mkdir -p "$OUT_DIR"
ZIP="$OUT_DIR/CccDesk-${VERSION}-macOS-${ARCH}.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

log "构建完成"
echo "应用：$APP"
echo "压缩包：$ZIP"
if command -v create-dmg >/dev/null 2>&1; then
  DMG="$OUT_DIR/CccDesk-${VERSION}-macOS-${ARCH}.dmg"
  rm -f "$DMG"
  if create-dmg --volname "Ccc Desk" --icon "RustDesk.app" 200 190 \
    --hide-extension "RustDesk.app" --window-size 800 400 \
    --app-drop-link 600 185 "$DMG" "$APP" >/dev/null 2>&1; then
    echo "DMG：$DMG"
  else
    echo "（create-dmg 生成失败，已跳过，使用 zip 即可）"
  fi
fi

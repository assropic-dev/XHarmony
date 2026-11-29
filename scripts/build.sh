#!/usr/bin/env bash
set -euo pipefail

project_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
studio_dir='/Applications/DevEco-Studio.app/Contents'
export DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-$studio_dir/sdk}"
native_sdk="$DEVECO_SDK_HOME/default/openharmony/native"
llvm_bin="$native_sdk/llvm/bin"
sysroot="$native_sdk/sysroot"

if [[ -d "$studio_dir/tools" ]]; then
  export PATH="$PATH:$studio_dir/tools/ohpm/bin:$studio_dir/tools/hvigor/bin"
fi
for tool in go ohpm hvigorw; do
  if ! command -v "$tool" >/dev/null; then
    printf 'Missing tool: %s. See README.md for setup.\n' "$tool" >&2
    exit 1
  fi
done
if [[ ! -x "$llvm_bin/clang" || ! -x "$llvm_bin/llvm-ar" || ! -d "$sysroot/usr/lib/aarch64-linux-ohos" ]]; then
  printf 'HarmonyOS native SDK not found under %s. Set DEVECO_SDK_HOME.\n' "$DEVECO_SDK_HOME" >&2
  exit 1
fi

stage=$(mktemp -d "${TMPDIR:-/tmp}/xharmony-native.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT

cd "$project_dir/native_mihomo"
# Go builds with its Android tags. The NDK compiles and links for HarmonyOS.
"$llvm_bin/clang" --target=aarch64-linux-ohos --sysroot="$sysroot" \
  -c shim/lib/log_stub.c -o "$stage/log_stub.o"
"$llvm_bin/llvm-ar" rcs "$stage/liblog.a" "$stage/log_stub.o"
GOOS=android GOARCH=arm64 GOARM64=v8.0 CGO_ENABLED=1 \
  CC="\"$llvm_bin/clang\" --target=aarch64-linux-ohos \"--sysroot=$sysroot\"" \
  CGO_CFLAGS="\"-I$PWD/shim\"" \
  CGO_LDFLAGS="\"-L$stage\" \"-L$sysroot/usr/lib/aarch64-linux-ohos\" -lace_napi.z -lhilog_ndk.z" \
  go build -trimpath -tags=netgo -buildmode=c-shared -ldflags='-s -w' -o "$stage/libxproxycore.so" .
install -d "$project_dir/entry/libs/arm64-v8a"
install -m 644 "$stage/libxproxycore.so" "$project_dir/entry/libs/arm64-v8a/libxproxycore.so"

cd "$project_dir"
ohpm install --all
hvigorw assembleHap --mode module -p product=default -p buildMode=debug --no-daemon
printf '\nUnsigned HAP: %s\n' "$project_dir/entry/build/default/outputs/default/entry-default-unsigned.hap"

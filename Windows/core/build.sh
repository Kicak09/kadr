#!/bin/bash
# Builds the shared Swift code of Kadr as WebAssembly.
# Windows/core/build.sh <root with Swift 6.1> <folder of the SDK swift-wasm-6.1-RELEASE (wasm32-unknown-wasi)> <kadr.wasm> [check]
# Both versions have to be the same, otherwise the compiler refuses the library. The root is entered with chroot when it is not "/".
set -euo pipefail
root=${1%/}; sdk=$2; out=$3; mode=${4:-build}; here=$(cd "$(dirname "$0")" && pwd)
work=$root/kadr-build; mkdir -p "$work/s" "$work/host"
python3 "$here/collect.py" "$work/s"
cp -r "$here"/host/. "$work/host/"; cp "$here/../../Kadr/Engine/Metal/Shaders/ShaderTypes.h" "$work/host/"
if [ -n "$root" ]; then
  mkdir -p "$root/sdk"; mountpoint -q "$root/sdk" || mount --bind "$sdk" "$root/sdk"
  mountpoint -q "$root/proc" || mount -t proc proc "$root/proc"; mountpoint -q "$root/dev" || mount --bind /dev "$root/dev"
  sdk=/sdk
fi
# Every function of the window has to leave the file.
exports=$(cat "$here"/*.swift | grep -o '@_cdecl("[a-z_]*")' | sed 's/.*"\(.*\)".*/-Xlinker --export=\1/' | sort -u | tr '\n' ' ')
cat > "$work/make.sh" <<M
set -euo pipefail
cd /kadr-build; X=$sdk/swift.xctoolchain/usr/lib/swift_static
flags="-target wasm32-unknown-wasi -sdk $sdk/WASI.sdk -resource-dir \$X -swift-version 5 -parse-as-library -module-name Kadr -I host -suppress-warnings -diagnostic-style=llvm"
if [ $mode = check ]; then exec swiftc \$flags -wmo -typecheck s/*.swift; fi
# The runtime of the compiler for this target comes with the SDK.
lib=/usr/lib/clang/17/lib/wasm32-unknown-wasi; mkdir -p \$lib
[ -f \$lib/libclang_rt.builtins.a ] || cp "\$(find $sdk/ -name 'libclang_rt.builtins-wasm32.a' | head -1)" \$lib/libclang_rt.builtins.a
for file in queue clock; do clang --target=wasm32-unknown-wasi --sysroot=$sdk/WASI.sdk -O2 -I host -c host/\$file.c -o \$file.o; done
swiftc \$flags -static-stdlib -wmo ${KADR_OPT:--O} -Xclang-linker -mexec-model=reactor $exports \
  -Xlinker -z -Xlinker stack-size=8388608 -o kadr.wasm s/*.swift queue.o clock.o
M
if [ -n "$root" ]; then chroot "$root" bash /kadr-build/make.sh; else bash "$work/make.sh"; fi
[ "$mode" = check ] || cp "$work/kadr.wasm" "$out"

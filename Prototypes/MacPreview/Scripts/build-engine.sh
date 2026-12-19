#!/bin/bash
# Build only the MIT licensed llama.cpp core, with local CPU kernels. No server, downloader, loadable plugins, global tool installation or model files.
set -euo pipefail
# shellcheck source=jobs.sh
source "$(dirname "$0")/jobs.sh"
root="${1:?Pass path to the pinned llama.cpp checkout}"
out="${2:?Pass build directory}"
revision="5dc06f60e3f02e04ff3a571343f91a11529229d3"
test "$(git -C "$root" rev-parse HEAD)" = "$revision"
git -C "$root" diff --quiet HEAD -- src ggml cmake include common vendor CMakeLists.txt
test -z "$(git -C "$root" ls-files --others --exclude-standard -- src ggml cmake include common vendor)"
test -f "$root/include/llama.h" && test -f "$root/ggml/include/ggml.h"
cmake_exec=(cmake)
if ! command -v cmake >/dev/null; then
 echo "Install CMake 3.31.6 for the pinned native runtime. See LOCAL_AI.md." >&2
 exit 69
fi
mkdir -p "$out"
for target in arm64 x86_64; do
 archflags=()
 if [[ "$target" == "x86_64" ]]; then
   archflags=(-DCMAKE_APPLE_SILICON_PROCESSOR=x86_64 -DCMAKE_SYSTEM_NAME=Darwin -DCMAKE_SYSTEM_PROCESSOR=x86_64 -DGGML_AVX=OFF -DGGML_AVX2=OFF -DGGML_FMA=OFF -DGGML_F16C=OFF)
 else
   archflags=(-DCMAKE_APPLE_SILICON_PROCESSOR=arm64 -DCMAKE_SYSTEM_NAME=Darwin -DCMAKE_SYSTEM_PROCESSOR=arm64)
 fi
 "${cmake_exec[@]}" -S "$root" -B "$out/$target" -DCMAKE_OSX_ARCHITECTURES="$target" -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 \
   -DCMAKE_BUILD_TYPE=Release -DCMAKE_EXPORT_COMPILE_COMMANDS=ON -DBUILD_SHARED_LIBS=OFF -DFETCHCONTENT_FULLY_DISCONNECTED=ON \
   -DLLAMA_BUILD_COMMON=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_TOOLS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_SERVER=OFF \
   -DLLAMA_BUILD_APP=OFF -DLLAMA_BUILD_UI=OFF -DLLAMA_CONNECT=OFF -DLLAMA_OPENSSL=OFF -DLLAMA_SUBPROCESS=OFF -DLLAMA_USE_PREBUILT_UI=OFF \
   -DGGML_BACKEND_DL=OFF -DGGML_CPU=ON -DGGML_NATIVE=OFF -DGGML_ACCELERATE=ON -DGGML_METAL=OFF -DGGML_BLAS=OFF -DGGML_OPENMP=OFF -DGGML_CCACHE=OFF \
   "${archflags[@]}"
 nice -n 12 "${cmake_exec[@]}" --build "$out/$target" --target llama --parallel "$jobs"
 for f in "$out/$target/src/libllama.a" "$out/$target/ggml/src/"*.a; do lipo "$f" -verify_arch "$target"; done
done
mkdir -p "$out/include"
cp "$root/include/llama.h" "$root/ggml/include/"*.h "$out/include/"
for target in arm64 x86_64; do
 dir="$out/$target"
 /usr/bin/libtool -static -o "$dir/libAgentHubCompute.a" "$dir/src/libllama.a" \
   "$dir/ggml/src/libggml.a" "$dir/ggml/src/libggml-cpu.a" "$dir/ggml/src/libggml-base.a"
done
lipo -create "$out/arm64/libAgentHubCompute.a" "$out/x86_64/libAgentHubCompute.a" -output "$out/libAgentHubCompute.a"
for target in arm64 x86_64; do lipo "$out/libAgentHubCompute.a" -verify_arch "$target"; done
echo "$revision" > "$out/pinned-revision"
echo "The model runtime is ready in $out"

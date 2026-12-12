#! /usr/bin/env bash
#
# install-emscripten-tools.sh -- make the Emscripten install look like a
# mulle cross-compilation toolchain root for the wasm32 platform.
#
# mulle-platform (used by `mulle-test` and `mulle-make`) looks for cross
# compilers as
#
#    ${MULLE_CRAFT_CROSS_COMPILER_ROOT__<PLATFORM>}/bin/<triplet>-<tool>
#
# where <triplet> comes from the toolchain file name
# (toolchain--linux-wasm32--wasm32-unknown-unknown--mulle-clang.cmake).
#
# Emscripten only ships emcc/em++, so create the missing names as symlinks to
# mulle-clang-wasm32. Run this once after installing emsdk:
#
#    cmake/wasm/install-emscripten-tools.sh
#
# then
#
#    mulle-sde platform add wasm32
#    mulle-sde platform set wasm32 root "${EMSCRIPTEN_ROOT}"
#
# Environment:
#   EMSCRIPTEN_ROOT : Emscripten root. Defaults to /opt/emsdk/upstream/emscripten

set -e

EMSCRIPTEN_ROOT="${EMSCRIPTEN_ROOT:-/opt/emsdk/upstream/emscripten}"
TRIPLET='wasm32-unknown-unknown'

if [ ! -d "${EMSCRIPTEN_ROOT}" ]
then
   echo "error: \"${EMSCRIPTEN_ROOT}\" does not exist (install emsdk first)" >&2
   exit 1
fi

here="$(cd "$(dirname "$0")" && pwd)"
wrapper="${here}/mulle-clang-wasm32"

[ -x "${wrapper}" ] || chmod +x "${wrapper}"

bindir="${EMSCRIPTEN_ROOT}/bin"
mkdir -p "${bindir}"

for tool in clang clang++ mulle-clang mulle-clang++
do
   ln -sf "${wrapper}" "${bindir}/${TRIPLET}-${tool}"
   echo "installed ${bindir}/${TRIPLET}-${tool}"
done

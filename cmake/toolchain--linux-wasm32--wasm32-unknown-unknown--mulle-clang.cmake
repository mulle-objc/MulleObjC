# Toolchain file for cross-compiling to wasm32 (Emscripten JS host)
#
# Used by: mulle-sde platform add wasm32
#
# Expects the Emscripten root in MULLE_CROSS_COMPILER_ROOT (set via
# `mulle-sde platform set wasm32 root /opt/emsdk/upstream/emscripten`).
#
# Compiling is done by mulle-clang (only mulle-clang implements the
# mulle-objc runtime codegen) against the Emscripten sysroot. Linking is
# dispatched to emcc. Both are wrapped in cmake/wasm/mulle-clang-wasm32.
#
# Note: mulle-make passes -DCMAKE_C_FLAGS on every configure, which overrides
# CMAKE_C_FLAGS_INIT. Do not put required flags here, put them in the wrapper.

set(CMAKE_SYSTEM_NAME Generic)
set(CMAKE_SYSTEM_PROCESSOR wasm32)

# try_compile must not link an executable, CMake would use the wrapper's
# emcc link path and then run a wasm file on the host.
set(CMAKE_TRY_COMPILE_TARGET_TYPE STATIC_LIBRARY)

if(DEFINED ENV{MULLE_CROSS_COMPILER_ROOT})
   set(EMSCRIPTEN_ROOT "$ENV{MULLE_CROSS_COMPILER_ROOT}")
elseif(DEFINED ENV{EMSCRIPTEN_ROOT})
   set(EMSCRIPTEN_ROOT "$ENV{EMSCRIPTEN_ROOT}")
else()
   set(EMSCRIPTEN_ROOT "/opt/emsdk/upstream/emscripten")
   message(STATUS "wasm32: using default Emscripten root. Set with: mulle-sde platform set wasm32 root /path/to/emscripten")
endif()

if(EXISTS "${EMSCRIPTEN_ROOT}/cache/sysroot")
   set(EMSCRIPTEN_SYSROOT "${EMSCRIPTEN_ROOT}/cache/sysroot")
else()
   set(EMSCRIPTEN_SYSROOT "${EMSCRIPTEN_ROOT}")
endif()

get_filename_component(EMSCRIPTEN_ROOT "${EMSCRIPTEN_ROOT}" ABSOLUTE)
get_filename_component(EMSCRIPTEN_SYSROOT "${EMSCRIPTEN_SYSROOT}" ABSOLUTE)

message(STATUS "wasm32: Emscripten root: ${EMSCRIPTEN_ROOT}")
message(STATUS "wasm32: Emscripten sysroot: ${EMSCRIPTEN_SYSROOT}")

set(MULLE_CLANG_WASM32 "${CMAKE_CURRENT_LIST_DIR}/wasm/mulle-clang-wasm32")

set(CMAKE_C_COMPILER   "${MULLE_CLANG_WASM32}" CACHE FILEPATH "C compiler" FORCE)
set(CMAKE_CXX_COMPILER "${MULLE_CLANG_WASM32}" CACHE FILEPATH "CXX compiler" FORCE)

# CMake would add its own --target, the wrapper handles it
set(CMAKE_C_COMPILER_TARGET   "")
set(CMAKE_CXX_COMPILER_TARGET "")

# no llvm-ar in the mulle-clang install, GNU ar stores wasm objects fine
set(CMAKE_AR     "ar"     CACHE FILEPATH "archiver" FORCE)
set(CMAKE_RANLIB "ranlib" CACHE FILEPATH "ranlib" FORCE)

set(CMAKE_FIND_ROOT_PATH "${EMSCRIPTEN_SYSROOT}" "${EMSCRIPTEN_ROOT}")
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM BOTH)
set(CMAKE_FIND_ROOT_PATH_MODE_LIBRARY BOTH)
set(CMAKE_FIND_ROOT_PATH_MODE_INCLUDE BOTH)
set(CMAKE_FIND_ROOT_PATH_MODE_PACKAGE BOTH)

# mulle-objc: nothing supports dynamic linking on wasm32 yet, everything is
# linked into one module. FORCE wins over the -DBUILD_SHARED_LIBS:ON that
# `mulle-sde test` passes via --preferred-library-style dynamic, because the
# toolchain file is processed after the command line cache entries.
set(BUILD_SHARED_LIBS OFF CACHE BOOL "Build static libraries for wasm32" FORCE)
set(CMAKE_STATIC_LIBRARY_SUFFIX ".a" CACHE STRING "static library suffix")

# mulle-objc: the loader compares the TAO/TPS/FCS config word across runtime
# and objects, so every object in the universe must agree.
set(MULLE_OBJC_TAO_DEBUG_DISABLED OFF CACHE BOOL "Keep TAO on, the Debug runtime expects it" FORCE)

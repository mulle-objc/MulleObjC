# WASI probe: setjmp/longjmp on wasm32-wasip1 — PASS

**Verdict:** the wasm32-wasip1 target is viable for mulle-objc. The one thing
that could have blocked it — `setjmp`/`longjmp`, which is how
`@try`/`@catch` unwinds — works with mulle-clang, the wasi-sdk sysroot, and
`-lsetjmp`, on both node/WASI and wasmtime.

Probe: `/tmp/opencode/wasmtest/probe-setjmp.c`, driver
`/tmp/opencode/wasmtest/build-probe.sh`. It exercises longjmp out of a
three-frame call chain with live locals, and out of a function invoked through
a function pointer (`call_indirect`, the shape of `mulle_objc_object_call`).

## Toolchain (all pieces installed outside the repo)

| piece | used |
| --- | --- |
| compiler | `mulle-clang` 23.1.3.3 (`5bdbb760575c`), `--target=wasm32-wasip1` |
| sysroot | wasi-sdk **34.0**, `wasi-sysroot-34.0.tar.gz` (tag `wasi-sdk-34`) |
| builtins | `libclang_rt-34.0.tar.gz`, `.../wasm32-unknown-wasip1/libclang_rt.builtins.a` |
| link driver | any vanilla clang with wasm-ld (here emsdk clang 22) |
| engine | wasmtime 48.0.11 and node 24.12 (`node:wasi`) |

The sysroot has **no** setjmp in `libc.a`; it is a separate `libsetjmp.a`
(`__wasm_setjmp`, `__wasm_longjmp`, `__wasm_setjmp_test`). The link must add
`-lsetjmp` explicitly.

## Exact commands

Compile (mulle-clang stays the compiler, as with Emscripten):

```
mulle-clang --target=wasm32-wasip1 \
   --sysroot=<$S>/wasi-sysroot-34.0 \
   -mllvm -wasm-enable-sjlj -mllvm -wasm-use-legacy-eh=false \
   -O0 -g -c foo.c -o foo.o
```

Link (the builtins must be reachable through clang's resource-dir):

```
clang --target=wasm32-wasip1 --sysroot=<$S>/wasi-sysroot-34.0 \
      -resource-dir=<$S>/clangrt \
      foo.o -o foo.wasm -lsetjmp
```

Run:

```
wasmtime -W exceptions=y foo.wasm
node --experimental-wasm-exnref wasi-run.js foo.wasm
```

## The EH model is a real fork in the road

`-mllvm -wasm-enable-sjlj` defaults to **legacy** exception handling
(`try`/`catch`). Recent wasmtime (48) has dropped legacy EH and only accepts
the new proposal:

| lowering | node 24 | wasmtime 48 |
| --- | --- | --- |
| legacy (default) | OK, no flags | **fails**: `legacy_exceptions feature required` |
| `-mllvm -wasm-use-legacy-eh=false` | OK with `--experimental-wasm-exnref` | OK |

Use the **new** model (`-wasm-use-legacy-eh=false`) for the port; it runs on
both engines, and legacy is the one being retired. Node needs the exnref flag,
which is a launcher detail.

Note: `-mllvm -enable-emscripten-sjlj` (what the current wasm32-unknown-unknown
build uses) is a different mechanism and does not transfer.

## What the real runtime port still needs

1. ~~A `wasm32-wasip1` platform plus a driver~~ — done, see "Port progress".
2. ~~`mulle-thread` must select the `single` backend~~ — automatic via
   `__wasm__` without `_REENTRANT`.
3. ~~Preopens for tests that touch the filesystem~~ — the launcher passes
   `--dir=.` to wasmtime.
4. Existing wasm-specific fixes are target-neutral and stay: the `longjmp`
   guard in `mulle-objc-universe-exception.c` keys off `__wasm__`, and the
   opaque struct/union signature parse is plain C.
5. The ABI decision is unaffected: IMPs stay `ptr (ptr, i32, ptr)`; that is
   the compiler's metaabi lowering, independent of the libc/EH underneath.

## Port progress (vertical slice)

The platform now exists in `mulle-objc-runtime` and the library builds with it:

```
mulle-sde platform add --toolchain-file \
   cmake/toolchain--linux-wasip1--wasm32-wasip1--mulle-clang.cmake wasip1
mulle-sde platform set wasip1 root /home/src/srcO/tools/wasi-sdk-34
```

- `cmake/wasm/wasm32-wasip1-clang` is the driver. It compiles with mulle-clang
  against the wasi-sdk sysroot, links through mulle-clang (which finds
  `/usr/bin/wasm-ld`), and writes a small launcher script as the executable so
  mulle's run machinery can execute a `.wasm`.
- link flags the driver always adds: `-lsetjmp` (new EH lowering) plus
  `-lwasi-emulated-mman -lwasi-emulated-signal -lwasi-emulated-process-clocks
  -lwasi-emulated-getpid` and the matching `-D_WASI_EMULATED_*`. libbacktrace
  needs mmap; the runtime's atexit/clock code needs the rest.
- `-pthread` is dropped. There is no threads support in preview1, so
  `mulle-thread.h` auto-selects the `single` backend (`__wasm__` without
  `_REENTRANT`).
- mulle-core's `mulle-socket-posix.c` and `mulle-spawn-posix.c` are compiled
  out on `__wasi__`; preview1 has neither networking nor fork/exec. The
  generic `mulle_socket_write_all` and `mulle_spawn_open` return -1 there, so
  the whole-archived archive has no dangling references.

The wasi-sdk root lives at `/home/src/srcO/tools/wasi-sdk-34`. `mulle-sde exec`
runs in a sandbox that cannot read `/home/nat`, so a sysroot below
`/home/nat/opt` is invisible to the driver even though it is readable from a
plain shell.

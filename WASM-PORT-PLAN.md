# WASM-PORT-PLAN — mulle-objc as a wasm implementation language

Date: 2026-12-10
Status: **both hosts work.** `mulle-sde test --platform wasm32 craft/run` runs
the full MulleObjC test suite in node: **274 tests, 0 failures**.
`wasm32-wasip1` runs the runtime suite (288 tests across
test/test-compiler/test-compiler-runtime/test-startup) plus Foundation
(`MulleObjCStandardFoundation` 191, `MulleObjCWASIFoundation` 8).
Next milestone is preview2 (`wasi:sockets`/`wasi:http`), which is what the
host boundary needs; preview1 has no networking.
This file is the **goal and roadmap**. The technical catalogue, evidence and
measurements live in `WASM-PROBLEMS.md`; the two codegen bugs have their own
reports (`BUGREPORT-wasm-imp-abi.md`, `BUGREPORT-wasm-variadic-method.md`).

## Goal

mulle-objc should be a **first-class implementation language on wasm32**: you
write ObjC, `mulle-sde craft` produces a wasm artifact, and it runs with the
same semantics as native.

First host is the **JS host**:

- `node` is the development runner (same artifact, `-sENVIRONMENT=node,web`)
- browser is the deployment target

The second host is **WASI** (`wasm32-wasi` via `wasi-sdk`, Wasmtime and
friends): headless, no JS, separate toolchain. It shares the compiler and
runtime work with the JS host but is its own build, and it is where the
multi-threaded build matters.

The line between "demo" and "target" is the build system:

```sh
mulle-sde craft        # -> wasm artifact
mulle-sde test run     # -> green
```

Until that works, it is a demo.

## Decisions

| Decision | Choice |
| --- | --- |
| Host | JS first (node dev / browser deploy, one artifact); WASI second |
| WASI preview | **preview1** (`wasm32-wasip1`, `wasi_snapshot_preview1`). preview2 is a component-model rebuild, not a rename; deferred until sockets/HTTP are wanted |
| Threading | Single-threaded first |
| `mulle-thread` backends | `single` and `pthreads`, selected by CMake, `auto` default |
| TAO / TPS / FCS | **on**, same flags everywhere; the loader compares the config word, so runtime + startup + objects must agree (`-fno-objc-tao` is superseded) |
| Exceptions | Emscripten SJLJ (`-mllvm -enable-emscripten-sjlj`) |
| Transpile (`--mulle-objc-portable-call`) | abandoned; it is rewriter-only |
| Tagged pointers | off (`no_tagged_pointer = 1`) |
| Compiler | **mulle-clang** compiles; only the Emscripten sysroot and `emcc` (link) are borrowed |
| Libraries | static only on wasm32 (`BUILD_SHARED_LIBS=OFF` forced by the toolchain file) |

### mulle-thread backend selection (agreed shape)

```cmake
MULLE_THREAD_BACKEND = auto | pthreads | c11 | single   # default: auto
```

`auto` resolves to `single` on `__wasm__`/`__EMSCRIPTEN__` without
`__EMSCRIPTEN_PTHREADS__`/`_REENTRANT`, `windows` on `_WIN32`, configured C11
elsewhere, `pthreads` as fallback. `single` can be forced on any platform so it
is testable in CI.

The header used to pick the backend from `__has_include(<threads.h>)`.
Emscripten ships the header and the types but not the `tss_*` functions, so a
single-threaded build still failed at link (`undefined symbol: tss_get`). The
detection now keys off the platform macros above.

The single backend is TSS as one global slot array in a `.c` file (never
`static` in the header — that duplicates per TU), no-op mutex/cond, `once` as a
plain done-flag (no busy state, so a `longjmp` cannot strand it), and explicit
"unsupported" for thread creation.

## Status by layer

| Layer | Status | Gap |
| --- | --- | --- |
| Compiler → wasm32 | **works** | IMP ABI, `object_call` arity, varargs `loadinfo`, variadic IMPs — all fixed |
| Runtime (dispatch, classes, load, universe) | **works** | tss, `_longjmp`, stacktrace stub, gdb stub |
| MetaABI (args/returns) | **works** | proven consistent; ILP32-clean |
| Exceptions | C round-trip proven | runtime `@try/@catch/@throw` not exercised end-to-end |
| Language features (varargs, `NSInvocation`, categories, `+load`) | **mostly works** | suite is the gate; `NSInvocation` green |
| Standard library (Foundation) | **works on wasip1** | `MulleObjCStandardFoundation` 191 + `MulleObjCWASIFoundation` 8 tests green. Foundation has not been run on the wasm32/node host yet |
| Build integration (`mulle-sde`) | **works** | `mulle-sde test --platform wasm32 craft/run` via a toolchain file + compiler wrapper |
| Host boundary (ObjC ⇄ JS) | ad hoc | no defined FFI/embedding story |
| Threading semantics | single viable | document the subset; make `NSThread` degrade predictably |

## Phases

1. **Compiler fixes** — done.
   IMP uniformity, 3-arg `object_call`, fixed-arity `loadinfo`, non-variadic
   method IMPs.
2. **Runtime shims** — done.
   `mulle-thread` single backend (real fix, not a per-project shim),
   `_longjmp` guard, stacktrace stub, gdb stub.
3. **wasm32 toolchain in `mulle-sde`** — done.
   `mulle-sde platform add wasm32`, a toolchain file
   (`cmake/toolchain--linux-wasm32--wasm32-unknown-unknown--mulle-clang.cmake`)
   and a compiler driver (`cmake/wasm/mulle-clang-wasm32`). mulle-clang
   compiles against the Emscripten sysroot; `emcc` links and emits `.js` +
   `.wasm`; the driver replaces the "executable" with a launcher script so
   mulle-test can run it like any other binary.
4. **Test suite green in node** — done; this is the honest scoreboard.
   This is what validates exceptions, varargs, `NSInvocation`, categories,
   `+load`, and ILP32 assumptions.
5. **Foundation on wasm** — done for `wasm32-wasip1`.
   `MulleObjCStandardFoundation` 191/191, `MulleObjCWASIFoundation` 8/8, and
   the same suites stay green on linux/windows. The wasm32/node host has not
   been run for Foundation.
6. **Host boundary** — how ObjC exports entry points and imports host
   functions, with a stable contract.
7. **Document the threading subset** — single = no-op mutex, no spawned
   threads, `isMultiThreaded == false`.
8. **WASI host** — `wasm32-wasip1` via `wasi-sdk` is done for the
   single-threaded preview1 target; `setjmp`/libc/metaabi re-verified there
   (288 runtime tests + 191 Foundation + 8 platform tests). No preview2
   capabilities yet (sockets/HTTP) and no `wasm32-wasip1-threads` build.
9. **WASI preview2** — the point at which the host boundary gets networking.
   Needs a parameterised driver (`cmake/wasm/wasm32-wasip1-clang` hardcodes
   `--target=wasm32-wasip1`) and `wasm-component-ld` for the component model.

## Facts worth not re-learning

- wasm32 is ILP32: `ptr`/`long`/`size_t` = 4 bytes, `long double` = 16.
- Canonical IMP type: `void *(*)(void *, mulle_objc_methodid_t, void *)`.
  This applies to **hand-written C functions installed as IMPs** too, not just
  to `-method` bodies: wasm `call_indirect` type-checks the callee, so a
  `static void foo( id, SEL, void *)` used via `mulle_objc_implementation_t`
  traps with "null function or function signature mismatch" (x86-64 silently
  tolerates it). See `WASM-PROBLEMS.md` P18.
- On wasm a function pointer is a **table index**, so a bogus IMP looks like a
  small integer (`imp=0x9`). It is not obviously wrong; decode the `type`/`elem`
  sections to find out what the slot really is.
- `emcc` gets its inputs from the driver's "inputs" list. CMake/mulle-make
  objects are named `<name>.m.obj`, so a `*.o`-only pattern silently links an
  empty program (and `-sERROR_ON_UNDEFINED_SYMBOLS=0` hides the missing `main`).
  See `WASM-PROBLEMS.md` P17.
- wasm variadic functions get a hidden extra `i32` parameter.
- `-mllvm -enable-emscripten-sjlj` rewrites `setjmp` → `__wasm_setjmp` and
  `longjmp` → `emscripten_longjmp` at ISel; without it, `U longjmp`.
- Emscripten `<threads.h>` is a false positive for C11 threads.
- `MulleObjC` has no variadic methods; `MulleObjCStandardFoundation` has 14.
  Since mulle-clang `20d5be620326` they are emitted as fixed
  `(ptr, i32, ptr) -> ptr` functions, so they are no longer a blocker — the
  varargs are read from `_param` with `mulle_vararg_*`. `va_start` inside a
  method is now a compile error.
- mulle-clang targeting wasm defines `__wasm__`, **not** `__EMSCRIPTEN__`.
- `wasm32-wasip1` is **WASI Preview 1** (`wasi_snapshot_preview1`): a flat table
  of imported functions. "wasi" used to mean this and nothing else; the `p1`
  suffix exists because Preview 2 became buildable alongside it. clang still
  accepts `wasm32-wasi` as an alias.
- `wasm32-wasip2` is **not a fixed-up preview1**. It is a WebAssembly
  *component*: typed WIT interfaces (`wasi:filesystem`, `wasi:clocks`,
  `wasi:random`, `wasi:cli`, and — the actual gain — `wasi:sockets` and
  `wasi:http`), resources instead of fds, `result<T, error-code>` instead of
  errno. Still no processes and no permission bits (`chmod`), which is why the
  Foundation platform layer would look nearly identical. Preview 3 (async,
  streams/futures) is next; wasi-sdk 34 already ships a `wasm32-wasip3`
  sysroot, which is how fast this is moving.
- Lining up wasip2 here needs one binary, not a port: wasi-sdk 34's
  `lib/wasm32-wasip2` already has `crt1-command.o`, `libsetjmp.a`, all four
  `libwasi-emulated-*` archives and `lib/wasm32-unknown-wasip2/
  libclang_rt.builtins.a`, and `--target=wasm32-wasip2` compiles fine. Linking
  fails only because for a component clang drives **`wasm-component-ld`**
  (`--wasm-ld-path /usr/bin/wasm-ld`) instead of `wasm-ld`, and that binary is
  not installed. p1 links through `/usr/bin/wasm-ld-21` and is unaffected.
- The driver hardcodes `--target=wasm32-wasip1` in four places and bakes the
  platform name into the generated launcher. A second preview should come from
  a parameterized driver plus a `toolchain--linux-wasip2--...` file, not from a
  forked script.
- `emcc` writes `<name>.js` + `<name>.wasm` and does not produce a runnable
  file; the driver installs a `/bin/sh` launcher next to the payload.
- Emscripten's `EXIT_RUNTIME` defaults to 0, which skips `atexit` and all
  destructors. `-sEXIT_RUNTIME=1` is mandatory for mulle's teardown.
- `getenv()` in the module cannot see the host environment unless the JS glue
  copies `process.env` into Emscripten's `ENV` object (`cmake/wasm/node-env.js`,
  linked with `--post-js`).
- mulle-test copies only the executable out of `kitchen/`, so the launcher
  must find its `.js`/`.wasm` sidecars in a sibling `kitchen/` directory.

## References

- `WASM-PROBLEMS.md` — full evidence, measurements, effort table
- `BUGREPORT-wasm-imp-abi.md` — method-implementation ABI bug
- `BUGREPORT-wasm-variadic-method.md` — variadic method IMP bug
- `/tmp/opencode/wasmtest` — throwaway experiments and repro commands

All `*.md` notes in this repo root are covered by `.gitignore:91:/*.md`.

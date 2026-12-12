# Wasm ABI: uniform pointer IMP return (Option A) — DECIDED

**Status: superseded.** The earlier plan in this file ("keep `void` methods
void", typed void dispatch) was rejected. It required a second dispatch path
plus new runtime API (`mulle_objc_void_implementation_t`,
`mulle_objc_object_call_void`, `call_void`/`supercall_void` impcache slots).
That work was reverse-patched out; a snapshot of it is in
`/tmp/opencode/wasmtest/optB-snapshot/voidtwin.diff` (runtime) and
`clang.diff` (compiler).

Reproduction recipe for the wasip1 build (install steps, platform
registration, counts to expect): `MulleFoundation/MulleObjCWASIFoundation/WASI-SETUP.md`.

## The decision

Every Objective-C IMP has one signature, on every target:

```c
void *(*)( void *self, mulle_objc_methodid_t _cmd, void *param)
```

- On wasm32 the lowered type is `(i32, i32, i32) -> i32` / `(ptr, i32, ptr) -> ptr`.
- A `-(void)` / `+(void)` method keeps the three MetaABI inputs and returns
  null (junk). The caller ignores the result.
- A C function installed as an IMP must be declared `void *` and return junk.
  On native this is harmless; on wasm it is required, because `call_indirect`
  type-checks the *callee's* declared signature, not just the call site.
- Setters, adders, removers and lifecycle helpers remain semantically void.
  Their `void *` return is an ABI artifact of being IMPs, nothing more.

Why this and not true-`void` dispatch: a single dispatch path, no new runtime
API, matching the classic `IMP` contract, and it is what the committed
compiler already emits. True-`void` needs the callee *and* every call site
(send, super send, forwarding target, FCS, NSInvocation, lifecycle dispatch)
to agree, which multiplied the change surface for no behavioural gain.

## Landed

- **mulle-clang** (committed, kept):
  - `bc007168dc4e` "fix: complete uniform method implementation ABI"
  - `5bdbb760575c` "fix: synthesized property getters get the uniform method
    ABI" — getters with no MetaABI alloca were emitted `(i32,i32)->i32`, a
    trap on wasm when the runtime called them with three arguments.
- **mulle-objc-runtime** (uncommitted, real fixes only):
  - `src/mulle-objc-signature.c`: parse opaque `struct`/`union` type encodings.
  - `src/mulle-objc-universe-exception.c`: `_longjmp` → `longjmp` guard for
    `__EMSCRIPTEN__`/`__wasm__`.
- **MulleObjC** (uncommitted): C IMPs use the `void *` shape —
  `MulleDynamicObject.{h,m}`, `MulleObject.h`, `NSValue.m`,
  `MulleObjCRootObject.m` (`void_nop`),
  `MulleObjCStandardImplementation.{h,m}` and the
  `foundation.standardimps` registration in `mulle-objc-universeconfiguration.m`.
  Accessor getters still return `_param` after populating the frame; that is
  a value result, not a void one.

## Verified

- IR (`mulle-clang` HEAD `5bdbb760575c`, `--target=wasm32-unknown-unknown`,
  `-fobjc-tao`): all 408 method IMP definitions compiled from the project's
  43 ObjC sources are `ptr (ptr, i32, ptr)`; none has a non-pointer return,
  a two-argument body, or `ret void`. 654 sends go through
  `mulle_objc_object_call`; `object_call_void` appears zero times.
- Minimal fixture IR: void bodies end in `ret ptr null`, setters end in
  `ret ptr null`, and the getter returns its frame pointer.
- wasm32 suite: 274/274 pass with the HEAD compiler (`5bdbb760575c`,
  compiler identity confirmed from the `DW_AT_producer` of the rebuilt objects
  and linked images). An earlier run also passed 274/274 but its compiler
  identity is not recoverable (objects were overwritten).
- Native suite: 274/274 pass (`mulle-sde test --platform linux craft/run`);
  native `mulle-sde craft` produces a fresh `libMulleObjC.a`.

## How to build with a specific compiler

`cmake/wasm/mulle-clang-wasm32` honours `MULLE_CLANG` (default:
`mulle-clang` from PATH). To test an uninstalled build tree:

```
mulle-sde -DMULLE_CLANG=/home/src/srcL/mulle-clang-23.1.3/build/bin/clang \
   test --platform wasm32 craft
```

## Open items

1. `/opt`'s installed `mulle-clang` is `bc007168dc4e` and lacks the
   synthesized-getter fix (`5bdbb760575c`). Install the source build there
   before relying on `/opt` for wasm work.
2. Next milestone: WASI preview2 (`wasm32-wasip2`), which is what makes
   `wasi:sockets`/`wasi:http` reachable. The driver hardcodes
   `--target=wasm32-wasip1` in four places and preview2 linking needs
   `wasm-component-ld`, which is not installed here.
3. mulle-clang's arity check for `@method_implementation` flipped between
   releases: 23.1.3 wants two arguments for a `- (void)` method, 23.1.3.3
   wants three. `MulleObjCRootObject.m` therefore implements the three
   lifecycle methods as real methods (`_cmd` is available) instead of
   aliasing the C functions.

## WASI (`wasm32-wasip1`) — vertical slice green

The second host now works end to end for the runtime library:

- `cmake/wasm/wasm32-wasip1-clang` (driver): compiles with mulle-clang against
  wasi-sdk 34, links via mulle-clang/wasm-ld, always adds `-lsetjmp` and the
  `_WASI_EMULATED_{MMAN,SIGNAL,PROCESS_CLOCKS,GETPID}` stubs, drops `-pthread`,
  and writes a launcher script that runs the `.wasm` (engine baked in).
- `cmake/wasm/wasi-compat.c`: libbacktrace's `_Unwind_*` hooks and the dlfcn
  entry points, both absent from wasi-libc. Linked into every image.
- mulle-core: `mulle-socket-posix.c` / `mulle-spawn-posix.c` compile out on
  `__wasi__` (preview1 has no networking or process spawning); the generic
  `mulle_socket_write_all` / `mulle_spawn_open` return -1. No dangling refs in
  the whole-archived archive.
- mulle-thread picks the `single` backend automatically (`__wasm__` without
  `_REENTRANT`).
- platform is registered in mulle-objc-runtime (`mulle-sde platform add
  --toolchain-file ... wasip1`, root `/home/src/srcO/tools/wasi-sdk-34`).

Verified with compiler `1e8c6bd8b89e` (source build):

- `libmulle-objc-runtime.a` builds and links for wasip1 (exit 0).
- `mulle-sde test --platform wasip1 run test/signature/parse_signature.c`
  passes: the wasm stdout is byte-identical to the native
  `parse_signature.stdout` (321 lines), under wasmtime 48.
- Only known stderr difference: `late _mulle_atinit call ... is late` (a
  DEBUG-only diagnostic; the priority-1000000 callback still executes
  immediately). The test has no `stderr` golden, so it does not fail.

Not yet done: `MulleObjCStandardFoundation` on wasi.

## WASI — `MulleObjCStandardFoundation` green (191 tests)

`mulle-sde test --platform wasip1 run` in
`MulleFoundation/MulleObjCStandardFoundation` is green: **191/191**
(`/tmp/opencode/wasmtest/run-wasip1.txt`), as are linux and windows
(`run-linux.txt`, `run-windows.txt`), each after a full
`... recraft` (mulle-sde does not notice dependency source edits on its own).
The platform tests
(`MulleObjCWASIFoundation`: bundle, file manager, path utilities, process
info, locale, time zone, date formatter, file handle, directory enumerator,
`NSError+WASI`) run 8/8. `MulleObjCValueFoundation` stays green on
linux/windows (74 each) and `MulleObjCStandardFoundation` on linux/windows
(191 each).

Three library bugs surfaced only on the 32-bit target:

### Tagged pointer indices must be checked against the mask

`mulle_objc_get_taggedpointer_mask()` is `0x3` on wasm32 (0x7 on 64-bit), so
`MulleObjCChar7TPSIndex` (0x4) and `MulleObjCDoubleTPSIndex` (0x5) do not
exist. `NSString+ClassCluster.m` and `NSString+NSData.m` still built them
unconditionally, which tripped
`assert( index > 0 && index <= mulle_objc_get_taggedpointer_mask())` inside
`mulle_objc_create_unsigned_taggedpointer`. Both files now guard with
`Index <= mulle_objc_get_taggedpointer_mask()`; the Char5 branches that
wrongly tested the Char7 index were corrected too.

### An empty string after BOM/leading-zero stripping is not a class cluster index

`_MulleObjCNewASCIIStringWithASCIICharacters` asserts `classIndex`. A BOM or a
leading zero can leave `utf8len == 0`, but the class cluster table has no
entry for index 0 (`_NSStringClassClusterStringSize`). The
`newString*With*Characters` functions return `@""` for a zero stripped length
now.

### `@method_implementation` arity differs between compilers

The uniform IMP ABI needs `void *(*)(void *, methodid, void *)` for any
method, `-(void)` included, or wasm32 traps with
`indirect call type mismatch`. But mulle-clang's `@method_implementation`
arity check is not stable: 23.1.3 (`0fe36d9`, the installed Windows cross
compiler) rejects three arguments for a `- (void)` method, 23.1.3.3
(`898d1736`) rejects two. A plain method (`_cmd` is available in the body)
has no such diagnostic and the compiler emits the uniform IMP itself, so
`-finalize`, `-dealloc` and `-release` in `MulleObjCRootObject.m` are written
as methods that forward to the three argument C functions.

Note that the check also flips the other way: the upstream two argument C
functions cannot be installed with 23.1.3.3 at all, so the uniform three
argument form is the only one that works everywhere.

## WASI — `MulleObjCOSFoundation` aggregates the WASI layer

The umbrella project had no WASI member, so a program linking the aggregate on
wasip1 got the POSIX/BSD layers (empty) and no WASI code. It now depends on
`MulleObjCWASIFoundation` like it depends on the Linux and Windows layers:

``` sh
mulle-sde dependency add --objc --github MulleFoundation MulleObjCWASIFoundation
mulle-sde reflect
```

The node carries the same marks as its siblings (`no-singlephase`, tar,
`${MULLE_TAG}`); there are no `no-platform-*`/`no-cmake-platform-*` marks on any
of them. Each platform library gates itself in its own `CMakeLists.txt` and,
off its platform, clears `SOURCES`/`STAGE2_SOURCES` so `Library.cmake` emits an
empty `INTERFACE` library:

| project | compiles when |
| --- | --- |
| `MulleObjCPosixFoundation` | `NOT (WIN32 OR WASI)` |
| `MulleObjCLinuxFoundation` | `CMAKE_SYSTEM_NAME MATCHES "Linux\|Android"` |
| `MulleObjCBSDFoundation` | `APPLE` or `BSD`/`DragonFly` |
| `MulleObjCFreeBSDFoundation` | `FreeBSD` |
| `MulleObjCDarwinFoundation` | `APPLE` |
| `MulleObjCWindowsFoundation` | `WIN32` |
| `MulleObjCWASIFoundation` | `WASI` |

`WASI` is the variable `Modules/Platform/WASI-Initialize.cmake` sets for
`CMAKE_SYSTEM_NAME "WASI"`. The wasip1 toolchain keeps `CMAKE_SYSTEM_NAME
"Generic"` (CMake must not try to run the binaries during configure), so it
sets `WASI 1` itself. `MulleObjCPosixFoundation` had to learn about it — its
gate was `if( WIN32)` and WASI is not POSIX either.

Verified: `MulleObjCWASIFoundation` still crafts and runs 8/8 on wasip1 with
the changed toolchain and gate, and configuring it natively reports
`not WASI, building to nothing` while the wasip1 toolchain keeps the sources
(`MulleObjCPosixFoundation`: `not Posix, building to nothing` on wasip1, builds
on Linux).

Three separate things had to be fixed before the aggregate linked at all — it
had never linked on any platform, the WASI member just exposed it:

1. **`no-require-link`** on every platform node. A member that builds to nothing
   installs no archive and `cmake/reflect/_Dependencies.cmake` turns a missing
   archive into `SEND_ERROR` ("… was not found in libMulleObjCBSDFoundation.a").
2. **`no-header`** on every platform node. The generated import header
   `#import`s all nodes, and BSD/FreeBSD/Darwin/Linux never had an umbrella
   header `<Name>/<Name>.h` to import.
3. **`no-platform-<uname>` / `only-platform-<uname>`** so mulle-sde's *linkorder*
   can be computed. `mulle-sde linkorder` drops every mark except `no-link` and
   `no-platform-*` when it walks the sourcetree, so `no-require-link` alone does
   not make it tolerate an absent member: it wants a library for every node it
   inherits. `only-platform-freebsd`/`-darwin`/`-linux`/`-android`/`-windows`
   handle the closed sets, `no-platform-wasip1`-style lists the open ones.

   `no-platform-dragonfly` and `no-platform-sunos` must **not** be used:
   `r_uname_to_cmake()` leaves `systemname` empty for those two, so they emit
   `if( NOT (… OR ${CMAKE_SYSTEM_NAME} MATCHES ""))`, which is false everywhere
   and silently drops the block on wasip1 too.

   `no-platform-wasip1` is safe here because it only ever produces
   `if( NOT (… MATCHES "Wasip1"))`, and `CMAKE_SYSTEM_NAME` is `Generic`, so the
   guard never fires — the node is still emitted for the WASI build.

Also: `mulle-objc-tools` got `no-link`,`no-header` like every sibling project
marks it; it is a host tool, has no library, and its missing archive otherwise
fails the final `find_library`.

**Now verified.** `MulleObjCOSFoundation` crafts on Linux and on wasip1
(`libMulleObjCOSFoundation.a` in both kitches), and the *test project* builds
and links 150 test programs against it on wasip1.

The first green run was **94 passed, 56 failed**, none of them link failures:
31 `TEST CRASHED (134)` from missing methods (`-[NSTask launch]` ×8,
`-[NSBundle _resourcePath]` ×7, `-[NSRunLoop
_acceptInputForRunLoopMode:beforeDate:]` ×4, `-[NSDate
_initWithTM:nanoseconds:timeZone:]` ×4, `-[NSProcessInfo
operatingSystemVersionString]` ×1, `-[NSBundle builtInPlugInsPath]` ×1), 20
wrong-output diffs (locale, time zone, path goldens) and 5 compiler errors from
unguarded Windows-only test sources.

Those 56 are now covered by `*.skip.wasip1` files
(`mulle-test`'s `<name>.skip.<platform>` convention; `TEST_PLATFORM` is
`wasip1`, so the Linux run still executes them), and the suite reports
`All wasip1 tests (132) passed successfully` with 41 skips.

**Do not treat that as done.** `MulleObjCOSFoundation/WASIP1-TEST-FAILURES.md`
splits the skips in two: 17 files (plus `test/NSTask/`) are genuinely
impossible on wasip1 — threads, `dlopen`, process spawn, `dup`, locale data, a
writable `$HOME`, preopen permission/symlink fidelity — while **23 are just
unported methods**: `-[NSBundle _resourcePath]`/`-builtInPlugInsPath]`, the
run-loop input source, `-[NSDate _initWithTM:nanoseconds:timeZone:]`,
`NSProcessInfo`, `NSFileManager` attributes and `NSPathUtilities`. Delete the
matching `.skip.wasip1` as each lands.

## WASI — test suite adjustments

- 68 test sources guarded the `<unistd.h>` include with
  `defined(__unix__) || defined(__unix) || (__APPLE__ && __MACH__)`. wasi
  defines none of these, so `_exit` was an implicit declaration and the test
  did not compile. The guard now also accepts `defined(__wasi__)`.
- `test/Container/NSDictionary/fastenumeration.m`: `print_key` had the wrong
  signature (`void (id, void *)`, cast to `BOOL (*)(id, void *)`). A function
  pointer cast does not change the callee's wasm type; the function itself
  must return `BOOL`.
- `test/String/NSString/hash.m` builds a `Char7` string directly, which does
  not exist on wasm32; that line is guarded by the TPS mask now.
- Skipped (`<name>.skip.wasip1`) because the `single` thread backend cannot
  create threads (`mulle_thread_create` fails):
  `Exception/failedinvoke.m`, `Exception/failedinvoke-simplified.m`,
  `Notification/notificationthreadstress.m`.
- `.stdout.wasip1` goldens: `20_edited/test-NSArray`,
  `Number/{char,int,long,longlong,short}`, `String/NSString/getutf8chars`,
  `String/NSString/hash`, `Value/NSNumber/integer`. The diffs are word size
  (`18446744073709551615` -> `4294967295`), the missing `Char7` tagged pointer
  string, and the test's own `(NSUInteger) NSIntegerMin` reinterpretation
  which is sign extended differently on 32-bit.

## WASI — full runtime suite green (test, test-compiler, test-compiler-runtime, test-startup)

`mulle-sde test --platform wasip1 run` at the mulle-objc-runtime root now runs
all four test projects green (21 + 202 + 64 + 1). Getting there uncovered five
traps that all look like "wasm is broken" but are wiring bugs:

### 1. Cross builds must take the compiler-name path the native build takes

`mulle-objc-runtime-startup/cmake/CCompiler.cmake` (and the runtime's copy)
branch on the compiler's basename:

```cmake
if( NOT "${C_COMPILER_NAME}" MATCHES "mulle-cl*")
   add_definitions( -D__MULLE_OBJC_TAO__ ...)   # C path: explicit macros
else()
   add_compile_options( -x objective-c)        # ObjC path: trust the compiler
endif()
```

Natively the compiler is plainly `clang`, so the first path is taken and the
startup object matches the Debug (thread-affine objects) runtime. The driver
was initially named `mulle-clang-wasip1`, so the second path was taken and
mulle-clang's own default (`-fno-objc-tao`) produced a loadinfo mismatch at
startup:

```
the runtime is compiled for thread affine objects -fobjc-tao, but these objects are compiled -fno-objc-tao
```

Fix: the driver is *deliberately not* named `mulle-clang-*`. It is
`cmake/wasm/wasm32-wasip1-clang`, and the sdk install is the same name:
`<wasi-sdk>/bin/wasm32-wasip1-clang`. No code change is needed in the
`CCompiler.cmake` copies.

The in-tree name matters beyond the toolchain's own choice: `test-startup`'s
`methods/inheritance` is a standalone CMake project and mulle-test hands it
`CMAKE_TOOLCHAIN_FILE` pointing at the *first* project's `cmake/` directory.
That configure does not see `MULLE_CRAFT_CROSS_COMPILER_ROOT__WASIP1`, so it
took the in-tree fallback. With the old name the cache ended up as
`CMAKE_C_COMPILER=<...>/test/cmake/wasm/mulle-clang-wasip1` and
`FLAGS = ... -ObjC` (no `-D__MULLE_OBJC_TAO__`), giving
`TEST CRASHED (134)` / `the runtime is compiled for thread affine objects
-fobjc-tao, but these objects are compiled -fno-objc-tao`. Renaming the script
fixes that path too. Stale `kitchen/` build dirs that cached the old compiler
path have to be removed.

Do **not** force `-fobjc-tao` inside the driver instead: 153/202 test-compiler
failures become 9, but that also breaks the tests which deliberately rely on
the `-fno-objc-tao` default to provoke the mismatch (`optimizer/reuse*`,
`method/bitsdupewarn`).

### 2. The compiler probes need a path-independent mulle-clang

`mulle-sde` removes `mulle-clang` from `PATH` (`.mulle/etc/env/tool.linux`) and
CMake/mulle-make still probe the compiler (`-dumpmachine`, `--version`) from a
bare environment. A failing probe makes mulle-make fall back to the host triple,
which installs dependencies into `dependency/Debug` instead of
`dependency/<platform>/Debug` and the next build fails with
`'mulle-c11/mulle-c11.h' file not found`.

Fix: the driver falls back to `<wasi-sdk>/bin/mulle-clang` (a symlink to the
mulle-clang under test) when `MULLE_CLANG` is unset.

### 3. wasmtime does not inherit the environment

`wasmtime 48` only sees variables passed with `--env`; the process environment
is not inherited. `mulle-test` exports per-test settings from
`<name>.environment` (`MULLE_OBJC_WARN_CRASH`, `MULLE_OBJC_TRACE_*`,
`MULLE_TESTALLOCATOR`), so tests expecting a crash on a runtime warning exited
0 with "TEST FAILED TO CRASH: 0".

Fix: the generated launcher enumerates `env -0` and passes every variable with
`--env`, i.e. behaves like a native exec.

### 4. `@method_implementation` C functions must have the uniform IMP shape

`mulle-clang` requires the C function to be exactly
`void *(void *, SEL, void *_param)` (3 params) for every method, including
void-returning zero-argument ones. `test-compiler/@method_implementation/c-function-cfreturn-types-pass.m`
still declared `void_zero_arg(id, SEL)` from before that rule; it is a
compiler-diagnostic test, so the source was updated rather than skipped.

### 5. C sources that install IMPs by hand need the same uniform shape

`test-startup/methods/inheritance` is a pure C project that builds methodlists
by hand, and three of its functions were still `-(void)`/2-arg:

```c
static void  *A_alloc( struct _mulle_objc_infraclass *self, mulle_objc_methodid_t _cmd)
static void   A_finalize( void *self, mulle_objc_classid_t sel)
static void   A_dealloc( void *self, mulle_objc_classid_t sel)
```

`mulle_objc_object_call` dispatches through `void *(*)(void *, methodid, void *)`,
so wasm rejects both the arity and the `void` return with
`wasm trap: indirect call type mismatch` (x86_64 tolerates it, so the test was
native-green for years). They are now 3-arg `void *` functions returning `NULL`.
The rest of the file already used the uniform shape.

### Threads

`test-compiler-runtime/class/class-reuse-thread-noleak.skip.wasip1`: it calls
`mulle_thread_create`, which the `single` backend rejects
(`mulle_thread_create failed`, exit 1). Real threads need
`wasm32-wasip1-threads` and shared memory; the skip is honest.

### Goldens

Word-size differences get `.stdout.wasip1` variants: `test/signature/enumerate`,
`test/signature/callback_signature`, `test-compiler/signature/complex-type`
(24 vs 48 byte structs, `natural_alignment` 4 vs 8), plus
`test/tps/{float,double}`.

`test-compiler-runtime` already carries 32-bit goldens for this kind of
difference, and the wasm output turned out to be **byte-identical** to them —
which is the cheapest proof that a diff is word size and not wasm:

| test | wasm output equals |
|---|---|
| `signature/compare` | `compare.stdout.i686` |
| `load-dynamic-property/dynamic` | `dynamic.stdout.i686` |
| `load-dynamic-property/dynamic-container` | `dynamic-container.stdout.i686` |
| `load-dynamic-property/dynamic-relationship` | `dynamic-relationship.stdout.i686` |
| `signature/binary-ivar-signature-compare` | `binary-ivar-signature-compare.stdout.windows` (`i and l are incompatible`: `long` is 32-bit) |

So the `.stdout.wasip1` files are copies of those. `MULLE_ARCH` stays the host
arch, so `.stdout.i686` is never reached during a cross build.

`test/tps/default.cat` is a per-directory filter mulle-test applies to the
*actual* output before diffing (`-nan`→`nan`, negative-zero normalization), so
those goldens must be the filtered text.


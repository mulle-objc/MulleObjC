# WASM-PROBLEMS — MulleObjC on wasm32 (browser)

Date: 2026-12-10
Status: **the MulleObjC test suite runs green on wasm32** (274 tests, node, no
leaks reported). All codegen blockers are fixed. What remains is Foundation,
the host boundary, and threading breadth (`WASI`, real pthreads).

Everything here was measured by building, linking and running; the IR/type
section is the evidence, not documentation. Experiments live in
`/tmp/opencode/wasmtest` (ephemeral; repro commands are in this file).

The short version:

> wasm validates every `call`/`call_indirect` type. mulle-objc relies on the C
> ABI being permissive. That is one bug class, and it showed up in four places:
> method implementations, variadic methods, struct-returning IMPs and
> hand-written C functions installed as IMPs. Native targets hide all four.

The second recurring theme is that a *silent* breakage is expensive: a link
that drops its inputs, or an IMP that returns `NULL` for a struct property,
still "runs". Both are now hard errors or covered by a test.

---

## 1. Environment used

| Item | Value |
| --- | --- |
| Compiler | `mulle-clang` 23.1.3.3 (`5bdbb760575c`, `bc007168dc4e` on top of `5e711adedc`) |
| Sysroot | `/opt/emsdk/upstream/emscripten/cache/sysroot` (Emscripten 4.0.20) |
| Linker / libc | `/opt/emsdk/upstream/emscripten/emcc` |
| Project | `MulleObjC`, `PROJECT_TYPE=library` |
| Runtime | `mulle-objc-runtime` (load-version 21) |
| Core | `mulle-core` (158 objects) + `mulle-core-all-load` (20 objects) |

Build strategy that works: **objects with `mulle-clang`, link with `emcc`.**
`mulle-clang` emits wasm objects; `emcc` supplies libc/libm and the JS glue.

Object compilation recipe (works for every source in this repo):

```sh
mulle-clang \
  --target=wasm32-unknown-unknown \
  --sysroot=/opt/emsdk/upstream/emscripten/cache/sysroot \
  -mllvm -enable-emscripten-sjlj \
  [the project's normal -I/-D flags] \
  -c file.m -o file.o
```

`-mllvm -enable-emscripten-sjlj` is mandatory (proof in P6). The experimental
`-include wasm_compat.h` shim is gone: the runtime now calls `longjmp` on wasm
itself (P6), so nothing needs to declare the glibc-only `_setjmp`/`_longjmp`
aliases.

Link recipe (exactly what the driver does):

```sh
emcc *.o -o app.js \
  -sENVIRONMENT=node,web \
  -sERROR_ON_UNDEFINED_SYMBOLS=1 \
  -sALLOW_MEMORY_GROWTH=1 \
  -sEXIT_RUNTIME=1 \
  --post-js node-env.js
```

---

## 2. What already works

Measured, repeatable. "Suite" means
`mulle-sde test --platform wasm32 run` on this repo:

| Step | Result |
| --- | --- |
| All MulleObjC sources | **compile** for wasm32 |
| mulle-objc-runtime (40 sources) | **40/40 compile** |
| mulle-core + core-all-load (178 sources) | **178/178 compile** |
| mulle-objc-runtime-startup | compiles |
| Full link, ~265 objects | **links**, zero undefined symbols |
| `mulle-sde test --platform wasm32 run` | **274 tests pass**, 0 fail |
| Toy ObjC class (factory + 0/1/2-arg methods) | **runs in node, exit 0** |
| Real MulleObjC (universe, load-info, categories, `+load`) | **works** |
| `setjmp`/`longjmp` round-trip (cross-function, indirect) | **works** at `-O0` and `-O2` |
| `va_list` with mixed int/double, and through a function pointer | **works** |
| mulle vararg buffer walker | **offsets match caller packing** |
| `NSInvocation`, `NSMethodSignature`, `NSValue`, `NSRange`, `NSAutoreleasePool`, `MulleDynamicObject`, `PROTOCOLCLASS`, `TAO` dirs | **green** |

The suite is the scoreboard; the directories that need real threads are skipped
with `<name>.skip.wasm32` on the `single` backend (see P7).

The toy app proves the hard parts of the runtime are wasm-clean:

```objc
@interface Foo
+ (id) instance;
- (int) value;
- (int) add:(int) a to:(int) b;
@end
```

`[Foo instance]`, `[foo value] == 42`, `[foo add:20 to:42] == 42` all pass under
node. Class metadata emitted into wasm `DATA` sections is found and loaded.

The real library gets through universe creation and load-info registration:

```
loadinfo: @implementation MulleDynamicObject : NSObject // d9918780 : b3a66256
loadinfo:  -dealloc;  -finalize;  -forward:;  ...
loadinfo: @end
```

The `call_indirect` trap that used to follow it was bug P1 (now fixed), the
variadic methods were P4 (also fixed), and the remaining silent failures were
P18/P19.

---

## 3. Problem catalogue

### P1 — FIXED: method implementations did not share one LLVM type

**What was wrong.** mulle-clang emitted three different LLVM function types for
method implementations, depending on the Objective-C signature:

```llvm
define internal void @"-[Foo v]"      (ptr, i32)        ; void, no args
define internal ptr  @"-[Foo x]"      (ptr, i32)        ; no args, ptr-sized return
define internal ptr  @"-[Foo add:to:]"(ptr, i32, ptr)   ; has args
```

The runtime invokes **every** implementation through exactly one type:

```c
// mulle-objc-runtime/mulle-objc-method.h
typedef void *(*mulle_objc_implementation_t)( void *,
                                              mulle_objc_methodid_t,
                                              void *);
```

Only the third row matched. Native x86-64/AArch64 hide this (missing/extra
register arguments and an unused return register are ignored). wasm does not:
`call_indirect` validates the exact type, so dispatch trapped with
`RuntimeError: null function or function signature mismatch`.

This was not a design difference. The compiler already packed ObjC arguments
into `*param` and returned non-pointer-sized values through an `rval` buffer in
`param`:

```llvm
; -(double) d
%8 = getelementptr %"struct.Foo::rval.d", ptr %2, i32 0, i32 0
store double 1.500000e+00, ptr %8, align 8
ret ptr %2
```

So the ABI was already `(self, sel, param) -> ptr`; the zero-arg and `void`
cases were the two shapes that failed to get the `param` slot and, for `void`,
kept the concrete return.

**Fix (done).** Normalize codegen, target-independent:
- always append the `param` pointer to the method function type
- always return `ptr`, with `void` methods returning null
- zero-argument sends use the 3-argument `mulle_objc_object_call` (P2)
- `mulle_objc_loadinfo_enqueue_nofail` is fixed-arity (P3)

**Verified after rebuild.**

```llvm
define internal ptr @"-[Foo v]"      (ptr, i32, ptr)
define internal ptr @"-[Foo x]"      (ptr, i32, ptr)
define internal ptr @"-[Foo add:to:]"(ptr, i32, ptr)
```

wasm type section, before → after:

```wat
(type $0 (func (param i32 i32)))                 ; -[Foo v]
(type $1 (func (param i32 i32) (result i32)))    ; -[Foo x]
(type $2 (func (param i32 i32 i32) (result i32))) ; -[Foo add:to:]

; after: one type only
(type $0 (func (param i32 i32 i32) (result i32)))
```

`-[Foo v]` now ends in `ret ptr null`. Zero-arg sends are 3-arg:

```llvm
%6 = call ptr @mulle_objc_object_call(ptr %5, i32 818154655, ptr %3)
declare ptr @mulle_objc_object_call(ptr, i32, ptr)
```

The earlier write-up called for a transpile path or a new codegen mode. That
was wrong; it is a small normalization, and it is now implemented.

---

### P2 — FIXED: zero-arg sends declared a 2-argument `mulle_objc_object_call`

`CGObjCMulleRuntime.cpp` chose `getMessageSendNoParamFn()` (`(id, SEL)`) for
empty argument lists via `if (!CallArgs.size())` (~line 3840), while the runtime
defines `(obj, methodid, parameter)`. wasm-ld reported:

```
wasm-ld: warning: function signature mismatch: mulle_objc_object_call
>>> defined as (i32, i32)    -> i32
>>> defined as (i32, i32, i32) -> i32
```

Now the no-param path passes a null `param` and the 3-arg declaration is used
everywhere. Verified in IR (above).

---

### P3 — FIXED: `mulle_objc_loadinfo_enqueue_nofail` was declared variadic

`CGObjCMulleRuntime.cpp:7224` created it with
`FunctionType::get(voidTy, ptrTy, /*isVarArg=*/true)`, so wasm added the hidden
varargs pointer:

```
>>> defined as (i32, i32) -> void
>>> defined as (i32)     -> void
```

Now `declare void @mulle_objc_loadinfo_enqueue_nofail(ptr)`.

---

### P4 — FIXED: variadic methods got a hidden 4th wasm parameter

**Evidence.** A variadic method:

```objc
- (void) log:(char *) fmt, ...;
```

emits

```llvm
define internal ptr @"-[Foo log:]"(ptr noundef nonnull %0,
                                   i32 noundef zeroext %1,
                                   ptr noundef %2, ...) #0
```

and in the wasm type section:

```wat
(type $1 (func (param i32 i32 i32 i32) (result i32)))   ; 4 params!
(type $2 (func (param i32 i32 i32) (result i32)))       ; non-variadic, 3 params
```

The runtime calls it as `(i32, i32, i32) -> i32`
(`mulle_objc_implementation_t`). wasm `call_indirect` then traps.

This is wasm's variadic ABI, not something mulle-specific. A plain C

```c
double sum( int n, ...);
```

also becomes `(i32, i32) -> f64` — one parameter more than declared. Any
variadic function carries the hidden pointer.

**Why the `...` is pure overhead in mulle.** The send site already packs *all*
arguments, varargs included, into the `param` block:

```llvm
; [foo log:"%d %f %p", 7, 2.5, (void *) 0x1234]
%3 = alloca %union._u_args, align 8
%5 = getelementptr %struct.variadic_expr, ptr %3, i32 0, i32 0
store ptr @.str.1, ptr %5, align 8        ; fmt   @ 0
%6 = getelementptr inbounds i8, ptr %3, i32 4
store i32 7, ptr %6, align 4              ; int   @ 4
%7 = getelementptr inbounds i8, ptr %3, i32 8
store double 2.500000e+00, ptr %7, align 8 ; double @ 8
%8 = getelementptr inbounds i8, ptr %3, i32 16
store ptr inttoptr (i32 4660 to ptr), ptr %8, align 8 ; ptr @ 16
%9 = call ptr @mulle_objc_object_call(ptr %5, i32 sel, ptr %3)
```

The callee reads the same buffer through `mulle_vararg_start` /
`mulle_vararg_next_*`, and the offsets line up exactly:

```llvm
%14 = getelementptr %"struct.Foo::p.log:", ptr %13, i32 0, i32 0
%15 = getelementptr inbounds i8, ptr %14, i32 4     ; first vararg  @ 4
%18 = load i32,  ptr %17, align 4                  ; int    = 7
%20 = load double, ptr %19, align 8                ; double = 2.5
%22 = load ptr,    ptr %21, align 4                ; ptr    = 0x1234
```

So the metaabi vararg scheme is **ABI-independent and self-consistent**: caller
and callee both use natural C struct layout over `_param`. Nothing needs
`va_list`.

**Runtime trap, minimal repro** (`va_trap2.c`):

```c
typedef void *(*imp3_t)( void *, int, void *);
void *variadic_imp( void *self, int sel, void *param, ...) { return param; }
volatile imp3_t g_imp;

void *dispatch( void *self, int sel, void *param)
{
   return( g_imp( self, sel, param));   /* 3-arg call_indirect */
}
```

```
(type $2 (func (param i32 i32 i32 i32) (result i32)))   ; variadic_imp
...
RuntimeError: null function or function signature mismatch
```

That is the same error the real library showed after load.

**Impact.** Not a corner case. `MulleObjCStandardFoundation` has **15 variadic
method declarations and 14 implementations**, including:

```
+[NSString stringWithFormat:...]
-[NSString stringByAppendingFormat:...]
-[NSMutableString appendFormat:...]
+[NSArray arrayWithObjects:...]
-[NSArray initWithObjects:...]
-[NSMutableArray initWithObjects:...]
+[NSSet setWithObjects:...]
+[NSDictionary dictionaryWithObjectsAndKeys:...]
-[NSCoder encodeValuesOfObjCTypes:...]
```

Any app that prints a formatted string hits it immediately.

**Fix.** In codegen, emit method implementations as the fixed shape
`(ptr, i32, ptr) -> ptr` even when the source has `...`. The varargs already
live in `_param`; the function must not be variadic in LLVM. The `mulle_vararg_*`
macros keep working unchanged.

**Fix applied.** A method implementation is now always emitted as
`(ptr, i32, ptr) -> ptr`, `...` or not (`mulle-clang 20d5be620326`).
Verified by `test/NSInvocation` (33 tests, incl. `variadic-frame-types`) and by
the whole suite; on wasip1, `test-compiler-runtime/metaabi/metaabi-call.m`
(eight variadic class methods, incl. `void` and struct returns) passes.

`va_start` in a MetaABI method is now a hard error (`20d5be620326`), pointing at
`mulle_vararg_start`:

```
error: 'va_start' cannot be used in a mulle-objc MetaABI method;
       use 'mulle_vararg_start' instead
```

That is the right call: the varargs live in `_param`, so `va_start` would read
the target's varargs area instead.

If a method body uses `va_start`, it cannot compile against a non-variadic
function. Two options:
- reject `va_start` in a method with a clear diagnostic (it is already wrong
  today: it reads the wasm varargs area, not `_param`; no method in MulleObjC or
  Foundation uses it — they all use `mulle_vararg_start`), or
- map `va_start` in a method to `mulle_vararg_list_make( &_param-><last named> + sizeof)`.

**Effort.** ~½ day of codegen + compiler rebuild; the mechanism already exists.

---

### P5 — SUPERSEDED: TAO / TPS / FCS stay **on**, and must agree everywhere

Dropping them is the right call and is a build-config change, not a port.

`-fno-objc-tao` is honored by codegen; the load-info config word changes:

```llvm
; -fobjc-tao
{ i32 21, i32 7681, i32 0, i32 0, i32 16, ... }
; -fno-objc-tao
{ i32 21, i32 7681, i32 0, i32 0, i32 0,  ... }
```

The loader enforces agreement and aborts on a mismatch:

```
the runtime is compiled for thread affine objects -fobjc-tao,
but these objects are compiled -fno-objc-tao
```

**Requirement.** The native build's compile databases bake the flags in:
runtime is `-D__MULLE_OBJC_TAO__ -D__MULLE_OBJC_TPS__ -D__MULLE_OBJC_FCS__`
(40/40 sources), MulleObjC is `-fobjc-tao` (45/45). For wasm, rebuild **runtime,
runtime-startup and all objects from source** with one consistent set:

```
-fno-objc-tao   (and no __MULLE_OBJC_TPS__ / __MULLE_OBJC_FCS__ defines)
```

Do not mix a cached prebuilt runtime (TAO/TPS/FCS on) with wasm objects.

**Resolution.** They were *not* dropped. Keeping TAO/TPS/FCS on and building
every layer (runtime, runtime-startup, core, MulleObjC) from source with the
same flags is less work than re-validating the whole runtime without them, and
the wasm build is currently a source build anyway. The insight that survives is
the hard requirement: **one config word for the whole process**. Mixing a
prebuilt dependency with differently configured objects still aborts at load.

---

### P6 — FIXED: `setjmp`/`longjmp`, the flag is mandatory and `_longjmp` needed a guard

The IR looks the same with and without the flag — the rewrite happens at ISel.
Object symbols show it:

```
thrower compiled without -mllvm -enable-emscripten-sjlj:   U longjmp
thrower compiled with    -mllvm -enable-emscripten-sjlj:   U emscripten_longjmp
main compiled with       -mllvm -enable-emscripten-sjlj:   U __wasm_setjmp
                                                          U __wasm_setjmp_test
```

Without the flag the link fails with `undefined symbol: longjmp`. With it, the
round-trip works across functions and through an indirect call:

```
-O0 indirect call: caught=7
-O2 indirect call: caught=7
```

**`_longjmp` bug.** `mulle-objc-universe-exception.c:108`:

```c
#if defined( _WIN32) || defined( __linux__)
    longjmp( entry->buf, 1);
#else
    _longjmp( entry->buf, 1);
#endif
```

On wasm neither `_WIN32` nor `__linux__` is defined, so it picks `_longjmp`,
which Emscripten does not provide.

**Fix applied** (`mulle-objc-runtime/src/mulle-objc-universe-exception.c`):
`|| defined( __EMSCRIPTEN__) || defined( __wasm__)` added to the `longjmp`
branch. The `wasm_compat.h` shim is gone.

**Caveats.**
- Emscripten sjlj is a compiler lowering with a JS `invoke_*` shim per
  signature; exceptions get slower.
- `-fwasm-exceptions` (native wasm EH) is the alternative if browser support is
  acceptable.
- The runtime's `@try/@catch` path is compiled but not yet exercised
  end-to-end; the C round-trip is proven.

**Effort.** Flag is already integrated; `_longjmp` is one line. ½ day with tests.

**Status.** done. `-mllvm -enable-emscripten-sjlj` is in the driver and
`test/NSInvocation` plus the exception-related dirs exercise it.

---

### P7 — FIXED: `mulle-thread` needed a real single-threaded backend

```
warning: undefined symbol: tss_get (referenced by root reference)
Aborted(missing function: tss_get)
```

`mulle-thread` (now at `/home/src/srcO/mulle-concurrent/mulle-thread`) selects
the C11 backend in the Emscripten sysroot, but Emscripten does not provide
`tss_*`.

**Fix (single-threaded, recommended for a browser demo).** A 10-line shim over
`static void *g_tss[64]` was enough to run the toy app. The proper fix is a
single-thread backend in `mulle-thread` selected on
`__EMSCRIPTEN__ && !__EMSCRIPTEN_PTHREADS__`.

**Fix (real threads).** `-pthread` plus rebuilding runtime + core with
`-matomics -mbulk-memory`; browser needs `SharedArrayBuffer` and COOP/COEP.

**Fix applied.** `mulle-thread` grew a `single` backend
(`src/mulle-thread-single.{h,c}`), selected by CMake
(`-DMULLE_THREAD_BACKEND=auto|pthreads|c11|single`) and by the header when
`__wasm__`/`__EMSCRIPTEN__` is defined without pthread support. Two details
that cost time:

* TSS has to be a real function in a `.c` file over one global slot table.
  `static inline` in the header duplicates the table per translation unit, so
  every TU sees its own (empty) thread-local state.
* A mutex must still *remember* that it is locked. With `trylock` always
  returning 0, `-[NSCondition tryLock]` succeeded twice in a row and
  `test/NSConditionLock/nslocking` returned 2. The single backend therefore
  stores a flag and returns `EBUSY` on the second `trylock`. `lock` stays
  non-blocking (there is no other thread that could ever release it, so
  blocking would hang forever).

Tests that *create* a thread cannot pass on this backend: they are listed as
`<name>.skip.wasm32` (`NSThread/*`, `NSConditionLock/two-threads`,
`NSRecursiveLock/two-thread-stress`, `MulleObjCThreadSafe/tao-check-*`).

---

### P8 — FIXED: runtime-startup installed a libunwind stacktrace callback that aborts

```
Aborted(Unwind_GetIPInfo)
  at __Unwind_GetIPInfo
  at __Unwind_Backtrace
```

`MulleObjC-startup` installs `mulle_stacktrace_once`, which uses libunwind;
Emscripten stubs it and aborts. Worse, the stub runs *before* the actual error
message, so every failure on wasm only showed `Aborted(Unwind_GetIPInfo)`.

**Fix**: compile the callback out on wasm
(`MulleObjC-startup/src/MulleObjC-startup.m`, `#ifndef __wasm__`). The JS
runtime already prints a full wasm stack trace with function names:

```
at simple.exe.wasm._mulle_objc_universefoundationinfo_init (...)
at simple.exe.wasm.MulleObjCBang (...)
```

`mulle-testallocator` also links `mulle-stacktrace`, but only at trace level 4
(`=4`); the suite uses level 3, which never prints a trace.

---

### P9 — FIXED: `mulle_objc_reference_gdb_functions` is undefined

One of the 4 link-time undefined symbols. Supplied by `mulle-objc-debug`, not
the runtime library, so it is undefined until that library is linked. GDB is
meaningless in wasm.

With `-sERROR_ON_UNDEFINED_SYMBOLS=1` the link is now clean because
`mulle-objc-debug` is part of the craft order; no stub was needed.

---

### P10 — RETRACTED: `src/mulle-objc-breakpoint.c` *is* in `compile_commands.json`

The earlier build driver skipped some `.c` files; the file is in the database
and defines `mulle_objc_break_exception`. Not a project bug.

---

### P11 — the transpile path is not needed

Earlier this document recommended `--mulle-objc-emit-c --mulle-objc-portable-call`
as the wasm path. That was wrong.

- `LangOptions.def:336` describes `--mulle-objc-portable-call` as *"emit portable
  mulle_metaabi_object_call macro calls in **rewriter output**"*. Its only
  consumer is `lib/Frontend/Rewrite/RewriteMulleObjC.cpp` — it is a rewriter
  feature, with **no IR-codegen implementation**.
- The rewriter emits `void`-returning IMPs while the runtime invokes every IMP
  as `->void *`, so that path has its own `call_indirect` mismatch.
- The native ABI is already `(self, sel, param) -> ptr`; normalizing codegen
  (P1) is smaller and correct for every target.

The emitted-C experiments remain in `/tmp/opencode/wasmtest` but are not part of
the recommendation.

---

### P12 — FIXED: `getenv()` is always empty on the JS host

Emscripten starts the `ENV` library object out empty and only fills in
`USER/PATH/HOME/...`. `ENV` is *not* read from `Module.ENV` (it is not in
`INCOMING_MODULE_JS_API`, and passing `-sINCOMING_MODULE_JS_API=ENV` is
rejected with `invalid entry`). Consequence in a mulle program:

```
$ MULLE_OBJC_TRACE_ZOMBIE=YES ./deinitialize-once.exe
late _mulle_atinit call ... is late          # no trace, no pedantic exit
```

`MULLE_OBJC_PEDANTIC_EXIT`, `MULLE_OBJC_TRACE_*`, `MULLE_TESTALLOCATOR`,
`MULLE_OBJC_LOADER_...` — none of them had any effect, silently.

**Fix.** Link with a `--post-js` snippet that copies the host environment into
the library's `ENV` object:

```js
if( typeof process !== 'undefined' && process.env)
   Object.assign( ENV, process.env);
```

`post-js` runs after the library code (`var ENV = {}`) and before `run()`, so
`getenv()` sees it. In a browser this is a no-op (no `process`), the embedder can
set `Module.ENV` instead.

`cmake/wasm/node-env.js` + `--post-js "${POST_JS}"` in the linker driver.

---

### P13 — FIXED: without `-sEXIT_RUNTIME=1` there is no teardown at all

Emscripten's default is `EXIT_RUNTIME=0`: when `main()` returns, the runtime is
**not** shut down. No `atexit` handlers, no `__attribute__((destructor))`, no
stream flush. `-g -sEXIT_RUNTIME=1` is required, otherwise:

- `+deinitialize`/`+finalize` never run → `test/class/deinitialize-once` and
  `test/NSObject/readonly-property-finalize` lose their last lines,
- the autorelease pool installed at exit is never drained
  (`test/NSAutoreleasePool/@simple` misses `-dealloc`),
- buffered `printf` output can be lost entirely.

Note that `mulle-atexit` relies on a C destructor (`mulle_atexit_unload`), which
is exactly the thing that does not run with `EXIT_RUNTIME=0`. It also lives in
`libmulle-core-all-load.a` (never `libmulle-core.a`) — that is intentional and
matches Linux; the archive *must* be linked with `--whole-archive`, which
mulle-platform already does.

---

### P14 — FIXED: mulle-objc compiled an opaque struct as `{name=}`

For a forward-declared struct mulle-clang emits `^{_IO_FILE=}` — an empty member
list. `_mulle_objc_signature_supply_struct_typeinfo` treats the `=` as the start
of the members and then parses the closing `}` as a *member type*, producing one
bogus extra typeinfo. `mulle_objc_signature_fill_arginfos` then runs past
`infos[ count]`:

```
Assertion failed: p < &infos[ count],
at: mulle-objc-signature.c,938,mulle_objc_signature_fill_arginfos
```

This only shows up when a method takes such a struct (`test/NSInvocation/
struct-retain-FILE.m`, `FILE *`): on wasm glibc's `FILE` is opaque, on Linux it
is not. So wasm found a real parser bug.

**Fix** (`mulle-objc-runtime/src/mulle-objc-signature.c`, struct *and* union):
if the character after `=` is the closing `}`/`)`, there are no members.

---

### P15 — FIXED: mulle-test copies the executable but not its wasm sidecars

`test::cmake::run` builds in `kitchen/` and then `cp -p kitchen/<exe> ./<exe>`.
For the wasm target the executable is a launcher and the payload is
`<exe>.js` + `<exe>.wasm`, which stay in `kitchen/`. Result:

```
Error: Cannot find module '.../PROTOCOLCLASS/macro/macro.exe.js'
```

**Fix** in the driver: the generated launcher looks for `<name>.js` first next
to itself and then in a sibling `kitchen/` directory. (The alternative — making
the artifact a single self-contained node script — is possible but forces
`-sSINGLE_FILE=1`, which is wrong for browser deployment where a separately
cached `.wasm` is wanted.)

---

### P16 — genuine ILP32 output differences need per-platform goldens

mulle-test already supports `<name>.stdout.<platform>` (resolved by
`test::environment::r_get_test_datafile`), so these are data files, not code
changes:

| test | 64-bit | wasm32 | why |
| --- | --- | --- | --- |
| `NSInvocation/variadic-frame-types` | `10000000000` | `1410065408` | `unsigned long` is 32-bit |
| `NSRange/range` | `clamped: [9223372036854775807,0]` | `[2147483647,0]` | `NSNotFound` |
| `functions/c-functions` | `@encode(NSRange) 16 8` | `8 4` | `NSUInteger` is 32-bit |

`NSMethodSignature/invocation-size` is the same kind of difference, but it is
*not* a miscompile: the frame is rounded up to a multiple of five pointers
(`mulle_metaabi_sizeof_union`), which is 40 bytes on 64-bit and 20 on wasm32.
`void/void` is therefore 48 on x86-64 and 28 on wasm32 — the compiler's
constant and the runtime formula agree on both targets.

---

### P17 — FIXED: the driver dropped every `*.obj` input from the link

mulle-make/CMake name their objects `<name>.m.obj`, but the driver only
recognised `*.o` as link input:

```sh
      *.o|*.a|*.so|*.dylib|*.dll|*.wasm)
         inputs+=( "${arg}" )
```

Everything else fell through to the "compiler flags" bucket, which emcc never
sees. So the link got **no** object files at all. Two things kept this
invisible:

* `-sERROR_ON_UNDEFINED_SYMBOLS=0` turns the missing `main` into a silent
  success,
* the result is a perfectly valid `.wasm` that runs, calls no user code, prints
  nothing and exits 0.

Symptom was a test whose *stdout was empty* while `exit=0`
(`test/PROTOCOLCLASS/macro`, expected `1848`). Single-file tests were fine
because the driver compiles `<name>.m` itself into `${tmpdir}/n.o`, which *does*
match `*.o`; only multi-source tests (own `CMakeLists.txt`) and prebuilt
`.obj`/`.o` inputs broke.

**Fix**: add `*.obj` to the input pattern in
`cmake/wasm/mulle-clang-wasm32`. Also worth remembering: a wasm binary that
"runs" but has no `MyClass` string in it is a link that dropped its inputs, not
a runtime bug. `llvm-strings <exe>.wasm | grep MyClass` is a cheap smoke test.

**And**: the driver now links with `-sERROR_ON_UNDEFINED_SYMBOLS=1` (the
default), so the same mistake fails the link with `undefined symbol: main`
instead of producing an empty program. The whole suite links cleanly with it,
so there is no reason to keep the permissive setting.

---

### P18 — FIXED: C functions installed as IMPs must return `void *`

`call_indirect` in wasm type-checks the callee, so an IMP whose C signature is
not exactly

```c
void *(*)( void *, mulle_objc_methodid_t, void * )
```

traps with

```
RuntimeError: null function or function signature mismatch
```

On x86-64 the same code is UB-but-harmless: the rvalue is garbage and nobody
reads it. The generic dynamic-property accessors in `MulleDynamicObject.m` were
all declared `static void _MulleObject...Setter(...)`, i.e. wasm type
`(i32,i32,i32)->()`, while the call site uses type `(i32,i32,i32)->(i32)`.
Because wasm function pointers are *table indices*, the value looked plausible
too — `_MulleObjectStrdupSetterWillChange` was table entry `9`, and no amount of
staring at `imp=0x9` looked wrong.

Diagnosis aids (both cheap):

* `llvm-strings <exe>.wasm | grep -i setter` + the name section gives the
  callee, `llvm-objdump -d` gives `call_indirect <typeidx>`;
* a 40-line python reader for the `type`/`elem`/`name` sections prints the
  signature of any table slot (`/tmp/opencode/wasmtest/wasmtypes.py`).

**Fix**: every function that is installed as an IMP returns `void *` (usually
`return( NULL);` at the end, and wrappers `return( f( ...));`). Touched:

* `MulleObjC/src/class/MulleDynamicObject.m` — all `*Setter`,
  `*SetterWillChange`, `*Adder*`, `*Remover*`, `_MulleDynamicObjectValueGetter`
* `MulleObjC/src/class/MulleDynamicObject.h`, `MulleObject.h` — declared/inline
  counterparts
* `MulleObjC/src/class/NSValue.m` — `_MulleDynamicObjectRangeSetter*`

`MulleObjCStandardAlloc/Init/New/Dealloc/...` were already converted for the
same reason.

This is the C-side twin of problem P1: the *compiler* now emits one LLVM type
for every `-method`, but hand-written C installs IMPs too, and only wasm
enforces it.

---

### P19 — FIXED: a struct-returning IMP must return `_param`, not `NULL`

**Symptom.** `-[NSValue rangeValue]` (and any struct property) printed
`0 0` instead of `18 48`, with no error anywhere. The getter IMP was called and
did write the values into `_param`; the caller still read zero.

**Cause.** mulle's metaabi returns a struct through a five-pointer block: the
caller passes the block as `_param` and the IMP returns a pointer to it. The
generated caller does

```llvm
%call = call ptr %imp(ptr %self, i32 %sel, ptr %param)
%isnull = icmp eq ptr %call, null    ; nil receiver -> zero the result
```

so an IMP that returns `NULL` is indistinguishable from a message sent to `nil`,
and the value the IMP just wrote is discarded.

`_MulleDynamicObjectValueGetter` returned `NULL` when the value existed. It was
harmless on x86-64 because nothing checked the return there *and* the caller
read the struct from the stack slot it passed; on wasm the null check is
actually taken.

**Fix**: `return( _param);` after `[value getValue:_param]` (and `return( NULL)`
only for the "no value" case). Same rule for any other struct-returning IMP:
return the block you were given.

**Lesson**: "the IMP ran and wrote the right bytes" is not enough evidence. For
a struct return, watch the *return value* and the caller's nil check.

---

### P20 — WORKED AROUND: `_mulle_objc_universe_release` spins on the main thread

Not wasm-specific, but wasm (single-threaded) made it fatal:

```c
if( universe->config.wait_threads_on_exit || universe->config.pedantic_exit)
   if( mulle_thread_id() == _mulle_objc_universe_get_thread_id( universe))
      for(;;)
      {
         rc = retaincount;
         if( ! rc) break;            // waits for ZERO
         mulle_thread_yield();
      }
```

The main thread's *own* reference is part of the retain count, so a release
from the main thread while it holds one waits for a count that can never reach
zero. With pthreads the thread that was released still finishes and drops its
reference; on the `single` backend nothing ever runs, so
`-[NSThread mulleStart]` hung forever instead of reporting "thread creation
failed". The old `mulle_thread_yield` being a no-op makes it a hard spin.

Found by `test/NSThread/*`; worked around in `NSThread.m` (`mulleStart` no
longer releases the universe on the `mulle_thread_create` failure path, the
error is fatal anyway). The wait loop itself is still questionable
(`rc == 1` would be "all others are done") and deserves its own look, but that
is runtime behaviour on every platform, not a wasm port issue.

---

## 4. ILP32 and other concerns

wasm32 is ILP32; `target datalayout` confirms `p:32:32`, and every `ptr` is
`i32`. A build-time probe gave `ptr=4 long=4 size_t=4 long double=16`, versus
`ptr=8 long=8 size_t=8 long double=16` natively.

- **32-bit pointers.** Method/class ids are 32-bit already. Audit `(intptr_t)`
  and `%ld`/`%lu` format strings; Mulle supports 32-bit ARM, so this is probably
  fine but untested.
- **`long double`** is 16 bytes on both, so storage works. Encoding differs
  (binary128 vs x87 80-bit); the metaabi carries it as a blob. Add a conversion
  test.
- **Tagged pointers** are off (`no_tagged_pointer = 1`), so the tag-mask audit
  disappears. `MulleObjCTaggedPointer` must simply never run.
- **`mmap`/`mprotect`/signals**: zero uses in runtime + MulleObjC + mulle-core;
  the one `SIGSEGV` hit is a comment. Emscripten emulates `mmap` anyway.
- **`dlopen`/`dlsym`**: Windows-only, plus the debug trampoline in
  `mulle-objc-universe-fail.c`, which writes C and `dlopen`s it. Compile out.
- **`getenv`**: empty/undefined; the universe falls back to defaults. Only debug
  and dump paths use `fopen`.
- **Constructors**: `@llvm.global_ctors` is emitted and the native build already
  has `--whole-archive`/`-force_load` machinery; keep it alive in the wasm link.
- **Size**: the full stack linked to ~816 KB at `-O1`; expect 1–2 MB realistic.

---

## 5. What it actually took

| Milestone | Work | Status |
| --- | --- | --- |
| A. `libMulleObjC.a` for wasm32 | build target + flags | **done** |
| B. Toy ObjC app in node | single-thread backend, sjlj flag | **done** |
| C. Real MulleObjC runs in node | P1/P4 codegen, P18/P19 ABI, P5–P9 build/runtime | **done** (274 tests) |
| D. Browser-hosted | `ENVIRONMENT=web`, exports, no FS, size tuning | **not started** |
| E. Foundation on wasm | standard library is the usability line | **not started** |

Item by item, against the original estimate of 2–4 days for milestone C:

| Item | Estimate | Reality |
| --- | --- | --- |
| P5 consistent flags, rebuild stack | ½ day | kept TAO on; free |
| P6 sjlj integration + `_longjmp` guard | ½ day | 1 hour |
| P7 single-thread backend in `mulle-thread` | ½ day | 1 day (trylock semantics, TSS in a `.c`) |
| P8 stacktrace | 1 hour | 1 hour |
| P9 gdb stub | 5 minutes | 0 (already linked) |
| wasm32 toolchain in `mulle-sde` | 1–2 days | 2 days (driver, launcher, post-js env) |
| Test-suite port and debugging | 1–2 days | 3 days (P12/P13/P15/P17/P18/P19) |

The suite was indeed the honest unknown: it found six bugs, three of them
silent (P17, P18, P19). The next real milestone is **Foundation on wasm**, the
line between a runtime port and a language you can write programs in.

---

## 6. Recommendation

All of this is done, and it is worth recording what mattered:

1. **Fail loudly.** `-sERROR_ON_UNDEFINED_SYMBOLS=1` from day one: P17 was
   invisible because the link "succeeded" without user code. Likewise a test
   that exits 0 with empty stdout is a bug in the harness, not a pass.
2. **One ABI, everywhere.** Every IMP — compiler-generated or hand-written C —
   is `void *(*)(void *, mulle_objc_methodid_t, void *)` and struct-returning
   IMPs return `_param`. Enforce it in codegen and in review; only wasm will
   tell you.
3. **Fix the backend, not the project.** The single-thread backend lives in
   `mulle-thread` with a CMake switch, so `-DMULLE_THREAD_BACKEND=single`
   is testable on any platform and there are no per-project shims.
4. **Keep one config word.** TAO/TPS/FCS stay on for everyone; mixing layers
   built with different settings aborts at load.
5. **The test suite is the port.** Every remaining defect was found by running
   the real tests, not by reading code.

---

## 7. Open questions

1. **`va_start` in a method**: reject it with a diagnostic, or lower it against
   `_param`? Unresolved, but unused — the codebase uses `mulle_vararg_start`
   exclusively. Method IMPs are non-variadic now, so `va_start` in a method is
   already meaningless.
2. **Threads**: single-threaded browser build vs. real wasm threads
   (COOP/COEP, atomics rebuild). Decided for now: `single`, with
   `MULLE_THREAD_BACKEND=pthreads` available for a `-pthread` build.
3. **Exceptions**: Emscripten sjlj (portable, slower) vs. native wasm EH
   (`-fwasm-exceptions`, faster, browser constraints). Currently sjlj. The
   runtime's `@try/@catch` path is compiled but still not exercised
   end-to-end by a dedicated test.
4. **Standard library scope**: how much of Foundation must work before this
   counts as a usable implementation language?

---

## 8. Repro notes

The experiments are disposable. To reproduce what the driver does:

```sh
# 1. compile a class
mulle-clang --target=wasm32-unknown-unknown \
  --sysroot=/opt/emsdk/upstream/emscripten/cache/sysroot \
  -mllvm -enable-emscripten-sjlj \
  -isystem "$DEP/include" -I src -I src/generic -I src/class \
  -I src/function -I src/reflect -I src/protocol -I src/struct \
  -DDEBUG -DMULLE_OBJC_BUILD -DMULLE_OBJC_DEBUG_SUPPORT \
  -fobjc-tao -S -emit-llvm test/foo.m -o foo.ll

# 2. inspect the IMP signature
grep -E '^define.*@".*"' foo.ll

# 3. compile + link
mulle-clang --target=wasm32-unknown-unknown \
  --sysroot=/opt/emsdk/upstream/emscripten/cache/sysroot \
  -mllvm -enable-emscripten-sjlj \
  -isystem "$DEP/include" -DDEBUG -fobjc-tao \
  -c foo.m -o foo.o
emcc foo.o *.o -o foo.js -sERROR_ON_UNDEFINED_SYMBOLS=1 \
  -sENVIRONMENT=node,web -sALLOW_MEMORY_GROWTH=1 -sEXIT_RUNTIME=1 \
  --post-js cmake/wasm/node-env.js

# 4. run
node foo.js
```

Variadic reproducer (P4): `/tmp/opencode/wasmtest/va_trap2.c` — a 3-arg
`call_indirect` to a variadic function traps with
`null function or function signature mismatch`.

sjlj symbol check (P6):

```sh
mulle-clang --target=wasm32-unknown-unknown --sysroot=$SYS \
  -mllvm -enable-emscripten-sjlj -O0 -c thrower.c -o thrower.o
llvm-nm thrower.o | grep -E 'longjmp|sjlj'   # -> emscripten_longjmp
```

Native compile databases used as the flag source:

- `~/.mulle/var/cache/sde/MulleObjC-6cbb049d/kitchen/Debug/compile_commands.json`
- `.../kitchen/.craftorder/Debug/mulle__objc__runtime/compile_commands.json`
- `.../kitchen/.craftorder/Debug/mulle__core/compile_commands.json`
- `.../kitchen/.craftorder/Debug/mulle__core__all__load/compile_commands.json`

The first database uses `-fsyntax-only`; strip it (and the trailing `-o`, and
duplicate source tokens) before reusing the commands for real codegen.

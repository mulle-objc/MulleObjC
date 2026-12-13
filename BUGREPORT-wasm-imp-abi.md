# BUGREPORT: mulle-clang does not emit a uniform method-implementation ABI

## Summary

mulle-clang emits method implementations (`-im-` functions) with **three
different LLVM function types** depending on the Objective-C signature:

| method shape | emitted signature |
| --- | --- |
| `-(void) v` | `void (ptr, i32)` |
| `-(int) x` (no args, pointer-sized return) | `ptr (ptr, i32)` |
| `-(int) add:to:` (has args) | `ptr (ptr, i32, ptr)` |

The runtime invokes **every** implementation through exactly one type:

```c
// mulle-objc-runtime/mulle-objc-method.h:57
typedef void *(*mulle_objc_implementation_t)( void *,
                                              mulle_objc_methodid_t,
                                              void *);
```

so the only legal wasm shape is `(i32, i32, i32) -> i32`. Only the third row
matches.

The compiler is clearly *intending* the uniform form: it already packs ObjC
arguments into `*param` and returns non-pointer-sized values through an `rval`
buffer in `param`. The zero-argument and `void` rows are outliers from that
same ABI, not a different design.

Native x86-64/AArch64 hide this because their C calling convention is
permissive (missing/extra register arguments and an unused return register are
ignored). wasm does not: `call_indirect` validates the exact function type, so
dispatch traps with:

```
RuntimeError: null function or function signature mismatch
```

This is a latent ABI bug on any strict-ABI target. It blocks a wasm32 port.

## Environment

- Compiler: `mulle clang version 23.1.3.3`
  (`git@github.com:mulle-cc/mulle-clang-project.git 14d7bd93`)
- Target: `--target=wasm32-unknown-unknown`
- Sysroot: Emscripten 4.0.20 (`/opt/emsdk/upstream/emscripten/cache/sysroot`)
- Flags: `-fobjc-tao -O0`
- Runtime headers: `mulle-objc-runtime` (load-version 21)

## Reproducer

`minabi.m`:

```objc
#include <mulle-objc-runtime/mulle-objc-runtime.h>

@interface Foo
- (void) v;
- (int)  x;
- (int)  add:(int) a to:(int) b;
@end

@implementation Foo
- (void) v { }
- (int)  x { return 3; }
- (int)  add:(int) a to:(int) b { return a + b; }
@end
```

Emit IR:

```sh
mulle-clang --target=wasm32-unknown-unknown \
  --sysroot=/opt/emsdk/upstream/emscripten/cache/sysroot \
  -mllvm -enable-emscripten-sjlj \
  -isystem "$DEP/include" -DDEBUG -fobjc-tao \
  -O0 -S -emit-llvm minabi.m -o minabi.ll
```

```llvm
define internal void @"-[Foo v]"(ptr noundef nonnull %0, i32 noundef zeroext %1) #0 {
define internal ptr @"-[Foo x]"(ptr noundef nonnull %0, i32 noundef zeroext %1) #0 {
define internal ptr @"-[Foo add:to:]"(ptr noundef nonnull %0, i32 noundef zeroext %1,
                                     ptr noundef %2) #0 {
```

Compile to wasm and inspect the type section:

```sh
mulle-clang ... -O0 -c minabi.m -o minabi.o
wasm-dis minabi.o | grep '(type'
```

```wat
(type $0 (func (param i32 i32)))                    ; -[Foo v]      -> void
(type $1 (func (param i32 i32) (result i32)))       ; -[Foo x]      -> i32
(type $2 (func (param i32 i32 i32) (result i32)))   ; -[Foo add:to:] -> i32
```

Required by `mulle_objc_implementation_t`:

```wat
(type (func (param i32 i32 i32) (result i32)))      ; $2 only
```

## Expected

Every method implementation should be emitted as:

```llvm
define <ret> @"-[Class sel]"(ptr self, i32 sel, ptr param)
```

where `<ret>` is `ptr` for all methods (void methods return null), and `param`
is always present, even when unused. That is:

- `-(void) v`        → `ptr (ptr, i32, ptr)`  (unused `param`, `ret ptr null`)
- `-(int) x`         → `ptr (ptr, i32, ptr)`  (unused `param`)
- `-(int) add:to:`   → `ptr (ptr, i32, ptr)`  (already correct)

## Actual

- `-(void) v`        → `void (ptr, i32)`  — no `param`, and `void` return
- `-(int) x`         → `ptr (ptr, i32)`   — no `param`
- `-(int) add:to:`   → `ptr (ptr, i32, ptr)` — correct

## Evidence that the uniform form is intended

The compiler already does the hard part of the portable ABI. For a method with
arguments it emits an argument struct in `*param`:

```llvm
define internal ptr @"-[Foo add:to:]"(ptr %0, i32 %1, ptr %2) {
  %9  = getelementptr %"struct.Foo::p.add:to:", ptr %2, i32 0, i32 0
  %10 = getelementptr %"struct.Foo::p.add:to:", ptr %2, i32 0, i32 1
  ...
  %20 = inttoptr i32 %19 to ptr
  ret ptr %20
}
```

and for a non-pointer-sized return it uses `param` as an out-buffer:

```llvm
define internal ptr @"-[Foo d]"(ptr %0, i32 %1, ptr %2) {
  %8 = getelementptr %"struct.Foo::rval.d", ptr %2, i32 0, i32 0
  store double 1.500000e+00, ptr %8, align 8
  ret ptr %2
}
```

`-(long long)` and `-(NSRange)` take the same `(ptr, i32, ptr) -> ptr` shape.
So the ABI is already "arguments in `*param`, result is `ptr`". The zero-arg and
void cases simply fail to add the unused `param` slot and, for void, keep the
concrete `void` return.

## Related (same class, separate reports)

Two more places where the compiler declares a symbol differently from the
runtime, both invisible on native and fatal on wasm:

1. `mulle_objc_object_call` is declared `(ptr, i32) -> ptr` for zero-argument
   sends (`CGObjCMulleRuntime.cpp`, `getMessageSendNoParamFn`), but defined
   `(ptr, i32, ptr) -> ptr`. Emitted as two different wasm import types:
   ```
   wasm-ld: warning: function signature mismatch: mulle_objc_object_call
   >>> defined as (i32, i32) -> i32
   >>> defined as (i32, i32, i32) -> i32
   ```
2. `mulle_objc_loadinfo_enqueue_nofail` is emitted variadic
   (`FunctionType::get(voidTy, ptrTy, /*isVarArg=*/true)`) but defined fixed:
   ```
   wasm-ld: warning: function signature mismatch: mulle_objc_loadinfo_enqueue_nofail
   >>> defined as (i32, i32) -> void
   >>> defined as (i32)    -> void
   ```

## Suggested fix

In the mulle method codegen, always append `ParamPtrTy` to the method function
type and always use the `void *` return type, with `void` methods returning
null. Then drop `getMessageSendNoParamFn` and always emit the three-argument
`mulle_objc_object_call` (passing null when there is no argument block). Fix the
`loadinfo` `isVarArg` flag to `false`.

The change is mechanical: the argument block and `rval`-buffer machinery already
exists, so this is normalizing two shapes onto the third, not new ABI work.

## Impact

- Native: works today by ABI leniency; strictly speaking UB.
- wasm32: hard failure. Method dispatch traps at `call_indirect`, and the
  `object_call` / `loadinfo` symbols produce link-time signature mismatches.
- Any future target with a validated calling convention.

Not in scope for this report: threads (`tss_*`), exceptions (sjlj), and the
libunwind stacktrace callback, which are separate wasm-port items.

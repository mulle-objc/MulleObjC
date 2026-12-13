# BUGREPORT: variadic methods get a hidden 4th parameter on wasm

> **RESOLVED** in mulle-clang `20d5be620326` ("fix: emit variadic method
> implementations as fixed functions"). Verified on 2026-12-10 with the
> `23.1.3.3` build: `-[Foo log:]` now emits
> `define internal ptr @"-[Foo log:]"(ptr, i32, ptr)` with no `...`, the only
> remaining `...` in the IR being the real C `printf` call. `va_start` inside
> a MetaABI method is now a compile error:
>
> ```
> error: 'va_start' cannot be used in a mulle-objc MetaABI method;
>        use 'mulle_vararg_start' instead
> ```
>
> End-to-end proof: `test-compiler-runtime/metaabi/metaabi-call.m` has eight
> variadic *class* methods (`+ (void) returnVoidWithVA:(int), ...`,
> `+ (struct abc) returnStructWithVA:(int), ...`) and passes on wasm32-wasip1.
>
> Side effect worth knowing: `test-compiler-runtime/book/8/varargs-dispatch.m`
> and `book/9/varargs-complete-demo.m` still use `va_start` in method bodies
> and no longer compile. `book/` is not scanned by mulle-test (nested one
> directory level too deep), so the suite stays green, but those two files are
> now stale examples.

## Summary

mulle-clang emits a variadic Objective-C method implementation with a variadic
LLVM function type:

```llvm
define internal ptr @"-[Foo log:]"(ptr %self, i32 %sel, ptr %param, ...)
```

wasm's variadic ABI adds a hidden pointer parameter for the varargs area, so the
function lands in the type section as

```wat
(type (func (param i32 i32 i32 i32) (result i32)))
```

while the runtime invokes every implementation through exactly one type:

```c
// mulle-objc-runtime/mulle-objc-method.h
typedef void *(*mulle_objc_implementation_t)( void *,
                                              mulle_objc_methodid_t,
                                              void *);
```

i.e. `(i32, i32, i32) -> i32`. `call_indirect` therefore traps with
`RuntimeError: null function or function signature mismatch`.

The `...` is redundant in mulle: message sends already pack *all* arguments,
including the variadic ones, into the metaabi `param` block, and method bodies
read them with `mulle_vararg_start` / `mulle_vararg_next_*`. The implementation
must not be a C variadic function.

This is the same class of bug as the already-fixed "method implementations do
not share one LLVM type" report: a latent ABI problem that native targets hide
and wasm's validated calling convention exposes.

## Environment

- Compiler: `mulle clang version 23.1.3.3`
  (`git@github.com:mulle-cc/mulle-clang-project.git 5e711adedc`, includes the
  uniform-IMP fix)
- Target: `--target=wasm32-unknown-unknown`
- Sysroot: Emscripten 4.0.20 (`/opt/emsdk/upstream/emscripten/cache/sysroot`)
- Flags: `-fno-objc-tao -O0`
- Runtime headers: `mulle-objc-runtime` (load-version 21)

## Reproducer

`varmeth.m`:

```objc
#include <mulle-objc-runtime/mulle-objc-runtime.h>
#include <mulle-vararg/mulle-vararg.h>

@interface Foo
- (void) log:(char *) fmt, ...;
@end

@implementation Foo
- (void) log:(char *) fmt, ...
{
   mulle_vararg_list   args;

   mulle_vararg_start( args, fmt);
   printf( "%d %f %p\n",
           mulle_vararg_next_integer( args, int),
           mulle_vararg_next_fp( args, double),
           mulle_vararg_next_pointer( args, void *));
   mulle_vararg_end( args);
}
@end

void  call( Foo *foo)
{
   [foo log:"%d %f %p", 7, 2.5, (void *) 0x1234];
}
```

Emit IR:

```llvm
define internal ptr @"-[Foo log:]"(ptr noundef nonnull %0,
                                   i32 noundef zeroext %1,
                                   ptr noundef %2, ...) #0
```

Compile and inspect the type section:

```
(type $1 (func (param i32 i32 i32 i32) (result i32)))   ; -[Foo log:]
(type $2 (func (param i32 i32 i32) (result i32)))       ; non-variadic methods
```

The extra parameter is wasm's, not mulle's. A plain C function

```c
double sum( int n, ...);
```

also becomes `(i32, i32) -> f64` — one parameter more than declared.

## Why the variadic declaration is unnecessary

The send site packs everything into one struct and passes it as `param`:

```llvm
%3 = alloca %union._u_args, align 8
%5 = getelementptr %struct.variadic_expr, ptr %3, i32 0, i32 0
store ptr @.str.1, ptr %5, align 8          ; fmt    @ 0
%6 = getelementptr inbounds i8, ptr %3, i32 4
store i32 7, ptr %6, align 4                ; int    @ 4
%7 = getelementptr inbounds i8, ptr %3, i32 8
store double 2.500000e+00, ptr %7, align 8  ; double @ 8
%8 = getelementptr inbounds i8, ptr %3, i32 16
store ptr inttoptr (i32 4660 to ptr), ptr %8, align 8 ; ptr @ 16
%9 = call ptr @mulle_objc_object_call(ptr %5, i32 sel, ptr %3)
```

The callee walks the same buffer with the same alignment rules:

```llvm
%14 = getelementptr %"struct.Foo::p.log:", ptr %13, i32 0, i32 0
%15 = getelementptr inbounds i8, ptr %14, i32 4   ; first vararg  @ 4
%18 = load i32,  ptr %17, align 4                 ; int    = 7
%20 = load double, ptr %19, align 8               ; double = 2.5
%22 = load ptr,    ptr %21, align 4               ; ptr    = 0x1234
```

So `_param` is the complete argument block. The C `...` adds nothing except the
wasm hidden parameter.

## Runtime trap, minimal repro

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

## Expected

Method implementations are always emitted as the fixed shape:

```llvm
define ptr @"-[Class sel]"(ptr self, i32 sel, ptr param)
```

with no `...`, even when the source declaration has `...`. The varargs live in
`*param`.

## Actual

Variadic methods are emitted `(ptr, i32, ptr, ...)`, which becomes
`(i32, i32, i32, i32) -> i32` in the wasm type section.

## Impact

Not a corner case. `MulleObjCStandardFoundation` has 15 variadic method
declarations and 14 implementations, including core APIs:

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

Any app that formats a string hits the trap.

`MulleObjC` itself has no variadic methods (only variadic C functions), which is
why it gets as far as it does; the failure appears as soon as Foundation is
linked in.

## Suggested fix

In the mulle method codegen, do not make the implementation function variadic
when the method has `...`. Emit `(ptr, i32, ptr) -> ptr` and keep the argument
block in `param`. The existing `mulle_vararg_*` macros then work unchanged.

For a method body that calls `va_start`, either:

- reject it with a diagnostic — it is already wrong today, because `va_start`
  reads the wasm varargs area, not `_param`; or
- lower it to `mulle_vararg_list_make( &_param-><last named> + sizeof)`, which
  matches what the caller packed.

No method in `MulleObjC` or `MulleObjCStandardFoundation` uses `va_start`; they
all use `mulle_vararg_start`. So the first option is sufficient today.

## Impact summary

- Native: works, because an extra register/stack argument is ignored and no
  `va_start` is used.
- wasm32: hard failure at the first dispatch of a variadic method.
- Any target with a validated calling convention.

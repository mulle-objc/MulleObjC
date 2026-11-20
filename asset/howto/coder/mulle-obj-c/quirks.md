# Quirks

<!-- Keywords: objc, pitfalls, tao, thread-safe, lock, autorelease, singleton, class-cluster, forward, dealloc, finalize, variadic, vararg -->

## NSObject lifecycle

- `+dealloc` automatically writes `nil`/`NULL` into properties that have
  setters (from `src/class/NSObject.h` comment). Properties without setters are
  NOT zeroed — release them manually in `-dealloc`.
- Do NOT call `-retain` or `-release` outside of `-init`/`-dealloc` per style
  guide. Use `@property` setters for external ownership.
- `-finalize` runs before `-dealloc`. Release heavy resources there.
  Properties are zeroed in `-finalize`, so `-dealloc` should only handle
  non-property ivars (from `asset/howto/coder/object-management.md`).

## NSAutoreleasePool

- `NSAutoreleasePool` is a **root class**, NOT a subclass of NSObject.
  It is not even a `MulleObjCRuntimeObject` — you can't do much with it
  besides pool operations (from `src/class/NSAutoreleasePool.h`).
- Instance methods like `-init` or `-mulleNameUTF8String` on a pool object
  "wrap around" because of root-class behavior. Be careful.
- Pool objects are allocated with `stdlib` allocator, not the default
  allocator (avoids trace clutter).

## NSThread

- `+currentThread` crashes if the calling thread is not a MulleObjC thread.
  Use `MulleThreadGetCurrentThread()` (C function) to check first
  (from `src/class/NSThread.h`).
- NSThread is a 1:1 relationship to a `mulle_thread`. When the underlying
  thread dies, the NSThread is gone.
- Passing non-threadsafe objects to a thread via `NSInvocation` makes them
  **unusable in the caller thread** once the thread starts. The default TAO
  strategy may even remove them from the caller's autorelease pool.
- `-mulleJoin` returns the invocation and renders it no longer available from
  the NSThread. Do not call `-mulleJoin` on a detached thread.
- `-start` runs detached (legacy). Prefer `-mulleStart` + `-mulleJoin`.

## NSLock / NSRecursiveLock

- `NSLock` is **NOT** recursive — the same thread must not lock twice.
  Use `NSRecursiveLock` for reentrant scenarios (from `src/class/NSRecursiveLock.h`).
- `NSRecursiveLock` delegates to `mulle_thread_recursive_mutex_t` internally.

## @mixin Singletons

- Singletons are expected to be created via `+sharedInstance`, not `+alloc`.
  Using `+alloc` gives you a different instance (from
  `src/protocol/MulleObjCSingleton.h`).
- The mixin is inherited: adopt `MulleObjCSingleton` **once** in a class
  hierarchy. A subclass must not declare it again — a second adoption is an
  assertion failure, because a second copy of the mixin's `-finalize` would make
  teardown recurse forever. A subclass is its own singleton automatically.
- You cannot run `-mullePerformFinalize` on a singleton.
- If your singleton subclass overrides `+initialize` and also conforms to
  `MulleObjCClassCluster`, you MUST call `[super initialize]` or
  `MulleObjCSingletonMarkClassAsSingleton(self)`.

## @mixin Class clusters

- When you call `+alloc` on a class cluster, you get back a **retained
  placeholder**. In your `-init`, you must `[self release]` and return a
  concrete subclass instance (from `src/protocol/MulleObjCClassCluster.h`).
- If you override `+initialize`, call `MulleObjCClassMarkAsClassCluster(self)`.

## MulleDynamicObject

- `-isFullyDynamic` is a **non-thread-safe global** for performance reasons
  (from `src/class/MulleDynamicObject.h`). Only override with a category,
  never in a subclass.
- Only types `id`, `char *`, `NSInteger`, `NSUInteger`, and `void *` work
  without `NSValue`/`NSNumber` at runtime.
- You MUST NOT call `[super forward:]` to inherit dynamic forwarding. Use
  `_MulleDynamicObjectForward()` instead, then handle failures yourself.

## MulleObject (auto-locking)

- All instance methods on a `MulleObject` subclass with
  `MulleAutolockingObjectProtocols` are **automatically locked** with
  `NSRecursiveLock`. Mark methods that should skip locking with
  `MULLE_OBJECT_SKIP_AUTOLOCKING_METHOD` (which is `MULLE_OBJC_THREADSAFE_METHOD`).
- If a method raises an exception, the unlock code is NOT executed. Catch
  exceptions inside auto-locked methods.
- The class's inheritance value appears "broken" — this is the trick
  `MulleAutolockingObject` uses and can't be avoided
  (from `src/class/MulleObject.h`).

## Thread safety protocols

- **Never** test thread safety with `-conformsToProtocol:` — a class may be
  marked both `MulleObjCThreadSafe` and `MulleObjCThreadUnsafe` in its
  inheritance chain. The **last marker wins**. Use `-mulleIsThreadSafe` instead
  (from `src/protocol/MulleObjCProtocol.h`).
- Once a class is `< MulleObjCImmutable>` or `< MulleObjCValue>`, subclasses
  cannot become mutable again (protocols can't be removed). Plan the hierarchy
  accordingly.
- You CAN toggle between `MulleObjCThreadUnsafe` and `MulleObjCThreadSafe`
  over the inheritance chain.

## TAO (Thread Affinity & Ownership)

- Class objects have `thread_id == 0` (no thread affinity). TAO checks exit
  immediately for class methods. They are callable from any thread.
- Instance objects accessed from a different thread than the creating thread
  need `< MulleObjCThreadSafe>` conformance, or explicit
  `-mulleGainAccess`/`-mulleRelinquishAccess` calls.
- NSLock is `MulleObjCThreadSafe` but its underlying mutex must be usable
  from any thread.

## Forwarding

- Do **not** call `[super forward:]` — the forwarded selector is in `_cmd`
  and would be clobbered by a regular method call. Use
  `_mulle_objc_object_lookup_superimplementation_inline_nofail` with a
  precomputed superid instead (from `src/class/NSObject.h`).
- Use `mulle-objc-uniqueid` with `'<yourclassname>;forward:'` to create the
  superid, and register the `_mulle_objc_super` in the universe via a dummy
  `registerForwardSuper` method.

## Variadic method definitions

- In a variadic Objective-C method, use `mulle_vararg_list` and
  `mulle_vararg_start` / `mulle_vararg_next_object` / `mulle_vararg_end`
  instead of `va_list` and `va_start` / `va_arg` / `va_end`. The `va_list`
  form is not portable across runtimes and can warn or misread object
  arguments under mulle-objc.
- When forwarding a variadic call, name the `va_list` variant `varargList:`
  and the `mulle_vararg_list` variant `arguments:`. Keep both methods so
  callers remain portable.
- `mulle-vararg` is the authoritative interface; the wiki pages
  `Dealing-with-...-(variable-arguments)` and `Dealing-with-va_list-arguments`
  show the conversion.

## NSInvocation

- `NSInvocation` is variable-sized — `_storage` expands/contracts with MetaABI
  parameters (from `src/class/NSInvocation.h`).
- Subclasses that add properties must release them in `-dealloc` as
  `-finalize` does nothing for NSInvocation.
- A variadic `NSMethodSignature` can not size an invocation — it describes
  only the fixed parameters. `-mulleInvocationSize` is 0 for one and
  `+invocationWithMethodSignature:` returns `nil` accordingly. Do not "fix"
  that: the `nil` is what makes `-forward:` raise on a variadic selector
  instead of corrupting the call.
- To build an invocation for a variadic method anyway, construct the MetaABI
  parameter block yourself and pass its length to
  `NSInvocationCreateWithMetaABIFrameAndLength` (`mulle-vararg-builder.h` has
  the push macros). The block excludes `self` and `_cmd`, and the caller owns
  the layout.
- `-retainArguments` throws for variadic invocations — the tail types are not
  in the signature, so the runtime can not retain them. This is the one case
  where the rule below does not apply.
- Forwarding (as opposed to constructing) a variadic selector still raises.
  Use `forward:` for variadic *forwarding* within your own class instead.
- `-retainArguments` must be called explicitly when passing invocations to
  threads (from `src/class/NSThread.h`).

## @property (class, ...)

- The class-property lock is only initialized if the class (or a category)
  has at least one **non-dynamic** `@property (class, ...)`. If only dynamic
  category properties exist, adding a dummy non-dynamic class property
  `@property (class, assign) char _lockActivator;` activates the lock
  (from `asset/howto/coder/class-properties.md`).
- Do NOT call `[self lock]` on a class that has no non-dynamic class property
  — the mutex is dormant (depth = -1) and the call crashes.
- `atomic` is not supported in mulle-objc.

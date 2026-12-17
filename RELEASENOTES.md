## 0.32.2

* fix a race leak in `+[MulleObjCClassCluster alloc]`: when two threads cold-create the same class cluster placeholder, the thread that loses the publish race now frees the placeholder it allocated instead of leaking it

## 0.32.1

* fix `-mulleRemoveValueForKey:` to release the removed value like `-finalize` does; previously removed objects and `strdup`'ed strings leaked
* add `MulleDynamicObject/remove-value` as a regression test

## 0.32.0





* Document fetching mulle-core and mulle-core-all-load via CMake FetchContent in the README
* Correct the `_MulleDynamicObjectValueGetter` signature to show its `void *` return type in the API table of contents



* accessor void * return requires a 0.1.0 increment






* API documentation now covers the key-based accessors on dynamic objects: `mulleValueForKey:`, `mulleSetValue:forKey:` and `mulleRemoveValueForKey:`



* Remove the misplaced `MULLE_C_NO_RETURN` from the MulleObjCTAOFailureHandler function pointer typedef, where it applies to a type rather than a declaration, which gcc ignored with -Wattributes and clang silently accepted.
* Add the missing license header to mulle-objc-startup-private.inc.






feature: add key-based value access to dynamic objects

* new `-mulleValueForKey:`, `-mulleSetValue:forKey:` and `-mulleRemoveValueForKey:` on `MulleDynamicObject`, addressing the same storage and ownership rules as the generated property accessors
* dynamically synthesize accessor descriptors for properties with custom or renamed accessors, so such selectors resolve through forwarding
* fully-dynamic object forwarding is now always compiled in, no longer gated behind ``HAVE_FULLY_DYNAMIC_MULLE_DYNAMIC_OBJECT``
* `MulleObjCSingleton` is now inherited down the hierarchy: adopt the mixin once and subclasses are automatically their own singletons
* a second `MulleObjCSingleton` adoption in a hierarchy is reported through the internal inconsistency handler instead of an `assert`, so it fires in Debug, Release and coverage builds alike
* fix Release (non-TAO) builds aborting in `-[MulleObject initNoLock]` and `popStandardInvocation` by guarding the TAO-only object header setter
* fix `NSInvocation` creation for zero-argument selectors, which no longer write into a nonexistent argument slot
* **BREAKING** the universe configuration `setup` callback now returns `struct `_mulle_objc_universefoundationinfo` *` instead of `void`


## 0.31.0


* API documentation now covers the key-based accessors on dynamic objects: `mulleValueForKey:`, `mulleSetValue:forKey:` and `mulleRemoveValueForKey:`



* Remove the misplaced `MULLE_C_NO_RETURN` from the MulleObjCTAOFailureHandler function pointer typedef, where it applies to a type rather than a declaration, which gcc ignored with -Wattributes and clang silently accepted.
* Add the missing license header to mulle-objc-startup-private.inc.






feature: add key-based value access to dynamic objects

* new `-mulleValueForKey:`, `-mulleSetValue:forKey:` and `-mulleRemoveValueForKey:` on `MulleDynamicObject`, addressing the same storage and ownership rules as the generated property accessors
* dynamically synthesize accessor descriptors for properties with custom or renamed accessors, so such selectors resolve through forwarding
* fully-dynamic object forwarding is now always compiled in, no longer gated behind ``HAVE_FULLY_DYNAMIC_MULLE_DYNAMIC_OBJECT``
* `MulleObjCSingleton` is now inherited down the hierarchy: adopt the mixin once and subclasses are automatically their own singletons
* a second `MulleObjCSingleton` adoption in a hierarchy is reported through the internal inconsistency handler instead of an `assert`, so it fires in Debug, Release and coverage builds alike
* fix Release (non-TAO) builds aborting in `-[MulleObject initNoLock]` and `popStandardInvocation` by guarding the TAO-only object header setter
* fix `NSInvocation` creation for zero-argument selectors, which no longer write into a nonexistent argument slot
* **BREAKING** the universe configuration `setup` callback now returns `struct `_mulle_objc_universefoundationinfo` *` instead of `void`


### 0.30.2


* fix Release (non-TAO) builds aborting in `-[MulleObject initNoLock]` and `popStandardInvocation`: guard the TAO-only object header setter with `MULLE_OBJC_TAO_OBJECT_HEADER`
* add `test/MulleObject/70-lockless` covering `+locklessObject` / `-initNoLock`
* add `test/MulleProxy` covering proxy creation, forwarding, locking and introspection (MulleProxy.m 0% -> ~74%)
* add `test/NSRange/range` covering the NSRange helper API (NSRange.c 0% -> ~86%)
* report a double `MulleObjCSingleton` adoption through the internal inconsistency handler instead of an `assert`, so it fires in Debug, Release and coverage builds alike





* verify readonly `retain` and `copy` object properties are cleared by `-finalize`, even when a class has only readonly properties
* verify ``_Nonnull`` `copy` C string properties are cleared through their ivar, since they have no setterclear bit
* verify `-copyWithAllocator:` duplicates `copy` C string properties and copies `copy` object properties into the target allocator
* verify the standard `-finalize` frees setterclear `copy` C string properties








* Add MulleObjCObjectSetDuplicatedUTF8String to the API table of contents
* Note in MulleObjCIvar.h that passing NULL frees the stored string



* Verify `@signature` and `instanceMethodSignatureForSelector:` agree on argument count, invocation offsets, and natural sizes for the same method
* Guards against the 64 bit ``_cmd`` `natural_size` mismatch that could overflow the stack in NSInvocation



feature: add variadic NSInvocation support via caller-supplied parameter blocks

* new `NSInvocationCreateWithMetaABIFrameAndLength` C function builds an invocation for a variadic method from a caller-constructed MetaABI parameter block, since the method signature cannot size the variadic tail
* `+invocationWithMethodSignature:` deliberately still returns `nil` for variadic signatures, preserving `-forward:` fail-closed behavior instead of corrupting the call
* `MulleObjCPropertyClearMode` replaces the `BOOL clearReadOnly` argument of ``_MulleObjCInstanceClearProperties`;` **BREAKING** for direct callers of that function
* new `MulleObjCPropertyClearOnlyReadOnly` mode and ``_MulleObjCInstanceClearPropertyOnlyReadOnly`` clear only readonly properties
* `MulleObject` now implements `-finalize` to clear its readonly properties on teardown
* added variadic-frame test coverage across all promoted type classes and cardinalities



* constant objects will not be added to the autoreleasepool anymore

## 0.30.1

* fix for classclusters using +instance


## 0.30.0


feature: add standard named method implementations with `@method_implementation` support

* new MulleObjCStandardImplementation module providing canonical implementations for +alloc, +new, -init, -autorelease, -dealloc, -finalize, -release, -retain, -retainCount and -self
* new `@method_implementation` directive lets classes opt into standard implementations by name instead of writing inline bodies
* fast-path dispatch (e.g. +instance) now calls inline standard implementations via a class implementation mask for zero overhead
* standard implementations are single-sourced: the public named functions delegate to the same inline core, so custom overrides and the fast path stay in sync



* split `_mulle_objc_thread_resignas_universethread` so config/TSS, global ABA and universe-release steps peel in strict LIFO order, preventing a NULL-deref/SIGSEGV when universe teardown runs on the releasing thread


## 0.29.0




* ``NS_ENUM_PARSE_STRICT`` now covered for unknown values, NULL input, and NULL table keys
* forward property verify no double-forward callback during object deallocation



* **NSValue** is now part of MulleObjC instead of MulleFoundation
* the default allocator gets an aba callback (used to be only the runtime did aba)
* uses the new  for NSRecursiveLock (code was migrated to mulle-thread)

* **BREAKING** NSInvocation redesign

* **BREAKING** NSMethodSignature redesign, support for @signature()
* faster invocation through better code

* Now with @mixin instead of protocolclass
* NSInvocation now can have an IMP


* share lock code rewritten for MulleObject

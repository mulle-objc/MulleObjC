# Debugging MulleObjC code

<!-- Keywords: debug, tao, breakpoint, dump, autorelease-pool, thread, gdb -->

Pool dump, TAO failure, or retain/release doubt? Use the local hooks.

## Debugging facilities

### Autorelease pool dump

From `src/class/NSAutoreleasePool.h`:

```c
MulleObjCDumpAutoreleasePoolsToFile( char *filename);
MulleObjCDumpAutoreleasePoolsToFileIndexed( char *filename);
MulleObjCDumpAutoreleasePoolsToFILEWithOptions( FILE *fp, int indexed);
unsigned long   MulleObjCDumpAutoreleasePoolsFrame( void);
```

Call from a breakpoint when all threads are stopped. Produces CSV suitable for
import into sqlite. The `pooldump_script.sql` in `test/NSAutoreleasePool/`
shows post-processing queries.

### TAO failure handler

From `src/class/NSThread.h`:

```c
MulleObjCTAOFailureHandler *handler = MulleObjCGetTAOFailureHandler();
MulleObjCSetTAOFailureHandler( myHandler);   // must not return
MulleObjCTAOLogAndFail( obj, osThreadId, desc);  // default logger
```

Override to capture wrong-thread access in tests instead of aborting.

### Singleton ephemeral mode

Set the environment variable `MULLE_OBJC_EPHEMERAL_SINGLETON` (or
`MULLE_OBJC_TRACE_ZOMBIE`, which the test harness sets). In ephemeral mode the
singleton instance is kept in a global table instead of the class, so it can be
released and recreated between test runs; `+sharedInstance` still returns the
same instance as long as that ephemeral entry is alive.

Note: `MulleObjCSingletonSetEphemeral()` is declared in
`src/protocol/MulleObjCSingleton.h` but is currently not
implemented; use the environment variable.

### Debug dump of universe

```c
mulle_objc_universe_dotdump_to_directory( universe, ".");
```

From `test/MulleObjCSingleton/singleton.m`. Generates DOT files of the class
hierarchy.

### NSDebug functions

From `src/function/NSDebug.h`:

```c
MulleObjCDotdumpInfraHierarchy( "Foo");
MulleObjCDotdumpMetaHierarchy( "Foo");
```

From `test/NSObject/object.m`.

## Thread diagnostics

- `MulleThreadGetCurrentOSThreadId()` — raw OS thread ID
- `MulleThreadObjectGetOSThreadId(thread)` — thread ID for an NSThread object
- `+mulleIsMainThread` / `+mulleIsMultiThreaded` — query state

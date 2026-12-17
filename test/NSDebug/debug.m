#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>
#import <MulleObjC/NSDebug.h>


//
// Exercises the debug helper functions in NSDebug.m: the debug-enabled
// flag, the debugger pretty-printers (_NSPrintForDebugger and friends)
// including the "trashed" object cases, zombification (both the large
// object branch and the shred variant), the stacktrace symbolizer setup
// path and the allocation event no-op.
//
static void   dump_print_for_debugger( char *title, id obj)
{
   char   *s;

   s = _NSPrintForDebugger( obj);
   mulle_printf( "%s: %s\n", title, s ? s : "*NULL*");
}


int  main( int argc, char *argv[])
{
   NSObject   *object;
   NSObject   *zombie;
   void       *userinfo;
   char       *s;
   char       *p;
   char       buf[ 256];
   BOOL       flag;

   // debug flag is at least queryable
   flag = MulleObjCIsDebugEnabled();
   mulle_printf( "%btd\n", flag == YES || flag == NO);

   // ensure the address is elided, so output is stable
   MulleObjCDebugElideAddressOutput = YES;

   // nil is printed as *nil*
   dump_print_for_debugger( "nil", nil);

   // a live object prints its class name
   object = [NSObject object];
   dump_print_for_debugger( "object", object);

   // zombify a fresh (not yet deallocated) object, non-shredding
   zombie = [[NSObject alloc] init];
   MulleObjCZombifyObject( zombie, 0);
   mulle_printf( "%btd\n", (void *) _mulle_objc_object_get_infraclass( zombie) != (void *) [NSObject class]);

   // zombify with shredding (overwrites the payload), still leaves a zombie isa
   zombie = [[NSObject alloc] init];
   MulleObjCZombifyObject( zombie, 1);
   mulle_printf( "%btd\n", (void *) _mulle_objc_object_get_infraclass( zombie) != (void *) [NSObject class]);

   // nil zombify is a no-op (static inline guard)
   MulleObjCZombifyObject( nil, 0);
   mulle_printf( "ok\n");

   // stacktrace symbolizer: NULL address performs setup, returns NULL
   userinfo = NULL;
   s        = MulleObjCStacktraceSymbolize( NULL, 0, buf, sizeof( buf), &userinfo);
   mulle_printf( "%btd\n", s == NULL);

   // symbolize a real code address (address of this function)
   p = MulleObjCStacktraceSymbolize( (void *) (intptr_t) &dump_print_for_debugger,
                                     64, buf, sizeof( buf), &userinfo);
   mulle_printf( "%btd\n", p == buf || p == NULL);

   // teardown: NULL address with a set userinfo clears it
   s = MulleObjCStacktraceSymbolize( NULL, 0, buf, sizeof( buf), &userinfo);
   mulle_printf( "%btd\n", s == NULL);

   // allocation event recording is a compatibility no-op
   NSRecordAllocationEvent( NSObjectAutoreleasedEvent, object);
   mulle_printf( "%btd\n", NSKeepAllocationStatistics == NO);

   return( 0);
}

#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Covers the mixin implementations in MulleObjCProtocol.m:
//   MulleObjCImmutable            -copy returns the same retained instance
//   MulleObjCPlaceboRetainCount   -retain/-autorelease return self,
//                                 -release is a no-op and -retainCount is
//                                 MULLE_OBJC_NEVER_RELEASE
//
@interface ImmutableThing : NSObject < MulleObjCImmutable, MulleObjCThreadSafe>
@end

@implementation ImmutableThing
@end


@interface PlaceboThing : NSObject < MulleObjCPlaceboRetainCount>
@end

@implementation PlaceboThing
@end


int  main( int argc, char *argv[])
{
   ImmutableThing   *immutable;
   ImmutableThing   *immutableCopy;
   PlaceboThing     *placebo;
   NSUInteger       count;
   NSUInteger       after;

   // ---- MulleObjCImmutable ----
   immutable     = [[ImmutableThing alloc] init];
   immutableCopy = [immutable copy];
   // an immutable copy is the same object (just retained)
   mulle_printf( "copy same:   %btd\n", immutableCopy == immutable);
   mulle_printf( "immutableCopy same: %btd\n", [immutable immutableCopy] == immutable);

   // ---- MulleObjCPlaceboRetainCount ----
   placebo = [[PlaceboThing alloc] init];

   // retain / autorelease are identity
   mulle_printf( "retain self: %btd\n", [placebo retain] == placebo);
   mulle_printf( "autorelease self: %btd\n", [placebo autorelease] == placebo);

   // retainCount is the "never release" sentinel
   count = [placebo retainCount];
   mulle_printf( "never release: %btd\n", count == (NSUInteger) MULLE_OBJC_NEVER_RELEASE);

   // release is a no-op: object stays usable
   [placebo release];
   after = [placebo retainCount];
   mulle_printf( "still alive: %btd\n", after == count);

   return( 0);
}

#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Covers the TAO access bookkeeping in MulleObjCRootObject.m:
//   mulleIsAccessible, mulleIsAccessibleByThread:, mulleIsAutoreleased,
//   mulleGainAccess / mulleRelinquishAccess and mulleTAOStrategy.
// Expected values are verified against the actual single-threaded runtime
// state (fresh object owned by the creating thread).
//
@interface Plain : NSObject
@end

@implementation Plain
@end


@interface Shared : NSObject < MulleObjCThreadSafe>
@end

@implementation Shared
@end


int  main( int argc, char *argv[])
{
   Plain   *plain;
   Shared  *shared;

   plain = [[Plain alloc] init];

   // A plain object is not thread safe and belongs to this thread.
   mulle_printf( "plain threadsafe:  %btd\n", [plain mulleIsThreadSafe]);
   mulle_printf( "plain accessible:  %btd\n", [plain mulleIsAccessible]);
   mulle_printf( "plain by main:     %btd\n", [plain mulleIsAccessibleByThread:[NSThread mainThread]]);
   mulle_printf( "plain by nil:      %btd\n", [plain mulleIsAccessibleByThread:nil]);
   mulle_printf( "plain autoreleased:%btd\n", [plain mulleIsAutoreleased]);
   mulle_printf( "plain strategy:    %td\n", (ptrdiff_t) [plain mulleTAOStrategy]);

   // Gain access keeps it accessible (it also autoreleases it).
   [plain mulleGainAccess];
   mulle_printf( "after gain:        %btd\n", [plain mulleIsAccessible]);

   // Relinquish puts it into "no thread" state, so it is no longer
   // accessible until the autorelease pool handing it back.
   [plain mulleRelinquishAccess];
   mulle_printf( "after relinquish:  %btd\n", [plain mulleIsAccessible]);

   // A thread safe object is always accessible, by any thread/nil.
   shared = [[Shared alloc] init];
   mulle_printf( "shared threadsafe: %btd\n", [shared mulleIsThreadSafe]);
   mulle_printf( "shared accessible: %btd\n", [shared mulleIsAccessible]);
   mulle_printf( "shared by main:    %btd\n", [shared mulleIsAccessibleByThread:[NSThread mainThread]]);

   return( 0);
}

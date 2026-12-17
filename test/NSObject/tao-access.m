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

   // Relinquish adds the transfer retain and pulls the object from the
   // pool. Without TAO (the default for released compilers) there is no
   // thread affinity to clear, so it stays accessible.
   [plain mulleRelinquishAccess];
   mulle_printf( "after relinquish:  %btd\n", [plain mulleIsAccessible]);

   // Hand it back to this thread: gainAccess autoreleases the transfer
   // retain, which the pool releases again when it drains.
   [plain mulleGainAccess];

   // A thread safe object is always accessible, by any thread/nil.
   shared = [Shared instance];
   mulle_printf( "shared threadsafe: %btd\n", [shared mulleIsThreadSafe]);
   mulle_printf( "shared accessible: %btd\n", [shared mulleIsAccessible]);
   mulle_printf( "shared by main:    %btd\n", [shared mulleIsAccessibleByThread:[NSThread mainThread]]);

   return( 0);
}

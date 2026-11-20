#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// +locklessObject and -initNoLock reach for the TAO object header setter
// directly. Without -fobjc-tao that setter is a hard abort(), so merely
// creating and using a lockless object used to kill Release builds at
// startup (see BUGREPORT-release-abort-tao-object-header.md).
//
// This test makes sure a lockless object can be created, is accessible from
// the current thread and actually works. It runs in Debug (TAO) and -
// importantly - in a non-TAO build, where the header setter must compile to
// nothing instead of aborting.
//
@interface A : MulleObject < MulleAutolockingObjectProtocols>

- (int) value;

@end


@implementation A

- (int) value
{
   return( 1848);
}

@end


static void   print_bool( BOOL flag)
{
   mulle_printf( "%s\n", flag ? "YES" : "NO");
}


int  main( int argc, char *argv[])
{
   A    *a;
   A    *b;
   int  rc;

   a = [A locklessObject];
   print_bool( a != nil);
   print_bool( [a isKindOfClass:[A class]]);
   // reachable from the thread that created it
   print_bool( [a mulleIsAccessible]);

   // and it must actually work
   rc = [a value];
   mulle_printf( "%d\n", rc);

   // the designated initializer path directly
   b = [A instantiate];
   b = [b initNoLock];
   print_bool( b != nil);
   print_bool( [b mulleIsAccessible]);
   mulle_printf( "%d\n", [b value]);

   return( 0);
}

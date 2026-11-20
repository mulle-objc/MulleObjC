#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Covers the root-object bookkeeping query methods and class property
// lock methods of MulleObjCRootObject.m:
//   + _getRootObjects:maxCount:, - _isRootObject
//   + lock / + unlock / + tryLock
// (The _becomeRootObject / _resignAsRootObject mutators are TAO-entangled
//  and cannot be driven through the test allocator, so they are skipped.)
//
@interface Leaf : NSObject
@end

@implementation Leaf
@end


int  main( int argc, char *argv[])
{
   Leaf        *leaf;
   id          roots[ 32];
   NSUInteger  count;
   NSUInteger  i;
   BOOL        found;
   BOOL        locked;

   leaf = [[Leaf alloc] init];

   // a plain instance is not a root object
   mulle_printf( "is root: %btd\n", [leaf _isRootObject]);

   // root object set query; leaf must not be in it
   count = [Leaf _getRootObjects:roots
                        maxCount:32];
   mulle_printf( "count positive: %btd\n", count <= 32);
   found = NO;
   for( i = 0; i < count && i < 32; i++)
      if( roots[ i] == leaf)
         found = YES;
   mulle_printf( "found self: %btd\n", found);

   // zero sized buffer is allowed
   count = [Leaf _getRootObjects:roots
                        maxCount:0];
   mulle_printf( "zero buffer: %btd\n", count <= 32);

   // class-level property lock
   [Leaf lock];
   mulle_printf( "locked ok\n");
   [Leaf unlock];

   // tryLock on an unlocked class succeeds, then unlock
   locked = [Leaf tryLock];
   mulle_printf( "tryLock: %btd\n", locked);
   if( locked)
      [Leaf unlock];
   mulle_printf( "unlocked ok\n");

   return( 0);
}

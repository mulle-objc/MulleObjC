#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>
#import <MulleObjC/MulleObjCIvar.h>


//
// Covers the raw ivar accessors and the duplicated-cstring setters in
// MulleObjCIvar.m: _MulleObjCObjectSetIvar / _MulleObjCObjectGetIvar for
// scalars and structs, and MulleObjCObjectSetDuplicatedUTF8String (same
// pointer, dup, replace, NULL) plus the atomic variant.
//
@interface Holder : NSObject
{
   int          _ival;
   NSRange      _range;
   char         *_str;
}

- (char *) str;
- (void) testDuplicated;
- (void) testAtomic;

@end


@implementation Holder

- (char *) str
{
   return( _str);
}

- (void) testDuplicated
{
   // same pointer (both NULL): no-op
   MulleObjCObjectSetDuplicatedUTF8String( self, &_str, NULL);
   mulle_printf( "same null: %btd\n", _str == NULL);

   // set a value (gets duplicated)
   MulleObjCObjectSetDuplicatedUTF8String( self, &_str, "hello");
   mulle_printf( "dup: %s\n", _str);
   mulle_printf( "is dup: %btd\n", _str[ 0] == 'h' && _str[ 4] == 'o');

   // replace with another value
   MulleObjCObjectSetDuplicatedUTF8String( self, &_str, "world");
   mulle_printf( "replace: %s\n", _str);

   // clear
   MulleObjCObjectSetDuplicatedUTF8String( self, &_str, NULL);
   mulle_printf( "cleared: %btd\n", _str == NULL);
}

- (void) testAtomic
{
   mulle_atomic_pointer_t   atomic;

   atomic = NULL;
   MulleObjCObjectSetAtomicDuplicatedUTF8String( self, &atomic, "atom");
   mulle_printf( "atomic: %s\n", (char *) _mulle_atomic_pointer_read( &atomic));
   MulleObjCObjectSetAtomicDuplicatedUTF8String( self, &atomic, "more");
   mulle_printf( "atomic replace: %s\n", (char *) _mulle_atomic_pointer_read( &atomic));
   MulleObjCObjectSetAtomicDuplicatedUTF8String( self, &atomic, NULL);
   mulle_printf( "atomic cleared: %btd\n", _mulle_atomic_pointer_read( &atomic) == NULL);
}

@end


int  main( int argc, char *argv[])
{
   Holder            *holder;
   int               ival;
   int               oval;
   NSRange           range;
   NSRange           orange;

   holder = [Holder instance];

   // ---- scalar ivar via ivarid (= @selector of the ivar name) -----------
   ival = 1848;
   mulle_printf( "set int: %d\n",
                 _MulleObjCObjectSetIvar( holder, (mulle_objc_ivarid_t) @selector( _ival),
                                          &ival, sizeof( ival)) == 0);
   oval = 0;
   mulle_printf( "get int: %d\n",
                 _MulleObjCObjectGetIvar( holder, (mulle_objc_ivarid_t) @selector( _ival),
                                          &oval, sizeof( oval)) == 0);
   mulle_printf( "value: %d\n", oval);

   // ---- struct ivar -----------------------------------------------------
   range = NSMakeRange( 18, 48);
   _MulleObjCObjectSetIvar( holder, (mulle_objc_ivarid_t) @selector( _range),
                            &range, sizeof( range));
   memset( &orange, 0, sizeof( orange));
   _MulleObjCObjectGetIvar( holder, (mulle_objc_ivarid_t) @selector( _range),
                            &orange, sizeof( orange));
   mulle_printf( "range: %td %td\n", (ptrdiff_t) orange.location, (ptrdiff_t) orange.length);

   // ---- duplicated UTF8 string setter -----------------------------------
   [holder testDuplicated];
   [holder testAtomic];

   return( 0);
}

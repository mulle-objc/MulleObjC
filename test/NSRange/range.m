#import <MulleObjC/MulleObjC.h>


// cover the many small NSRange helpers that concentrate in NSRange.h/.c
static void   print_range( char *label, NSRange range)
{
   mulle_printf( "%s [%td,%td]\n", label, (ptrdiff_t) range.location, (ptrdiff_t) range.length);
}


int   main( void)
{
   NSRange   a;
   NSRange   b;
   NSRange   r;
   NSRange   sub[ 2];

   a = NSRangeMake( 3, 4);          // 3,4,5,6
   b = NSRangeMake( 10, 2);         // 10,11

   print_range( "a:", a);
   print_range( "b:", b);
   mulle_printf( "a.location %td\n", (ptrdiff_t) NSRangeGetLocation( a));
   mulle_printf( "a.length %td\n", (ptrdiff_t) NSRangeGetLength( a));
   mulle_printf( "a.max %td\n", (ptrdiff_t) NSRangeGetMax( a));

   mulle_printf( "a contains 5: %btd\n", NSRangeContainsLocation( a, 5));
   mulle_printf( "a contains 7: %btd\n", NSRangeContainsLocation( a, 7));
   mulle_printf( "a == a: %btd\n", NSRangeEqualToRange( a, a));

   print_range( "union:", NSRangeUnion( a, b));
   print_range( "intersect:", NSRangeIntersect( a, b));

   // overlapping ranges
   print_range( "combine:", MulleObjCRangeCombine( a, NSRangeMake( 5, 3)));
   mulle_printf( "combinable: %btd\n", MulleObjCRangeIsCombinableRange( a, NSRangeMake( 5, 3)));
   mulle_printf( "not combinable: %btd\n", MulleObjCRangeIsCombinableRange( a, b));

   mulle_printf( "compare a<b %d\n", (int) MulleObjCRangeCompare( a, b));
   mulle_printf( "compare a==a %d\n", (int) MulleObjCRangeCompare( a, a));
   mulle_printf( "pcompare a<b %d\n", (int) MulleObjCRangePointerCompare( &a, &b));

   // intersects (length of intersection is the discriminator)
   mulle_printf( "intersects: %btd\n", MulleObjCRangeIntersectsRange( a, NSRangeMake( 6, 4)));
   mulle_printf( "no intersect: %btd\n", MulleObjCRangeIntersectsRange( a, b));

   print_range( "full:", MulleMakeFullRange());

   // subtract
   MulleObjCRangeSubtract( NSRangeMake( 0, 10), NSRangeMake( 3, 2), sub);   // 0,3 and 5,5
   print_range( "sub0:", sub[ 0]);
   print_range( "sub1:", sub[ 1]);

   // insert
   MulleObjCRangeInsert( NSRangeMake( 1, 2), NSRangeMake( 4, 3), sub);
   print_range( "ins0:", sub[ 0]);
   print_range( "ins1:", sub[ 1]);

   // validation
   mulle_printf( "valid: %btd\n", MulleObjCRangeIsValid( a));
   mulle_printf( "invalid: %btd\n", MulleObjCRangeIsValid( MulleObjCMakeInvalidRange()));
   r = MulleObjCRangeValidateAgainstLength( NSRangeMake( 5, 10), 8);
   print_range( "clamped:", r);

   mulle_printf( "utf8 %s\n", MulleObjCRangeUTF8String( a));

   return( 0);
}

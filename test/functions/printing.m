#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Covers the allocation-backed printf helpers in MulleObjCPrinting.m:
// MulleObjC_asprintf, MulleObjC_strdup and the NULL-format guards.
//
int  main( int argc, char *argv[])
{
   char   *s;
   char   *copy;

   s = MulleObjC_asprintf( "%d-%s-%c", 1848, "VfL", '!');
   mulle_printf( "%s\n", s);

   // strdup duplicates
   copy = MulleObjC_strdup( "hello");
   mulle_printf( "%s\n", copy);
   mulle_printf( "%btd\n", copy != s);

   // NULL handling
   mulle_printf( "%btd\n", MulleObjC_strdup( NULL) == NULL);
   mulle_printf( "%btd\n", MulleObjC_asprintf( NULL) == NULL);
   mulle_printf( "errno %d\n", errno == EINVAL);

   return( 0);
}

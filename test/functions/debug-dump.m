#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>

#include <stdlib.h>
#include <dirent.h>


//
// Exercises the HTML/dot dump helpers in MulleObjCDebug.m (built with
// MULLE_OBJC_DEBUG_SUPPORT). Each helper is asked to write into a fresh
// temporary directory; we only check that it does not crash and that files
// were produced. The exact file names/counts vary, so we just print YES/NO.
//
static int   count_files( char *directory)
{
   DIR            *dir;
   struct dirent  *entry;
   int            count;

   count = 0;
   dir   = opendir( directory);
   if( ! dir)
      return( -1);
   while( (entry = readdir( dir)))
   {
      if( strcmp( entry->d_name, ".") == 0 ||
          strcmp( entry->d_name, "..") == 0)
         continue;
      count++;
   }
   closedir( dir);
   return( count);
}


int  main( int argc, char *argv[])
{
   char   template[ 64];
   char   *dir;
   int    n;

   strcpy( template, "/tmp/mulle-objc-debug-XXXXXX");
   dir = mkdtemp( template);
   if( ! dir)
   {
      mulle_printf( "no tempdir\n");
      return( 1);
   }

   // universe dumps
   MulleObjCHTMLDumpUniverseToDirectory( dir);
   n = count_files( dir);
   mulle_printf( "html universe: %btd\n", n > 0);

   // dot dump of the universe
   MulleObjCDotdumpUniverseToTmp();   // goes to _mulle_objc_get_tmpdir()
   mulle_printf( "dot universe ok\n");

   // class dumps by name into our directory
   MulleObjCHTMLDumpClassToDirectory( "NSObject", dir);
   MulleObjCDotdumpClassToDirectory( "NSObject", dir);
   MulleObjCDotdumpInfraHierarchy( "NSObject");
   MulleObjCDotdumpMetaHierarchyToDirectory( "NSObject", dir);
   n = count_files( dir);
   mulle_printf( "class dumps: %btd\n", n > 0);

   // unknown class is a graceful no-op (perror, no crash)
   MulleObjCHTMLDumpClassToDirectory( "NoSuchClass", dir);
   mulle_printf( "unknown class ok\n");

   // The *ToTmp and no-directory variants; just ensure they don't crash
   MulleObjCHTMLDumpUniverseToTmp();
   MulleObjCDotdumpUniverseFrameToTmp();
   MulleObjCHTMLDumpClassToTmp( "NSObject");
   MulleObjCDotdumpClassToTmp( "NSObject");
   MulleObjCDotdumpInfraHierarchyToTmp( "NSObject");
   MulleObjCDotdumpMetaHierarchyToTmp( "NSObject");
   mulle_printf( "tmp variants ok\n");

   return( 0);
}

#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>
#import <MulleObjC/mulle-objc-enum.h>


//
// Edge cases of the enum/options string conversion helpers in
// mulle-objc-enum.m: unknown values, the numeric fallback, leftover bits,
// zero/no-match printing, NULL input and the different item widths.
//
typedef NS_ENUM( int, Color)
{
   ColorRed   = 0,
   ColorGreen = 1,
   ColorBlue  = 2
};

NS_ENUM_TABLE( Color, 3) =
{
   NS_ENUM_ITEM( ColorRed),
   NS_ENUM_ITEM( ColorGreen),
   NS_ENUM_ITEM( ColorBlue)
};


typedef NS_OPTIONS( short, Flags)
{
   FlagsA = 0x01,
   FlagsB = 0x04,
   FlagsC = 0x10
};

NS_OPTIONS_TABLE( Flags, 3) =
{
   NS_OPTIONS_ITEM( FlagsA),
   NS_OPTIONS_ITEM( FlagsB),
   NS_OPTIONS_ITEM( FlagsC)
};


int  main( int argc, char *argv[])
{
   unsigned long long   value;
   int                  rval;

   // ---- enum print ------------------------------------------------------
   mulle_printf( "known: %s\n", NS_ENUM_PRINT( Color, ColorGreen));
   // unknown value -> numeric fallback
   mulle_printf( "unknown: %s\n", NS_ENUM_PRINT( Color, 99));
   // zero that has a table entry (ColorRed == 0)
   mulle_printf( "zero: %s\n", NS_ENUM_PRINT( Color, ColorRed));

   // ---- enum parse (non-strict) -----------------------------------------
   mulle_printf( "parse numeric: %llu\n", NS_ENUM_PARSE( Color, "259"));
   mulle_printf( "parse known: %llu\n", NS_ENUM_PARSE( Color, "ColorBlue"));
   mulle_printf( "parse unknown: %llu\n", NS_ENUM_PARSE( Color, "Nope"));
   mulle_printf( "parse null: %llu\n", NS_ENUM_PARSE( Color, NULL));

   // strict returns NO and leaves value untouched-ish
   value = 0xDEAD;
   rval  = NS_ENUM_PARSE_STRICT( Color, "ColorBlue", &value);
   mulle_printf( "strict known: %d %llu\n", rval, value);

   // ---- options print ---------------------------------------------------
   mulle_printf( "opt known: %s\n", NS_OPTIONS_PRINT( Flags, FlagsA|FlagsC));
   // leftover bits produce a 0x... suffix
   mulle_printf( "opt leftover: %s\n", NS_OPTIONS_PRINT( Flags, (Flags) 0x7f));
   // zero prints the "0" entry (empty since no zero item in table)
   mulle_printf( "opt zero: %s\n", NS_OPTIONS_PRINT( Flags, (Flags) 0));

   // ---- options parse ---------------------------------------------------
   mulle_printf( "opt parse numeric: %llu\n", NS_OPTIONS_PARSE( Flags, "255"));
   mulle_printf( "opt parse combo: %llu\n", NS_OPTIONS_PARSE( Flags, "FlagsA|FlagsC"));
   mulle_printf( "opt parse unknown: %llu\n", NS_OPTIONS_PARSE( Flags, "FlagsX"));
   mulle_printf( "opt parse null: %llu\n", NS_OPTIONS_PARSE( Flags, NULL));

   // strict combo
   value = 0xDEAD;
   rval  = NS_OPTIONS_PARSE_STRICT( Flags, "FlagsA|FlagsB", &value);
   mulle_printf( "opt strict combo: %d %llu\n", rval, value);

   // ---- prefix length ---------------------------------------------------
   mulle_printf( "enum prefix: %zd\n", NS_ENUM_PREFIX_LEN( Color));
   mulle_printf( "options prefix: %zd\n", NS_OPTIONS_PREFIX_LEN( Flags));

   return( 0);
}

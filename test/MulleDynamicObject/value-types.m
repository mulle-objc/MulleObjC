#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Covers the generic value and strdup/pointer dynamic property accessors
// in MulleDynamicObject.m that the id/int/long tests do not reach:
//   - a struct property (NSRange) via _MulleDynamicObjectValueGetter/Setter
//   - a void * pointer property
//   - a char * (cstring) property via _MulleObjectStrdupSetter
// Expected values verified against the running runtime.
//
@interface Foo : MulleDynamicObject

@property( dynamic, assign) NSRange   rangeValue;
@property( dynamic, assign) void     *pointerValue;
@property( dynamic, assign) char     *stringValue;

@end

@implementation Foo

@dynamic rangeValue;
@dynamic pointerValue;
@dynamic stringValue;

@end


int  main( int argc, char *argv[])
{
   Foo      *foo;
   NSRange  range;

   foo = [Foo instance];

   // ---- struct property -------------------------------------------------
   range = [foo rangeValue];
   mulle_printf( "range init: %btd\n", range.location == 0 && range.length == 0);
   [foo setRangeValue:NSMakeRange( 18, 48)];
   range = [foo rangeValue];
   mulle_printf( "range set: %td %td\n", (ptrdiff_t) range.location, (ptrdiff_t) range.length);
   // overwrite again to exercise the pointermap update of the value
   [foo setRangeValue:NSMakeRange( 1, 2)];
   range = [foo rangeValue];
   mulle_printf( "range overwrite: %td %td\n", (ptrdiff_t) range.location, (ptrdiff_t) range.length);

   // ---- void pointer property -------------------------------------------
   mulle_printf( "ptr init: %btd\n", [foo pointerValue] == NULL);
   [foo setPointerValue:(void *) (intptr_t) 0x1848];
   mulle_printf( "ptr set: %btd\n", [foo pointerValue] == (void *) (intptr_t) 0x1848);

   // ---- cstring property (strdup) ---------------------------------------
   mulle_printf( "str init: %btd\n", [foo stringValue] == NULL);
   [foo setStringValue:"hello"];
   mulle_printf( "str set: %s\n", [foo stringValue]);
   // replace: old copy must be freed, new one duplicated
   [foo setStringValue:"world"];
   mulle_printf( "str replace: %s\n", [foo stringValue]);
   // clearing
   [foo setStringValue:NULL];
   mulle_printf( "str cleared: %btd\n", [foo stringValue] == NULL);

   return( 0);
}

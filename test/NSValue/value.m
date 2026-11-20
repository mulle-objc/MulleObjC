#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// NSValue is a class cluster whose concrete instance is
// _MulleObjCConcreteValue. This exercises the convenience constructors,
// the value round trips (pointer, range, object, raw memory), equality,
// hash and objCType, i.e. both NSValue and _MulleObjCConcreteValue.
//
int  main( int argc, char *argv[])
{
   NSValue      *value;
   NSValue      *same;
   NSValue      *other;
   NSValue      *objectValue;
   NSValue      *rangeValue;
   NSValue      *pointerValue;
   int          i;
   int          j;
   void         *pointer;
   NSRange      range;
   id           object;

   // valueWithBytes:objCType: and round trip
   i = 1848;
   value = [NSValue valueWithBytes:&i
                          objCType:@encode( int)];
   j = 0;
   [value getValue:&j];
   mulle_printf( "%d\n", j);

   // -value:withObjCType: is an alias
   same = [NSValue value:&i
             withObjCType:@encode( int)];
   mulle_printf( "%btd\n", [value isEqual:same]);
   mulle_printf( "%btd\n", [value isEqualToValue:same]);
   mulle_printf( "%btd\n", [value hash] == [same hash]);

   // different value -> not equal
   j = 1849;
   other = [NSValue valueWithBytes:&j
                          objCType:@encode( int)];
   mulle_printf( "%btd\n", [value isEqual:other]);

   // different type -> not equal
   other = [NSValue valueWithBytes:&j
                          objCType:@encode( long)];
   mulle_printf( "%btd\n", [value isEqual:other]);

   // objCType is preserved
   mulle_printf( "%d\n", (int) strcmp( [value objCType], @encode( int)));

   // pointer round trip
   pointer = (void *) 0x1848;
   pointerValue = [NSValue valueWithPointer:pointer];
   mulle_printf( "%btd\n", [pointerValue pointerValue] == pointer);

   // range round trip
   range = NSMakeRange( 18, 48);
   rangeValue = [NSValue valueWithRange:range];
   range = [rangeValue rangeValue];
   mulle_printf( "%td %td\n", (ptrdiff_t) range.location, (ptrdiff_t) range.length);

   // nonretained object round trip
   object       = [NSObject object];
   objectValue  = [NSValue valueWithNonretainedObject:object];
   mulle_printf( "%btd\n", [objectValue nonretainedObjectValue] == object);

   // getValue:size: with the exact size succeeds, wrong size raises
   j = 0;
   [value getValue:&j
             size:sizeof( int)];
   mulle_printf( "%d\n", j);

   // a value is equal to itself and never to a non-value
   mulle_printf( "%btd\n", [value isEqual:value]);
   mulle_printf( "%btd\n", [value isEqual:object]);

   return( 0);
}

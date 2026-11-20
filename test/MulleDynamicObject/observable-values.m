#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Exercises the observable setter variants of MulleDynamicObject.m on a
// subclass with plain (non-object) dynamic properties:
//   _MulleObjectStrdupSetterWillChange   (char * + observable)
//   _MulleObjectCopySetterWillChange      (id copy + observable)
//   _MulleObjectGenericValueSetterWillChange (struct + observable)
// Each mutation must fire -willChange and store the value.
//
@interface Value : NSObject < NSCopying>
@end

@implementation Value

- (id) copy
{
   return( [[Value alloc] init]);
}

@end


@interface Container : MulleDynamicObject
{
   NSUInteger   _willChangeCount;
}

@property( dynamic, assign, observable) char       *name;
@property( dynamic, copy,   observable) Value      *copied;
@property( dynamic, assign, observable) NSRange     range;

@end

@implementation Container

@dynamic name;
@dynamic copied;
@dynamic range;

- (void) willChange
{
   _willChangeCount++;
}

- (NSUInteger) willChangeCount
{
   return( _willChangeCount);
}

@end


int  main( int argc, char *argv[])
{
   Container   *container;
   Value       *value;
   NSRange      range;

   container = [Container instance];

   // ---- observable char * (strdup) setter -------------------------------
   [container setName:"hello"];
   mulle_printf( "name:       %s\n", [container name]);
   mulle_printf( "willChange: %td\n", (ptrdiff_t) [container willChangeCount]);

   // ---- observable copy setter ------------------------------------------
   value = [Value instance];
   [container setCopied:value];
   mulle_printf( "copied set: %btd\n", [container copied] != nil);
   // copy property duplicates the object, so it is not identical
   mulle_printf( "copied dup: %btd\n", [container copied] != value);
   mulle_printf( "willChange: %td\n", (ptrdiff_t) [container willChangeCount]);

   // ---- observable struct setter ----------------------------------------
   [container setRange:NSMakeRange( 18, 48)];
   range = [container range];
   mulle_printf( "range:      %td %td\n", (ptrdiff_t) range.location, (ptrdiff_t) range.length);
   mulle_printf( "willChange: %td\n", (ptrdiff_t) [container willChangeCount]);

   return( 0);
}

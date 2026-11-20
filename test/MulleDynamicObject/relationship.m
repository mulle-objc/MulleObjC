#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Covers the relationship getter variants in MulleDynamicObject.m:
// _MulleObjectRetainGetterWillReadRelationship and
// _MulleObjectAssignGetterWillReadRelationship, both the "return same"
// and the "return a replacement" (map update) branches.
// Expected values verified against the running runtime.
//
@interface Value : NSObject
@end

@implementation Value
@end


@interface Container : MulleDynamicObject
{
   id   _replacement;
}

@property( dynamic, retain, relationship) Value   *retained;
@property( dynamic, assign, relationship) Value   *assigned;

@end

@implementation Container

@dynamic retained;
@dynamic assigned;

- (void) setReplacement:(id) replacement
{
   _replacement = replacement;
}

// returns the replacement if one is installed, otherwise the stored value
- (id) willReadRelationship:(id) other
{
   return( _replacement ? _replacement : other);
}

@end


int  main( int argc, char *argv[])
{
   Container   *container;
   Value       *value;
   Value       *replacement;

   container   = [Container instance];
   value       = [Value instance];
   replacement = [Value instance];

   // ---- retained relationship -------------------------------------------
   [container setRetained:value];
   mulle_printf( "retained same:    %btd\n", [container retained] == value);

   // now willReadRelationship returns the replacement -> map is updated
   [container setReplacement:replacement];
   mulle_printf( "retained changed: %btd\n", [container retained] == replacement);
   // and subsequent reads keep giving the replacement (stored now)
   mulle_printf( "retained stays:   %btd\n", [container retained] == replacement);

   // ---- assign relationship ---------------------------------------------
   [container setReplacement:nil];
   [container setAssigned:value];
   mulle_printf( "assigned same:    %btd\n", [container assigned] == value);

   [container setReplacement:replacement];
   mulle_printf( "assigned changed: %btd\n", [container assigned] == replacement);

   return( 0);
}

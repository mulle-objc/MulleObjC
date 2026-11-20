#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Exercises fully dynamic accessor synthesis in MulleDynamicObject.m:
// a subclass that reports +isFullyDynamic and does NOT declare the
// properties. Sending -setFoo: / -setBar: makes the runtime synthesize
// storage and accessor methods on the fly (forward: ->
// _mulle_objc_infraclass_create_accessor_methods -> create_getter_from_setter),
// which also have to satisfy -respondsToSelector: and -willChange.
//
// The synthesized property stores the value without retaining it but is
// autorelease-cleared on finalize, so callers must pass an owned (+1) object.
//
@interface Dynamic : MulleDynamicObject
{
   NSUInteger   _willChangeCount;
}

- (NSUInteger) willChangeCount;

@end

@implementation Dynamic

+ (BOOL) isFullyDynamic
{
   return( YES);
}

- (void) willChange
{
   _willChangeCount++;
}

- (NSUInteger) willChangeCount
{
   return( _willChangeCount);
}

@end


// Declared only so the compiler knows the signatures; there is no
// implementation and no @property -- the runtime synthesizes them.
@interface Dynamic ( Undeclared)

- (void) setFoo:(id) value;
- (id) foo;
- (void) setBar:(id) value;
- (id) bar;

// getter-first synthesis (create_setter_from_getter)
- (id) baz;
- (void) setBaz:(id) value;

// mulle-named accessors (mulleSet... : synthesis)
- (id) mulleQuux;
- (void) mulleSetQuux:(id) value;

@end


int  main( int argc, char *argv[])
{
   Dynamic   *object;

   object = [Dynamic instance];

   // No @property is declared; sending the setter synthesizes everything.
   [object setFoo:[NSObject new]];
   mulle_printf( "foo stored:     %btd\n", [object foo] != nil);

   [object setBar:[NSObject new]];
   mulle_printf( "bar stored:     %btd\n", [object bar] != nil);

   // two distinct synthesized properties keep distinct storage
   mulle_printf( "foo != bar:     %btd\n", [object foo] != [object bar]);

   // willChange fired once per synthesized (observable) setter
   mulle_printf( "willChange:     %td\n", (ptrdiff_t) [object willChangeCount]);

   // introspection now knows about the synthesized accessors
   mulle_printf( "responds foo:   %btd\n", [object respondsToSelector:@selector( foo)]);
   mulle_printf( "responds setFoo:%btd\n", [object respondsToSelector:@selector( setFoo:)]);

   // getter-first synthesis: reading first makes a getter, then the setter
   mulle_printf( "baz fresh nil:  %btd\n", [object baz] == nil);
   [object setBaz:[NSObject new]];
   mulle_printf( "baz stored:     %btd\n", [object baz] != nil);

   // mulle-named accessor pair, getter-first
   mulle_printf( "quux fresh nil: %btd\n", [object mulleQuux] == nil);
   [object mulleSetQuux:[NSObject new]];
   mulle_printf( "quux stored:    %btd\n", [object mulleQuux] != nil);

   return( 0);
}

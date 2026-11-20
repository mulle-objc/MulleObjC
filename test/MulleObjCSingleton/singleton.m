#ifndef __MULLE_OBJC__
# import <Foundation/Foundation.h>
# import <Foundation/NSDebug.h>
#else
# import <MulleObjC/MulleObjC.h>
# import <mulle-objc-debug/mulle-objc-debug.h>
# import <MulleObjC/mulle-objc-universefoundationinfo-private.h>
#endif


@interface Foo : NSObject < MulleObjCSingleton>
@end


// a subclass inherits the mixin, declares it not again, and gets its own
// singleton (self is the subclass)
@interface Bar : Foo
@end


// a second, independent singleton class (a second adoption in a hierarchy is
// an assertion failure, so this is not a subclass of Foo)
@interface Foobar : NSObject < MulleObjCSingleton>
@end


@implementation Foo
@end


@implementation  Bar
@end


@implementation  Foobar
@end


static void print_bool( BOOL flag)
{
   printf( "%s\n", flag ? "YES" : "NO");
}


int  main( void)
{
   Foo                                        *foo;
   Bar                                        *bar;
   Foobar                                     *foobar;
   struct _mulle_objc_universe                *universe;

   foo    = [Foo sharedInstance];    // this alloc makes the placeholder
   foobar = [Foobar sharedInstance]; // this alloc makes the placeholder

   // if this doesn't show up, the
   print_bool( [foo isKindOfClass:[Foo class]]);
   print_bool( foo != foobar);

   universe = _mulle_objc_object_get_universe( foo);

   bar = [Bar sharedInstance];      // a subclass inherits the mixin
   print_bool( [bar isKindOfClass:[Bar class]]);
   print_bool( bar != (Bar *) foo);
   print_bool( MulleObjCInstanceIsSingleton( (id) bar));
   print_bool( [Bar sharedInstance] == bar);   // and it stays the same one

   mulle_objc_universe_dotdump_to_directory( universe, ".");

   return( 0);
}

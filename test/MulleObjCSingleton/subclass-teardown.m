#ifndef __MULLE_OBJC__
# import <Foundation/Foundation.h>
# import <Foundation/NSDebug.h>
#else
# import <MulleObjC/MulleObjC.h>
# import <mulle-objc-debug/mulle-objc-debug.h>
# import <MulleObjC/mulle-objc-universefoundationinfo-private.h>
#endif


//
// A subclass of a class that adopts MulleObjCSingleton inherits the mixin. It
// must not declare it again, and it must be able to create and tear down its
// singleton. See BUGREPORT-singleton-subclass-teardown.md
//
// Foo models the singleton base (like UIApplication): it declares the mixin
// and has its own -finalize that chains to [super finalize]. SubFoo models a
// subclass that inherits the mixin.
//
@interface Foo : NSObject < MulleObjCSingleton>
@end


@interface SubFoo : Foo
@end


@implementation Foo

- (void) finalize
{
   [super finalize];
}

@end


@implementation SubFoo
@end


int   main( void)
{
   Foo   *foo;

   foo = [SubFoo sharedInstance];
   mulle_printf( "%s\n", foo ? "yes" : "nil");

   return( 0);
}

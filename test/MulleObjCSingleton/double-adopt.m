#ifndef __MULLE_OBJC__
# import <Foundation/Foundation.h>
#else
# import <MulleObjC/MulleObjC.h>
# import <mulle-objc-debug/mulle-objc-debug.h>
#endif


//
// A second adoption of MulleObjCSingleton in one class hierarchy is a bug: the
// mixin is inherited, and a second copy makes -finalize run itself forever.
// MulleObjCSingletonCreate asserts against it. See
// BUGREPORT-singleton-subclass-teardown.md
//
@interface Foo : NSObject < MulleObjCSingleton>
@end


@interface SubFoo : Foo < MulleObjCSingleton>
@end


@implementation Foo
@end


@implementation SubFoo
@end


int   main( void)
{
   [SubFoo sharedInstance];
   return( 0);
}

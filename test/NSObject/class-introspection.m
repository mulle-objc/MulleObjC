#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Covers the class-side introspection in MulleObjCRootObject.m with
// concrete, hierarchy-derived expectations:
//   + class, + superclass, + isSubclassOfClass:, + isMemberOfClass:
//   + instancesRespondToSelector:, + instanceMethodForSelector:
//   + instanceMethodSignatureForSelector:
//
@interface Base : NSObject
- (void) baseMethod;
@end

@implementation Base
- (void) baseMethod {}
@end


@interface Derived : Base
- (void) derivedMethod;
@end

@implementation Derived
- (void) derivedMethod {}
@end


int  main( int argc, char *argv[])
{
   // +class returns the receiver itself
   mulle_printf( "class:      %btd\n", [Base class] == [Base class]);
   mulle_printf( "class NS:   %btd\n", [NSObject class] == [NSObject class]);
   mulle_printf( "class diffs: %btd\n", [Base class] != [Derived class]);

   // +superclass
   mulle_printf( "super Base: %btd\n", [Base superclass] == [NSObject class]);
   mulle_printf( "super Der:  %btd\n", [Derived superclass] == [Base class]);
   mulle_printf( "super NS:   %btd\n", [NSObject superclass] == Nil);

   // +isSubclassOfClass: (subclass of - or identical to)
   mulle_printf( "der<-base:  %btd\n", [Derived isSubclassOfClass:[Base class]]);
   mulle_printf( "der<-ns:    %btd\n", [Derived isSubclassOfClass:[NSObject class]]);
   mulle_printf( "der<-der:   %btd\n", [Derived isSubclassOfClass:[Derived class]]);
   mulle_printf( "base<-der:  %btd\n", [Base isSubclassOfClass:[Derived class]]);
   mulle_printf( "ns<-der:    %btd\n", [NSObject isSubclassOfClass:[Derived class]]);

   // +isMemberOfClass: is always NO (class object is not an instance)
   mulle_printf( "member:     %btd\n", [Derived isMemberOfClass:[Derived class]]);

   // +instancesRespondToSelector:
   mulle_printf( "iresp own:  %btd\n", [Derived instancesRespondToSelector:@selector( derivedMethod)]);
   mulle_printf( "iresp inh:  %btd\n", [Derived instancesRespondToSelector:@selector( baseMethod)]);
   mulle_printf( "iresp no:   %btd\n", [Derived instancesRespondToSelector:@selector( undefinedMethodXYZ)]);
   mulle_printf( "iresp base: %btd\n", [Base instancesRespondToSelector:@selector( derivedMethod)]);
   mulle_printf( "iresp null: %btd\n", [Derived instancesRespondToSelector:(SEL) 0]);

   // +instanceMethodForSelector:
   mulle_printf( "imeth own:  %btd\n", [Derived instanceMethodForSelector:@selector( derivedMethod)] != NULL);
   mulle_printf( "imeth inh:  %btd\n", [Derived instanceMethodForSelector:@selector( baseMethod)] != NULL);
   mulle_printf( "imeth no:   %btd\n", [Derived instanceMethodForSelector:@selector( undefinedMethodXYZ)] == NULL);

   // +instanceMethodSignatureForSelector:
   mulle_printf( "isig own:   %btd\n", [Derived instanceMethodSignatureForSelector:@selector( derivedMethod)] != nil);
   mulle_printf( "isig no:    %btd\n", [Derived instanceMethodSignatureForSelector:@selector( undefinedMethodXYZ)] == nil);
   mulle_printf( "isig null:  %btd\n", [Derived instanceMethodSignatureForSelector:(SEL) 0] == nil);

   return( 0);
}

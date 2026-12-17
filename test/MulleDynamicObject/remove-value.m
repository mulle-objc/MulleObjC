#import <MulleObjC/MulleObjC.h>

#include <stdio.h>


//
// Regression test for -mulleRemoveValueForKey: ownership.
//
// -mulleSetValue:forKey: retains the value, because the internal pointer map
// does not own its values. Replacing a value autoreleases the previous one and
// -finalize releases everything that is still in the map. Removing a key must
// therefore release the removed value as well. It used to just drop the entry,
// leaking the retained value.
//
// The retain count is checked after an autorelease pool has drained, so this
// test fails deterministically even when it is run without valgrind.
//
// NOTE: no @"..." literals here. This test only links MulleObjC, the constant
//       string classes live in the value foundation and are not available.
//

@interface Foo : MulleDynamicObject

@property( dynamic, retain) id   retained;
@property( dynamic) char         *strdupValue;

@end

@implementation Foo

@dynamic retained;
@dynamic strdupValue;

@end


@interface Key : NSObject

@property( assign) char   *nameUTF8String;

@end

@implementation Key

+ (instancetype) keyWithUTF8String:(char *) s
{
   Key   *key;

   key                  = [self instance];
   key->_nameUTF8String = s;
   return( key);
}


- (char *) UTF8String
{
   return( _nameUTF8String);
}

@end


@interface Value : NSObject
@end

@implementation Value
@end


static void   test_runtime_key( void)
{
   Foo     *foo;
   Value   *value;

   foo   = [Foo instance];
   value = [Value instance];

   @autoreleasepool
   {
      [foo mulleSetValue:value
                  forKey:[Key keyWithUTF8String:"runtimeKey"]];
      mulle_printf( "runtime set: %td\n", (ptrdiff_t) [value retainCount]);

      [foo mulleRemoveValueForKey:[Key keyWithUTF8String:"runtimeKey"]];
      mulle_printf( "runtime removed: %btd\n",
                     [foo mulleValueForKey:[Key keyWithUTF8String:"runtimeKey"]] == nil);
   }

   // the pool released the map's reference, only the autorelease of
   // +[Value instance] is left
   mulle_printf( "runtime after pool: %td\n", (ptrdiff_t) [value retainCount]);
}


static void   test_declared_property( void)
{
   Foo     *foo;
   Value   *value;

   foo   = [Foo instance];
   value = [Value instance];

   @autoreleasepool
   {
      [foo mulleSetValue:value
                  forKey:[Key keyWithUTF8String:"retained"]];
      [foo mulleRemoveValueForKey:[Key keyWithUTF8String:"retained"]];
   }

   mulle_printf( "property after pool: %td\n", (ptrdiff_t) [value retainCount]);
}


static void   test_strdup_property( void)
{
   Foo   *foo;

   foo = [Foo instance];

   @autoreleasepool
   {
      // the generated setter strdup's the C string, the map owns the copy
      [foo setStrdupValue:"a string that must be freed on removal"];
      [foo mulleRemoveValueForKey:[Key keyWithUTF8String:"strdupValue"]];
      mulle_printf( "strdup removed: %btd\n", [foo strdupValue] == NULL);
   }
}


int  main()
{
   @autoreleasepool
   {
      test_runtime_key();
      test_declared_property();
      test_strdup_property();
   }

   return( 0);
}

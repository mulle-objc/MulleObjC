#import <MulleObjC/MulleObjC.h>

#include <stdio.h>


@interface Foo : MulleDynamicObject

@property( dynamic, retain) id   declared;
@property( dynamic, retain, getter=renamed) id   original;

@end

@implementation Foo

@dynamic declared;
@dynamic original;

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

@property( assign) char   *nameUTF8String;

@end


@implementation Value

+ (instancetype) valueWithUTF8String:(char *) s
{
   Value   *value;

   value                  = [self instance];
   value->_nameUTF8String = s;
   return( value);
}


- (char *) UTF8String
{
   return( _nameUTF8String);
}

@end



int  main()
{
   Foo     *obj;
   id      value;

   @autoreleasepool
   {
      obj = [Foo instance];

      [obj mulleSetValue:[Value valueWithUTF8String:"runtime"]
                 forKey:[Key keyWithUTF8String:"runtimeKey"]];
      value = [obj mulleValueForKey:[Key keyWithUTF8String:"runtimeKey"]];
      mulle_printf( "runtime = %s\n", value ? [value UTF8String] : "nil");

      [obj mulleRemoveValueForKey:[Key keyWithUTF8String:"runtimeKey"]];
      value = [obj mulleValueForKey:[Key keyWithUTF8String:"runtimeKey"]];
      mulle_printf( "removed = %s\n", value ? [value UTF8String] : "nil");

      [obj mulleSetValue:[Value valueWithUTF8String:"nilkey"]
                 forKey:nil];
      value = [obj mulleValueForKey:nil];
      mulle_printf( "nilkey = %s\n", value ? [value UTF8String] : "nil");

      // declared property: key agrees with the generated accessor
      [obj mulleSetValue:[Value valueWithUTF8String:"declared"]
                 forKey:[Key keyWithUTF8String:"declared"]];
      value = [obj declared];
      mulle_printf( "accessor = %s\n", value ? [value UTF8String] : "nil");
      value = [obj mulleValueForKey:[Key keyWithUTF8String:"declared"]];
      mulle_printf( "by-key = %s\n", value ? [value UTF8String] : "nil");

      // renamed getter: the canonical key is the getter selector "renamed",
      // not the property/ivar name "original". Writing by "renamed" hits the
      // same slot as the generated accessor.
      [obj mulleSetValue:[Value valueWithUTF8String:"renamed"]
                 forKey:[Key keyWithUTF8String:"renamed"]];
      value = [obj renamed];
      mulle_printf( "renamed-accessor = %s\n", value ? [value UTF8String] : "nil");
      value = [obj mulleValueForKey:[Key keyWithUTF8String:"renamed"]];
      mulle_printf( "renamed-by-key = %s\n", value ? [value UTF8String] : "nil");

      // "original" is not a property selector, so it is its own runtime key
      value = [obj mulleValueForKey:[Key keyWithUTF8String:"original"]];
      mulle_printf( "original-by-key = %s\n", value ? [value UTF8String] : "nil");
   }

   return( 0);
}

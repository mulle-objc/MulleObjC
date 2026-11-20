#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Covers the dynamic container adder/remover machinery of
// MulleDynamicObject.m (_MulleObjectAdder / _MulleObjectRemover and their
// observable willChange variants). A small real container is used so the
// add/remove actually mutate observable state.
//
@interface Bag : NSObject < MulleObjCContainerProperty>
{
   id         _objects[ 8];
   NSUInteger _count;
}

- (NSUInteger) count;

@end

@implementation Bag

- (void) addObject:(id) obj
{
   if( _count < 8)
      _objects[ _count++] = obj;
}

- (void) removeObject:(id) obj
{
   NSUInteger   i;

   for( i = 0; i < _count; i++)
      if( _objects[ i] == obj)
      {
         _objects[ i] = _objects[ --_count];
         break;
      }
}

- (NSUInteger) count
{
   return( _count);
}

@end


@interface Container : MulleDynamicObject
{
   NSUInteger   _willChangeCount;
}

@property( dynamic, retain, container, observable,
         adder=addToBag:, remover=removeFromBag:) Bag   *bag;

@end

@implementation Container

@dynamic bag;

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
   Bag         *bag;
   id          a;
   id          b;

   container = [Container instance];
   bag       = [Bag instance];
   [container setBag:bag];

   a = [NSObject object];
   b = [NSObject object];

   mulle_printf( "empty:      %td\n", (ptrdiff_t) [bag count]);

   // adder inserts into the container
   [container addToBag:a];
   mulle_printf( "after add1: %td\n", (ptrdiff_t) [bag count]);

   [container addToBag:b];
   mulle_printf( "after add2: %td\n", (ptrdiff_t) [bag count]);

   // remover takes it out again
   [container removeFromBag:a];
   mulle_printf( "after rem1: %td\n", (ptrdiff_t) [bag count]);

   [container removeFromBag:b];
   mulle_printf( "after rem2: %td\n", (ptrdiff_t) [bag count]);

   // observable: every add/remove fired willChange
   mulle_printf( "willChange: %btd\n", [container willChangeCount] >= 4);

   return( 0);
}

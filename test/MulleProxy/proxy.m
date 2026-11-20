#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>
#import <MulleObjC/MulleProxy.h>


//
// MulleProxy is a locking front for another object. This covers the
// creation paths (locking and lockless), forwarding, the NSLocking
// protocol, lock sharing and the introspection methods that delegate
// to the target.
//
@interface Target : MulleObject < MulleAutolockingObjectProtocols>

- (int) answer;
- (int) add:(int) a  to:(int) b;

@end


@implementation Target

- (int) answer
{
   return( 1848);
}

- (int) add:(int) a  to:(int) b
{
   return( a + b);
}

@end


static void   print_bool( BOOL flag)
{
   mulle_printf( "%s\n", flag ? "YES" : "NO");
}


int  main( int argc, char *argv[])
{
   Target      *target;
   MulleProxy  *proxy;
   MulleProxy  *lockless;
   MulleProxy  *shared;

   target = [Target instance];

   // locking proxy
   proxy = [MulleProxy proxyWithObject:target];
   print_bool( proxy != nil);

   // forwarding
   mulle_printf( "%d\n", (int) [proxy answer]);
   mulle_printf( "%d\n", (int) [proxy add:2  to:3]);

   // NSLocking on a locking proxy
   [proxy lock];
   [proxy unlock];

   // introspection delegates to the target
   print_bool( [proxy class] == [target class]);
   print_bool( [proxy superclass] == [target superclass]);
   print_bool( [proxy respondsToSelector:@selector( answer)]);
   print_bool( [proxy respondsToSelector:@selector( undefinitelyNotAMethod)]);
   print_bool( [proxy methodForSelector:@selector( answer)] == [target methodForSelector:@selector( answer)]);
   print_bool( [proxy methodSignatureForSelector:@selector( answer)] != nil);
   print_bool( [proxy mulleIsThreadSafe]);
   print_bool( [proxy mulleIsAccessible]);

   // lockless proxy exercises -initNoLockWithObject:
   lockless = [MulleProxy locklessProxyWithObject:target];
   print_bool( lockless != nil);
   mulle_printf( "%d\n", (int) [lockless answer]);
   print_bool( [lockless tryLock]);      // lockless: no lock -> NO

   // share a lock with another proxy and with an object
   shared = [MulleProxy proxyWithObject:target];
   print_bool( [shared tryLock]);        // locking proxy: tryLock succeeds
   [shared unlock];
   [shared shareRecursiveLockWithProxy:proxy];
   [shared shareRecursiveLockWithObject:target];

   return( 0);
}

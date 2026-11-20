#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// NSNull is a hardcore singleton that impersonates nil: unknown messages
// return NULL/0. This covers the singleton identity, -compare:, -forward:,
// -UTF8String, __isNSNull and the NSCoding round trip.
//
@interface NSNull ( TestForwarding)

- (BOOL) __isNSNull;
- (NSComparisonResult) compare:(id) other;
- (NSUInteger) count;
- (NSUInteger) length;
- (id) someUnknownMethodReturningObject;
- (instancetype) initWithCoder:(id) coder;

@end


int  main( int argc, char *argv[])
{
   NSNull                *null;
   NSNull                *other;
   NSComparisonResult    rval;

   null = [NSNull null];
   mulle_printf( "%btd\n", null != nil);

   // hardcore singleton: every access yields the same instance
   other = [NSNull null];
   mulle_printf( "%btd\n", null == other);

   // NSNull forward declaration on NSObject
   mulle_printf( "%btd\n", [null __isNSNull]);
   mulle_printf( "%btd\n", [null isKindOfClass:[NSNull class]]);

   // compare: is OrderedSame against itself and nil, Ascending otherwise
   rval = [null compare:null];
   mulle_printf( "%td\n", (ptrdiff_t) rval);
   rval = [null compare:nil];
   mulle_printf( "%td\n", (ptrdiff_t) rval);
   rval = [null compare:@"something"];
   mulle_printf( "%td\n", (ptrdiff_t) rval);

   // unknown messages behave like messages to nil
   mulle_printf( "%td\n", (ptrdiff_t) [null count]);
   mulle_printf( "%td\n", (ptrdiff_t) [null length]);
   mulle_printf( "%btd\n", [null someUnknownMethodReturningObject] == nil);

   // string representation
   mulle_printf( "%s\n", [null UTF8String]);
   mulle_printf( "%s\n", [null nonLockingUTF8String]);

   // NSCoding round trip just returns the singleton again
   other = [[[NSNull alloc] initWithCoder:nil] autorelease];
   mulle_printf( "%btd\n", other == null);

   return( 0);
}

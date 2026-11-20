#import <MulleObjC/MulleObjC.h>

#import <MulleObjC/MulleObjCDebug.h>


//
// Covers the easy C helpers of MulleObjCFunctions.m:
//   - MulleObjCGetSizeAndAlignment for scalars and structs
//   - the MakeObjectsPerform Retain/Release/Selector2 bulk helpers
//   - the name getters (class, selector, protocol, object)
//   - lookup by name / classid and selector creation
//   - MulleObjCClassGetLoadAddress
//   - MulleObjCInstanceSetClass
//
@interface Foo : NSObject
@end

@implementation Foo

- (void) setValue:(id) a :(id) b
{
   mulle_printf( "setValue %btd %btd\n", a != nil, b != nil);
}

@end


int  main( int argc, char *argv[])
{
   NSUInteger   size;
   NSUInteger   align;
   char         *next;
   SEL          sel;
   Class        cls;
   Foo          *foo;
   Foo          *foo2;
   PROTOCOL     proto;
   NSObject     *objects[ 2];
   NSUInteger   rval;
   NSUInteger   arval;

   // ---- MulleObjCGetSizeAndAlignment -------------------------------------
   next = MulleObjCGetSizeAndAlignment( @encode( char), &size, &align);
   mulle_printf( "%td %td %btd\n", (ptrdiff_t) size, (ptrdiff_t) align, next != NULL);

   MulleObjCGetSizeAndAlignment( @encode( int), &size, &align);
   mulle_printf( "%td %td\n", (ptrdiff_t) size, (ptrdiff_t) align);

   MulleObjCGetSizeAndAlignment( @encode( double), &size, &align);
   mulle_printf( "%td %td\n", (ptrdiff_t) size, (ptrdiff_t) align);

   MulleObjCGetSizeAndAlignment( @encode( NSRange), &size, &align);
   mulle_printf( "%td %td\n", (ptrdiff_t) size, (ptrdiff_t) align);

   // NULL size/align targets
   next = MulleObjCGetSizeAndAlignment( @encode( int), NULL, NULL);
   mulle_printf( "%btd\n", next != NULL);

   // ---- name getters -----------------------------------------------------
   mulle_printf( "%s\n", MulleObjCClassGetNameUTF8String( [Foo class]));
   mulle_printf( "%btd\n", MulleObjCClassGetNameUTF8String( Nil) == NULL);
   mulle_printf( "%s\n", MulleObjCObjectGetClassNameUTF8String( [Foo instance]));
   mulle_printf( "%s\n", MulleObjCSelectorGetNameUTF8String( @selector( setValue::)));
   proto = @protocol( MulleObjCThreadSafe);
   mulle_printf( "%s\n", MulleObjCProtocolGetNameUTF8String( proto));

   // ---- lookup by name and classid --------------------------------------
   cls = MulleObjCLookupClassByNameUTF8String( "Foo");
   mulle_printf( "%btd\n", cls == [Foo class]);
   cls = MulleObjCLookupClassByNameUTF8String( "NoSuchClass");
   mulle_printf( "%btd\n", cls == Nil);
   cls = MulleObjCLookupClassByNameUTF8String( NULL);
   mulle_printf( "%btd\n", cls == Nil);
   cls = MulleObjCLookupClassByClassID( (SEL) _mulle_objc_class_get_classid( (struct _mulle_objc_class *) [Foo class]));
   mulle_printf( "%btd\n", cls == [Foo class]);
   cls = MulleObjCLookupClassByClassID( (SEL) 0);
   mulle_printf( "%btd\n", cls == Nil);

   // ---- selector creation -----------------------------------------------
   sel = MulleObjCCreateSelectorUTF8String( "someNewThing:with:");
   mulle_printf( "%s\n", MulleObjCSelectorGetNameUTF8String( sel));
   sel = MulleObjCCreateSelectorUTF8String( "aSillySelectorWithManyManyManyManyArguments:::::::::::::::::" );
   mulle_printf( "%s\n", MulleObjCSelectorGetNameUTF8String( sel));
   sel = MulleObjCCreateSelectorUTF8String( NULL);
   mulle_printf( "%btd\n", (mulle_objc_methodid_t) (uintptr_t) sel == MULLE_OBJC_NO_METHODID);

   // ---- load address -----------------------------------------------------
   mulle_printf( "%btd\n", MulleObjCClassGetLoadAddress( [Foo class]) != NULL);
   mulle_printf( "%btd\n", MulleObjCClassGetLoadAddress( Nil) == NULL);

   // ---- MakeObjectsPerform Retain / Release -----------------------------
   objects[ 0] = [Foo instance];
   objects[ 1] = [Foo instance];
   MulleObjCMakeObjectsPerformRetain( objects, 2);
   mulle_printf( "%btd\n", [objects[ 0] retainCount] == 2);
   MulleObjCMakeObjectsPerformRelease( objects, 2);
   mulle_printf( "%btd\n", [objects[ 0] retainCount] == 1);
   // NULL array with 0 count is a safe no-op
   MulleObjCMakeObjectsPerformRetain( NULL, 0);
   MulleObjCMakeObjectsPerformRelease( NULL, 0);
   mulle_printf( "ok\n");

   // ---- MakeObjectsPerformSelector2 -------------------------------------
   foo  = [Foo instance];
   foo2 = [Foo instance];
   objects[ 0] = foo;
   objects[ 1] = foo2;
   MulleObjCMakeObjectsPerformSelector2( objects, 2,
                                         @selector( setValue::),
                                         @"a",
                                         @"b");

   // ---- InstanceSetClass -------------------------------------------------
   // (re)set the isa, this is a no-op-ish reclassification within the class
   foo = [Foo instance];
   MulleObjCInstanceSetClass( foo, [Foo class]);
   mulle_printf( "%btd\n", [foo isKindOfClass:[Foo class]]);
   MulleObjCInstanceSetClass( nil, [Foo class]);  // nil guard
   mulle_printf( "ok\n");

   return( 0);
}

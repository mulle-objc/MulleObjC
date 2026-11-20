//
//  MulleObject.m
//  MulleObjC
//
//  Copyright (c) 2024 Nat! - Mulle kybernetiK.
//  All rights reserved.
//
//
//  Redistribution and use in source and binary forms, with or without
//  modification, are permitted provided that the following conditions are met:
//
//  Redistributions of source code must retain the above copyright notice, this
//  list of conditions and the following disclaimer.
//
//  Redistributions in binary form must reproduce the above copyright notice,
//  this list of conditions and the following disclaimer in the documentation
//  and/or other materials provided with the distribution.
//
//  Neither the name of Mulle kybernetiK nor the names of its contributors
//  may be used to endorse or promote products derived from this software
//  without specific prior written permission.
//
//  THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
//  AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
//  IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
//  ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
//  LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
//  CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
//  SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
//  INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
//  CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
//  ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
//  POSSIBILITY OF SUCH DAMAGE.
//
#define HAVE_INSTANCE_COPY_CODE
#import "MulleObject.h"

#import "import-private.h"

#import "MulleObjCException.h"
#import "MulleObjCFunctions.h"

#import "MulleObjCProperty.h"

#import "MulleObjCExceptionHandler-Private.h"
#import "NSLock-Private.h"
#import "NSRecursiveLock-Private.h"
#import "MulleObject-Private.h"


@implementation  MulleAutolockingObject

- (MulleObjCTAOStrategy) mulleTAOStrategy   MULLE_OBJC_THREADSAFE_METHOD
{
   // though the object itself is threadsafe and access to the properties
   // is thread safe, as soon as a subclass adds say a NSMutableArray it
   // will be more convenient to transfer the ivars, though not foolproof
   return( MulleObjCTAOTransferIvars);
}

@end


@implementation MulleObject

static BOOL  is_a_locking_descriptor( struct _mulle_objc_descriptor *desc,
                                      struct _mulle_objc_searchresult *result)
{
   if( ! _mulle_objc_descriptor_is_threadaffine( desc))
      return( NO);

   switch( _mulle_objc_descriptor_get_methodfamily( desc))
   {
   case _mulle_objc_methodfamily_init        :
   case _mulle_objc_methodfamily_dealloc     :
//   case _mulle_objc_methodfamily_release     :
//   case _mulle_objc_methodfamily_retain      :
//   case _mulle_objc_methodfamily_retaincount :
      return( NO);

   default : ;
   }
   return( YES);
}


static struct _mulle_objc_method   *
   threadSafeMethodForSelector_noforward( struct _mulle_objc_class *cls,
                                          mulle_objc_methodid_t methodid)
{
   unsigned int                         inheritance;
   struct _mulle_objc_method            *method;
   struct _mulle_objc_descriptor        *desc;
   struct _mulle_objc_searcharguments   search;
   struct _mulle_objc_searchresult      result;

   search      = mulle_objc_searcharguments_make_default( methodid);
   inheritance = _mulle_objc_class_get_inheritance( cls);
   method      = mulle_objc_class_search_method( cls,
                                                 &search,
                                                 inheritance,
                                                 &result);
   if( method)
   {
      desc = _mulle_objc_method_get_descriptor( method);
      if( is_a_locking_descriptor( desc, &result))
         method = NULL;
   }
   return( method);
}


struct _mulle_objc_method *
   _MulleObjectRefreshMethodNofail( struct _mulle_objc_class *cls,
                                    mulle_objc_methodid_t methodid)
{
   struct _mulle_objc_method   *method;

   method = threadSafeMethodForSelector_noforward( cls, methodid);
   if( ! method)
      method = mulle_objc_class_defaultsearch_method( cls, @selector( __lockingForward:));
   assert( method);
   _mulle_objc_class_fill_impcache_method( cls, method, methodid);
   return( method);
}


//
// Super lookup is even easier. If the method exists, then we can assume
// that the caller (self) has been properly locked already, or, if the
// method is threadsafe then the super method must also be threadsafe.
// Therefore we don't need to sort out methods by the threadsafeness.
//
// If no method is found, then do lockingForward:
//
struct _mulle_objc_method *
   _MulleObjectRefreshSuperMethodNofail( struct _mulle_objc_class *cls,
                                         mulle_objc_superid_t superid)
{
   struct _mulle_objc_method         *method;
   struct _mulle_objc_impcache       *icache;
   struct _mulle_objc_impcachepivot  *cachepivot;

   method = _mulle_objc_class_supersearch_method( cls, superid);
   if( ! method)
   {
      cachepivot = (struct _mulle_objc_impcachepivot *) &cls->cachepivot;
      icache     = _mulle_objc_impcachepivot_get_impcache_atomic( cachepivot);
      method     = _mulle_atomic_pointer_read( &icache->callback.userinfo);
      if( ! method)
      {
         method  = mulle_objc_class_defaultsearch_method( cls, @selector( __lockingSuperForward:));
         // store this method in the "main" method cache
         _mulle_atomic_pointer_write( &icache->callback.userinfo, method);
      }
   }

   // fill actual class imp cache
   assert( method);
   _mulle_objc_class_fill_impcache_method( cls, method, superid);
   return( method);
}



//
// ## Cache Invalidation
//
// Much too clumsy, should be mostly in
// the runtime.
//
static MULLE_C_NEVER_INLINE
void   MulleObjectSwapInFreshSecondLevelCache( struct _mulle_objc_class *cls,
                                               enum mulle_objc_cachesizing_t strategy)
{
   struct _mulle_objc_impcache       *icache;
   struct _mulle_objc_impcache       *old_cache;
   struct _mulle_objc_impcachepivot  *cachepivot;
   struct _mulle_objc_universe       *universe;
   struct mulle_allocator            *allocator;

   cachepivot = (struct _mulle_objc_impcachepivot *) &cls->userinfo;
   old_cache  = _mulle_objc_impcachepivot_get_impcache_atomic( cachepivot);
   universe   = _mulle_objc_class_get_universe( cls);
   allocator  = _mulle_objc_universe_get_allocator( universe);
   // a new beginning.. let it be filled anew
   // could ask the universe here what to do as new size
   icache     = _mulle_objc_impcache_grow_with_strategy( old_cache, strategy, allocator);

   // if the set fails, then someone else was faster
   if( universe->debug.trace.method_cache)
      mulle_objc_universe_trace( universe,
                                 "new second level method cache %p "
                                 "(%u of %u size used) for %s %08x \"%s\"",
                                 icache,
                                 _mulle_objc_cache_get_count( &icache->cache),
                                 icache->cache.size,
                                 _mulle_objc_class_get_classtypename( cls),
                                 _mulle_objc_class_get_classid( cls),
                                 _mulle_objc_class_get_name( cls));


   assert( _mulle_atomic_pointer_read_nonatomic( &cachepivot->pivot.entries)
            != universe->empty_impcache.cache.entries);
   assert( _mulle_atomic_pointer_read_nonatomic( &cachepivot->pivot.entries)
            != universe->initial_impcache.cache.entries);

   // swaps out current old cache, do we need to ensure that the oldcache is
   // really the one we CAS ? i don't see why
   if( _mulle_objc_impcachepivot_convenient_swap( cachepivot, icache, universe))
   {
      if( universe->debug.trace.method_cache)
         mulle_objc_universe_trace( universe,
                                    "punted tmp second level method cache %p as a new one is available",
                                    icache);

      return;
   }

   if( universe->debug.trace.method_cache)
      mulle_objc_universe_trace( universe,
                                 "swapped old second level method cache %p with new method cache %p",
                                 old_cache,
                                 icache);
}


//
// pass uniqueid = MULLE_OBJC_NO_UNIQUEID, to invalidate all, otherwise we
// only invalidate all, if uniqueid is found
//
int   MulleObjectInvalidateSecondLevelCacheEntry( struct _mulle_objc_class *cls,
                                                  mulle_objc_methodid_t uniqueid)
{
   struct _mulle_objc_cacheentry      *entry;
   struct _mulle_objc_cache           *cache;
   struct _mulle_objc_impcache        *fcache;
   struct _mulle_objc_impcachepivot   *cachepivot;
   mulle_objc_uniqueid_t              offset;

   cachepivot = (struct _mulle_objc_impcachepivot *) &cls->userinfo;
   fcache     = _mulle_objc_impcachepivot_get_impcache_atomic( cachepivot);
   cache      = _mulle_objc_impcache_get_cache( fcache);
   if( ! _mulle_atomic_pointer_read( &cache->n))
      return( 0);

   if( uniqueid != MULLE_OBJC_NO_METHODID)
   {
      assert( mulle_objc_uniqueid_is_sane( uniqueid));

      offset = _mulle_objc_cache_probe_entryoffset( cache, uniqueid);
      entry  = (void *) &((char *) cache->entries)[ offset];

      // no entry is matching, fine
      if( ! entry->key.uniqueid)
         return( 0);
   }

   //
   // if we get NULL, from _mulle_objc_class_add_cacheentry_by_swapping_caches
   // someone else recreated the cache, fine by us!
   //
   MulleObjectSwapInFreshSecondLevelCache( cls, MULLE_OBJC_CACHESIZE_STAGNATE);

   return( 0x1);
}


void  MulleObjectInvalidateSecondLevelCache( struct _mulle_objc_class *cls,
                                             struct _mulle_objc_methodlist *list)
{
   struct _mulle_objc_method   *method;

   // NULL list, clean all uncnditionally
   if( ! list)
   {
      MulleObjectInvalidateSecondLevelCacheEntry( cls, MULLE_OBJC_NO_METHODID);
      return;
   }

   // if caches have been cleaned for class, it's done
   mulle_objc_methodlist_for( list, method)
   {
      if( MulleObjectInvalidateSecondLevelCacheEntry( cls, method->descriptor.methodid))
         break;
   }
}


//
// TODO: Can the two cache levels create a race of some sort ??
//       So that the first level gets filled again, and poisons the second
//       level ?
//
static void   MulleObjectInvalidateCaches( struct _mulle_objc_class *cls,
                                           struct _mulle_objc_methodlist *list)
{
   _mulle_objc_class_invalidate_caches_default( cls, list);

   MulleObjectInvalidateSecondLevelCache( cls, list);
}


void   MulleObjectSetAutolockingEnabled( Class self, BOOL flag)
{
   struct _mulle_objc_infraclass   *infra;
   struct _mulle_objc_class        *cls;

   infra = (struct _mulle_objc_infraclass *) self;
   cls   = _mulle_objc_infraclass_as_class( infra);

   if( flag)
   {
//   // search superclass, but don't inherit anything from myself
//      cls->inheritance |= MULLE_OBJC_CLASS_DONT_INHERIT_CLASS
//                          | MULLE_OBJC_CLASS_DONT_INHERIT_CATEGORIES
//                          | MULLE_OBJC_CLASS_DONT_INHERIT_PROTOCOLS
//                          | MULLE_OBJC_CLASS_DONT_INHERIT_PROTOCOL_CATEGORIES:
//   // since we are clobbering with MULLE_OBJC_CLASS_DONT_INHERIT_PROTOCOL_CATEGORIES
//   // the initialize of MulleObjCThreadSafe won't run, so we do this manually
      _mulle_objc_class_set_state_bit( cls, MULLE_OBJC_CLASS_IS_NOT_THREAD_AFFINE);
   }
   else
   {
//      cls->inheritance &= ~(MULLE_OBJC_CLASS_DONT_INHERIT_CLASS
//                            | MULLE_OBJC_CLASS_DONT_INHERIT_CATEGORIES
//                            | MULLE_OBJC_CLASS_DONT_INHERIT_PROTOCOLS);
      _mulle_objc_class_clear_state_bit( cls, MULLE_OBJC_CLASS_IS_NOT_THREAD_AFFINE);
   }
}


+ (void) initialize
{
   struct _mulle_objc_impcache                   *fcache;
   struct _mulle_objc_impcachepivot              *cachepivot;
   struct _mulle_objc_class                      *cls;
   struct _mulle_objc_universe                   *universe;
   struct mulle_allocator                        *allocator;
   static struct _mulle_objc_impcache_callback   threadsafe_callback;
   extern struct _mulle_objc_impcache_callback   _mulle_objc_impcache_callback_normal;
   int                                           was_needed;

   if( ! [self conformsToProtocol:@protocol( MulleAutolockingObject)])
      return;

   MulleObjectSetAutolockingEnabled( self, YES);

   cls = _mulle_objc_infraclass_as_class( self);
   if( _mulle_objc_class_get_userinfo( cls))
      return;

   cls->invalidate_caches = MulleObjectInvalidateCaches;

   memcpy( &threadsafe_callback,
           &_mulle_objc_impcache_callback_normal,
           sizeof( threadsafe_callback));

   threadsafe_callback.refresh_method_nofail      = _MulleObjectRefreshMethodNofail,
   threadsafe_callback.refresh_supermethod_nofail = _MulleObjectRefreshSuperMethodNofail,

   // code for +initialize
   // when the cache is swapped, the callbacks of the old cache are
   // copied to the grown instance
   universe  = _mulle_objc_class_get_universe( cls);
   allocator = _mulle_objc_universe_get_allocator( universe);

   // non-threadsafe methods are all others, so we can just use the default
   // lookup, install a cache now
   fcache    = mulle_objc_impcache_new( 128, NULL, allocator);

   cachepivot = (struct _mulle_objc_impcachepivot *) &cls->userinfo;
   _mulle_objc_impcachepivot_convenient_swap( cachepivot, fcache, universe);

   //
   // DO the cache change at the very last moment, so that no Objective-C
   // methods are triggered.
   //
   // setup instance cache code, which will only search for threadsafe
   // methods, class methods are initialized by default code
   was_needed = _mulle_objc_class_setup_initial_cache_if_needed( cls,
                                                                 &threadsafe_callback);
   assert( was_needed);
   MULLE_C_UNUSED( was_needed);
}


+ (void) deinitialize
{
   struct _mulle_objc_impcachepivot   *cachepivot;
   struct _mulle_objc_class           *cls;
   struct _mulle_objc_infraclass      *infra;
   struct _mulle_objc_universe        *universe;

   infra = (struct _mulle_objc_infraclass *) self;
   cls   = _mulle_objc_infraclass_as_class( infra);
   if( ! _mulle_objc_class_get_userinfo( cls))
      return;

   universe   = _mulle_objc_class_get_universe( cls);
   cachepivot = (struct _mulle_objc_impcachepivot *) &cls->userinfo;
   _mulle_objc_impcachepivot_convenient_swap( cachepivot, NULL, universe);

   // memo, how does that get rid of the icache though ?
}


- (void *) __lockingForward:(void *) parameter
{
//
// the idea here was to separate self from __target which would then be
// proxied forward to. alas its not so easy, because we would have to
// change more in the code above, which makes it seem not very useful
//
   mulle_objc_implementation_t   imp;
   mulle_objc_methodid_t         methodid;
   NSRecursiveLock               *lock;
   void                          *rval;

   methodid = (mulle_objc_methodid_t) _cmd;

   imp  = MulleObjectGetForwardImp( self, methodid);
   lock = __lock; // can be NULL

   // it's vital, that we increment and decrement the identical lock
   // for performance reasons, we don't retain it (users responsibility
   // not to torch it)
   if( lock)
      _MulleObjCRecursiveLockLock( lock);

#ifdef NDEBUG
   rval = mulle_objc_implementation_invoke( imp, self, methodid, parameter);
#else
   // mulle_test_trace( "About to invoke imp=%p self=%p methodid=%x\n", imp, self, methodid);
   @try
   {
      // mulle_test_trace( "Inside try\n");
      rval = mulle_objc_implementation_invoke( imp, self, methodid, parameter);
      // mulle_test_trace( "End try\n");
   }
   @catch( id exception)
   {
      struct _mulle_objc_universe   *universe;

      universe = _mulle_objc_object_get_universe( self);
      // mulle_test_trace( "In catch\n");

      __mulle_objc_universe_raise_internalinconsistency( universe,
                               "An exception %@ is passing thru a -[%@ %s] "
                               "method call, which will lead to a deadlock",
                               exception,
                               MulleObjCObjectGetClass( self),
                               mulle_objc_universe_lookup_methodname( universe, methodid));
   }
   // mulle_test_trace( "Invoke completed\n");
#endif
   if( lock)
      _MulleObjCRecursiveLockUnlock( lock);

   return( rval);
}


- (void *) __lockingSuperForward:(void *) parameter
{
   void                          *rval;
   NSRecursiveLock               *lock;
   mulle_objc_implementation_t   imp;
   mulle_objc_methodid_t         methodid;

   methodid = (mulle_objc_methodid_t) _cmd;

   imp  = MulleObjectGetSuperForwardImp( self, methodid);
   lock = ((struct { @defs( MulleObject); } *) self)->__lock; // can be NULL

   // it's vital, that we increment and decrement the identical lock
   // for performance reasons, we don't retain it (users responsibility
   // not to torch it)
   if( lock)
      _MulleObjCRecursiveLockLock( lock);

#ifdef NDEBUG
   rval = mulle_objc_implementation_invoke( imp, self, methodid, parameter);
#else
   @try
   {
      rval = mulle_objc_implementation_invoke( imp, self, methodid, parameter);
   }
   @catch( id exception)
   {
      struct _mulle_objc_universe   *universe;

      universe = _mulle_objc_object_get_universe( self);
      __mulle_objc_universe_raise_internalinconsistency( universe,
                               "An exception %@ is passing thru a -[%@ %s] "
                               "method call, which will lead to a deadlock",
                               exception,
                               MulleObjCObjectGetClass( self),
                               mulle_objc_universe_lookup_methodname( universe, methodid));
   }
#endif
   if( lock)
      _MulleObjCRecursiveLockUnlock( lock);

   return( rval);
}


+ (instancetype) locklessObject
{
   id   obj;

   obj = [self instantiate];
   obj = [obj initNoLock];
   return( obj);
}


- (instancetype) initNoLock
{
#if MULLE_OBJC_TAO_OBJECT_HEADER
   struct _mulle_objc_objectheader   *header;
#endif

   self = [super init];

   // This particular object is really single threaded now, so we have to
   // turn it into thread affine until it gains a lock. As the object
   // purports to be threadsafe though, you must give it a lock before
   // then moving it over into a thread otherwise you'll get an assert
   //
   if( self)
   {
#if MULLE_OBJC_TAO_OBJECT_HEADER
      header = _mulle_objc_object_get_objectheader( self);
      _mulle_objc_objectheader_set_thread_id( header, mulle_thread_id());
#endif
   }

   return( self);
}


- (instancetype) init
{
   self   = [super init];
   __lock = [NSRecursiveLock new];
   return( self);
}


- (void) dealloc
{
   [__lock release];
   [super dealloc];
}


- (void) finalize
{
   _MulleObjectLock( self);
   _MulleObjCInstanceClearProperties( self, MulleObjCPropertyClearOnlyReadOnly);
   _MulleObjectUnlock( self);
   [super finalize];
}


- (void) lock
{
   _MulleObjectLock( self);
}


- (void) unlock
{
   _MulleObjectUnlock( self);
}


- (BOOL) tryLock
{
   return( _MulleObjectTryLock( self));
}


//
// How this looks in "real" life. The MulleObject method dispatcher will always
// unlock the identical lock it used for locking.
//
//  | Action                                         | Shared Lock
//  |------------------------------------------------|--------------------
//  |                                                |    0
//  | > [view doStuff]                               | -> 1
//  |    > [view removeSubview:subview]              | -> 2
//  |        > [subview removeFromSuperview]         | -> 3
//  |           > [subview _removeFromSuperview]     | -> 4
//  |                [subview shareRecursiveLockWithObject:nil] | THREADSAFE
//  |           < [subview _removeFromSuperview]     | -> 3
//  |        < [subview removeFromSuperview]         | -> 2
//  |    < [view removeSubview:subview]              | -> 1
//  | < [view doStuff]                               | -> 0
//
// If we allowed share / share2 lets see what happens:
//
//  | Action                                    | View Lock  | Subview Lock
//  |-------------------------------------------|------------|-------
//  |                                           |    0       |    0
//  | > [view doStuff]                          | -> 1       |
//  |    > [view addSubview:subview]            | -> 2       |
//  |       > [subview willAddToSuperview:view] |            | -> 1
//  |       < [subview willAddToSuperview:view] |            | -> 0
//  |         [subview shareRecursiveLockWithObject:view]    | THREADSAFE |
//  |       > [subview didAddToSuperview:view]  | -> 3       |
//  |       < [subview didAddToSuperview:view]  | -> 2       |
//  |    < [view removeSubview:subview]         | -> 1       |
//  | < [view doStuff]                          | -> 0       |
//
// Looks like its harmless..
//
// Funnily enough, because the lock is not reread for unlocking the proper
// lock count is still achieved, even if the lock is no longer in use by
// any object (can't reap the pool inbetween though)
//
//  | Action                                    | View Lock  | Subview Lock
//  |-------------------------------------------|------------|-------
//  |                                           |    0       |    0
//  | > [subview doStuff]                       |            | -> 1
//  |    > [view addSubview:subview]            | -> 1       |
//  |       > [subview willAddToSuperview:view] |            | -> 2
//  |       < [subview willAddToSuperview:view] |            | -> 1
//  |         [subview shareRecursiveLockWithObject:view]    | THREADSAFE |
//  |       > [subview didAddToSuperview:view]  | -> 2       |
//  |       < [subview didAddToSuperview:view]  | -> 1       |
//  |    < [view removeSubview:subview]         | -> 0       |
//  | < [subview doStuff]                       |            | -> 0
//

- (void) didShareRecursiveLock:(NSRecursiveLock *) lock
{
   //
   // if we have no lock (any more), change affinity to current thread
   // otherwise we iz now threadsafe
   //
   _mulle_objc_object_set_thread_id( (struct _mulle_objc_object *) self,
                                     lock
                                     ? mulle_objc_object_is_threadsafe
                                     : mulle_thread_id());
}


- (void) shareRecursiveLock:(NSRecursiveLock *) lock
{
   // if we share with ourself, hmm just ignore or warn ?
   if( lock == self->__lock)
      return;

   // if someone gives nil, this could mean return to former glory ? but 
   // then just give use a new instance
   // if( ! lock)
   //    abort();

      //
      // Ok so we get another lock and this could be already locked by 
      // a) us (no problem its recursive)
      // b) someone else... in which case we could deadlock if the other
      //    thread is also trying to call our object, so what's the advantage
      //    of locking it ? I see none. The way MulleObject is designed our
      //    old lock will recursively unlock and the new lock will be used
      //    with the next unwrapped call

   [self->__lock autorelease];
   self->__lock = [lock retain];
   [self didShareRecursiveLock:lock];
}


- (void) shareRecursiveLockWithObject:(MulleObject *) other
{
   assert( ! other || [other isKindOfClass:[MulleObject class]]);
  
   [self shareRecursiveLock:other ? other->__lock : nil];
}

@end


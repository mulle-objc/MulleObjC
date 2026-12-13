//
//  MulleObjCStandard.m
//  MulleObjC
//
//  Copyright (c) 2024 Nat! - Mulle kybernetiK.
//  All rights reserved.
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
#import "import-private.h"

#import "MulleObjCStandardImplementation-Private.h"

#import "MulleObjCFunctions.h"
#import "MulleObjCProperty.h"
#import "NSAutoreleasePool.h"
#import "mulle-objc-universefoundationinfo-private.h"


id   MulleObjCStandardAlloc( id self, SEL sel, void *param)
{
   return( _MulleObjCStandardAllocInline( self, sel, param));
}


id   MulleObjCStandardInit( id self, SEL sel, void *param)
{
   return( _MulleObjCStandardInitInline( self, sel, param));
}


id   MulleObjCStandardNew( id self, SEL sel, void *param)
{
   return( _MulleObjCStandardNewInline( self, sel, param));
}


id   MulleObjCStandardAutorelease( id self, SEL sel, void *param)
{
   return( _MulleObjCStandardAutoreleaseInline( self, sel, param));
}


void   *MulleObjCStandardDealloc( id self, SEL sel, void *param)
{
   _MulleObjCStandardDeallocInline( self, sel);
   return( NULL);
}


void   *MulleObjCStandardFinalize( id self, SEL sel, void *param)
{
   _MulleObjCStandardFinalizeInline( self, sel);
   return( NULL);
}


void   *MulleObjCStandardRelease( id self, SEL sel, void *param)
{
   _MulleObjCStandardReleaseInline( self, sel);
   return( NULL);
}


id   MulleObjCStandardRetain( id self, SEL sel, void *param)
{
   return( _MulleObjCStandardRetainInline( self, sel, param));
}


NSUInteger   MulleObjCStandardRetainCount( id self, SEL sel, void *param)
{
   return( _MulleObjCStandardRetainCountInline( self, sel, param));
}


id   MulleObjCStandardSelf( id self, SEL sel, void *param)
{
   return( _MulleObjCStandardSelfInline( self, sel, param));
}

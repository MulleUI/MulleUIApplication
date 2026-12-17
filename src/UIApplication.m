//
//  UIApplication.m
//  MulleUIApplication
//
//  Copyright (c) 2018 Nat! - Mulle kybernetiK.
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
#import "UIApplication.h"

#import "import-private.h"

#import "import-project.h"

#include <errno.h>
#include <math.h>
#include <stdlib.h>
#include <string.h>

// poll(2) is POSIX. Windows has no single equivalent: pipes need
// PeekNamedPipe and sockets WSAPoll. That wait now exists once, for every
// client, as mulle_windows_poll in MulleObjCWindowsFoundation, where
// NSRunLoop( Windows) uses it. This library's Windows build does not link the
// OS foundation though, so descriptors stay unsupported here and
// -addFileDescriptor:events:source: returns NO until that dependency is added.
#if defined( _WIN32)
#  define __MULLE_UI_HAVE_POLL  0
#else
#  include <poll.h>
#  define __MULLE_UI_HAVE_POLL  1
#endif


// A registered descriptor and its owner, kept in two parallel arrays so that
// poll(2) can take the pollfd array directly.


#define MAX_TIMERHOLES    8
//#define RUN_DEBUG


struct UIApplicationTimer
{
   mulle_absolutetime_t   timestamp;
   NSTimer                *timer;
   id <UITimerReceiver>   receiver;
   // 0.0: use the timer's own repeat interval. A host that knows its timer
   // should tick faster or slower can override it (see
   // -setRepeatTimeInterval:forTimer:).
   mulle_relativetime_t   repeatInterval;
};


enum application_state
{
   Idle,
   CheckWindows,
   CloseWindows,
   DrawAndSwap,
   FireTimers,
   InvokeMethods,
   PollEvents,
   PollGamepads,
   WindowPropertyChanges,
   ProcessEvents,
   Finished,
   Terminating,
   Terminated
};


@interface NSObject( Declare)

- (void) _setPrimary:(BOOL) flag;

@end



MULLE_UI_APPLICATION_GLOBAL_VAR
UIApplication   *UIApp;

MULLE_UI_APPLICATION_GLOBAL_VAR
BOOL            UIApplicationRequestRunLoopBreak;


@interface UIApplication( Declare)

// don't call these yourself
- (void) loadStandardCursors;
- (void) removeStandardCursors;
- (void) removeCustomCursors;
- (void) removeAllTimers;
- (void) removeAllWindows;
- (void) removeAllInvocations;
- (void) pollEventsBeforeWindowTeardown;

- (mulle_relativetime_t) _runLoopWaitTimeout:(mulle_relativetime_t) deadline;
- (void) _serviceRunLoopFileDescriptors;
- (BOOL) _drainFileDescriptors;

@end 


@implementation NSObject( UIApplication)

- (BOOL) __isUIApplication
{
   return( NO);
}

@end


@implementation UIApplication

static struct
{
   NSUInteger   _debuggingFlags;
} ClassStatic;


static void   UIApplicationInitializeDebuggingFlags( Class self)
{
   char   *s;

   // don't rerun for subclass
   if( MulleObjCClassGetID( self) != @selector( UIApplication))
      return;

   s = getenv( MULLE_C_STRINGIFY( UIApplication) "DebuggingFlags");
   if( ! s)
      s = getenv( "UIDebuggingFlags");
   if( s)
      ClassStatic._debuggingFlags = strtol( s, NULL, 0);
}


+ (void) setDebuggingFlags:(NSUInteger) flag   MULLE_OBJC_THREADSAFE_METHOD
{
   ClassStatic._debuggingFlags = flag;
}



//
// TODO: this is an Objective-C problem, that if you subclass UIApplication
//       then initialize will be called first on UIApplication, which will
//       call "its" +os_initialize, so you can't really override it. Later
//       your subclass will call os_initialize again, now initializing a 
//       a second time. Your initialize needs to call os_deinitialize before
//       calling os_initialize again. Super bad. Solution ? Change the 
//       default behaviour of +initialize to _not_ be called when there
//       is no immediate implementation ?
//
+ (void) initialize
{
   [super initialize];  // call singleton initialize ?
   UIApplicationInitializeDebuggingFlags( self);

   if( [self respondsToSelector:@selector( os_initialize)])
      [self os_initialize];
}


//
// deinitialize runs once for every class in the universe teardown, so a
// subclass of UIApplication is passed through this method as well, with
// itself as the receiver. The OS layer is process-wide (GLFW is initialized
// once for the program, see the TODO above), so only UIApplication's own call
// may tear it down: a second +os_deinitialize polls and terminates a library
// that is already terminated, which is a crash in the wayland backend.
//
+ (void) deinitialize
{
   if( self != [UIApplication class])
      return;

   if( [self respondsToSelector:@selector( os_deinitialize)])
      [self os_deinitialize];
}


- (BOOL) __isUIApplication
{
   return( YES);
}


#pragma clang diagnostic ignored "-Wobjc-method-access"
+ (instancetype) sharedInstance
{
   if( ! UIApp)
      UIApp = [super sharedInstance];
   return( UIApp);
}


// non-creating, for code that only wants the clock if an app exists
+ (UIApplication *) existingInstance
{
   return( UIApp);
}


- (instancetype) init
{
   struct mulle_allocator   *allocator;

   if( mulle_objc_global_check_universe( __MULLE_OBJC_UNIVERSENAME__) != mulle_objc_universe_is_ok)
   {
      MulleUILog( "Not all classes have been loaded by the runtime.\nUse MULLE_OBJC_TRACE_DEPENDENCY=YES for debugging.\n");
      abort();
   }

   assert( [NSThread mulleIsMainThread]);

#ifdef UIAPPLICATION_DEBUGGING_FLAGS
   _debuggingFlags = UIAPPLICATION_DEBUGGING_FLAGS;
#else
   _debuggingFlags = ClassStatic._debuggingFlags;
#endif
   if( _debuggingFlags)
      MulleUILog( "init");

   [self _initResourceStorage:&_resourceStorage];

   allocator = MulleObjCInstanceGetAllocator( self);
   mulle_array_init( &_screens,
                     2,
                     &MulleObjCContainerRetainKeyCallback,
                     allocator);
   _screensLock = [NSLock new];

   allocator = MulleObjCInstanceGetAllocator( self);

   mulle_pointerarray_init( &_gamepads,
                            4,
                            allocator);
   _gamepadsLock = [NSLock new];


   mulle_map_init( &_standardCursors,
                   n_UICursorStandardShapes,
                   (struct mulle_container_keyvaluecallback *) &_MulleObjCContainerIntegerKeyPointerValueCallback,
                   allocator);

   _customCursorLock = [NSLock new];
   mulle_map_init( &_customCursors,
                   0,
                   (struct mulle_container_keyvaluecallback *) &_MulleObjCContainerCopiedCStringPointerValueCallback,
                   allocator);

   mulle_array_init( &_windows,
                     4,
                     &MulleObjCContainerRetainKeyCallback,
                     allocator);

   mulle_structarray_init( &_timers,
                           sizeof( struct UIApplicationTimer),
                           alignof( struct UIApplicationTimer),
                           0,
                           allocator);
   _timersLock = [NSLock new];

   _mulle_pointermultififo_init( &_invocationList, 128, allocator);

   _bouncerSignature = [[self methodSignatureForSelector:@selector( _synchronousInvoke:conditionLock:)] retain];

   if( [self respondsToSelector:@selector( os_init)])
      [self os_init];

   [self loadStandardCursors];

   return( self);
}


- (MulleObjCTAOStrategy) mulleTAOStrategy
{
   return( MulleObjCTAOKnownThreadSafeMethods);
}


- (void) finalize
{
   [self terminate];

   [self _finalizeResourceStorage:&_resourceStorage];

   if( UIApp == self)
      UIApp = nil;

   [super finalize];
}


- (void) dealloc
{
   id   gamepad;

   assert( [NSThread mulleIsMainThread]);

   [self _doneResourceStorage:&_resourceStorage];

   [_bouncerSignature release];

   assert( _mulle_pointermultififo_read_barrier( &_invocationList) == NULL);
   _mulle_pointermultififo_done( &_invocationList);

   [_timersLock release];
   mulle_structarray_done( &_timers);
   mulle_array_done( &_windows);

   [_customCursorLock release];
   mulle_map_done( &_customCursors);

   [_gamepadsLock release];
   mulle_pointerarray_for( &_gamepads, gamepad)
   {
      [gamepad release];
   }
   mulle_pointerarray_done( &_gamepads);

   [_eventPlayer release];

   [_screensLock release];
   mulle_array_done( &_screens);

   mulle_map_done( &_standardCursors);

   [self removeAllFileDescriptors];
   free( _pollFDs);
   free( _pollSources);

   [super dealloc];
}


- (struct MulleUIResourceStorage *) _resourceStorage  MULLE_OBJC_THREADSAFE_METHOD
{
   return( &_resourceStorage);
}

/*
 *
 */

// assume all windows thread are quiescent now... else why call terminate :)


- (int) terminate
{
   assert( [NSThread mulleIsMainThread]);

   //
   // -terminate tears the graphics contexts down synchronously. Called from a
   // frame callback (willDrawFrame:, didDrawFrame:, a raw frame callback, ...)
   // the contexts are still inside beginRender:/endRender, so finalizing them
   // here aborts (see CGContext -finalize). Refuse and name the safe API
   // instead of deferring silently.
   //
   if( _state == DrawAndSwap)
      MulleObjCThrowInternalInconsistencyExceptionUTF8String(
         "UIApplication: -terminate must not be called while a "
         "frame is rendering (from a frame callback).\n"
         "Use -requestTerminate instead, which defers the teardown "
         "until the current frame has finished.");

   UIApplicationLog( "terminate called (state=%lu)", (unsigned long) _state);
   UIApplicationRequestRunLoopBreak = YES;
   if( _state == Terminated)
      return( _returnStatus);

   _state = Terminating;

   [self setEventPlayer:nil];
   UIApplicationLog( "terminate: removeAllInvocations");
   [self removeAllInvocations];
   UIApplicationLog( "terminate: removeAllTimers");
   [self removeAllTimers];

   // drain what the backend queued while there is a window left to dispatch
   // it to, see -pollEventsBeforeWindowTeardown
   [self pollEventsBeforeWindowTeardown];

   UIApplicationLog( "terminate: removeAllWindows");
   [self removeAllWindows];
   UIApplicationLog( "terminate: removeAllWindows done");

   if( [self respondsToSelector:@selector( os_finalize)])
      [self os_finalize];

   [self removeCustomCursors];
   [self removeStandardCursors];

   _state = Terminated;

   return( _returnStatus);
}


- (void) invokeOnMainThread:(NSInvocation *) invocation  MULLE_OBJC_THREADSAFE_METHOD
{
   if( ! invocation)
      return;

   // Even if we are the mainThread we want to keep the sequence of the
   // invocations as stored in the _invocationList and only "fire" them off at
   // a predefined sequence point in the runLoop. So we don't special case this
   // if( [NSThread mulleIsMainThread])
   //    [invocation invoke];

   // TODO: use -mulleImmutableCopyArguments, which doesn't exist yet (?)
   [invocation retainArguments];
   [invocation mulleRelinquishAccess];

   for(;;)
   {
      if( ! _mulle_pointermultififo_write( &_invocationList, invocation))
         break;

      switch( errno)
      {
      case EBUSY :  // just busy, we wait... this should happen really rarely
         mulle_thread_yield();
         break;

      default :
         MulleObjCThrowErrnoExceptionUTF8String( "invocation fifo problem");
      }
   }
}


// TODO: explain why this is not a MulleInvocationQueue
- (void) runInvocations
{
   NSInvocation   *invocation;

   assert( [NSThread mulleIsMainThread]);

   // maybe name "extract"
   while( (invocation = _mulle_pointermultififo_read_barrier( &_invocationList)))
   {
      [invocation mulleGainAccess];
      [invocation invoke];
   }
}


- (void) removeAllInvocations
{
   NSInvocation   *invocation;

   assert( [NSThread mulleIsMainThread]);

   // maybe name "extract"
   while( (invocation = _mulle_pointermultififo_read_barrier( &_invocationList)))
   {
      // coded like runInvocations for least surprises
      [invocation mulleGainAccess];
   }
}


- (void) _synchronousInvoke:(NSInvocation *) invocation
              conditionLock:(NSConditionLock *) lock
{
   assert( [NSThread mulleIsMainThread]);

   [lock lockWhenCondition:0];  // this can not not work
   [invocation invoke];
   [invocation mulleRetainReturnValue];
   [invocation mulleRelinquishAccess];
   [lock unlockWithCondition:1]; // this will not block either
}


//
// if waitUntilDone is set to YES, you can get the return value
// from the invocation!!! In this case the invocation w
//
- (void) invokeOnMainThread:(NSInvocation *) invocation
              waitUntilDone:(BOOL) flag
{
   NSConditionLock   *lock;
   NSInvocation      *bouncer;

   if( ! flag)
   {
      [self invokeOnMainThread:invocation];
      return;
   }

   //
   // A special case, if we are the main thread we could deadlock ourselfs.
   // So we just run it now, circumventing any stored invocations.
   //
   if( [NSThread mulleIsMainThread])
   {
      [invocation invoke];
      return;
   }

   // keep invocation around for return value
   //[invocation retain];

   // we lock the condition lock and as long as its locked with condition
   // 0, the invocation is running... Need a new lock for every caller..
   // TODO: pool them
   lock = [[NSConditionLock alloc] initWithCondition:0];
   {
      // so we create a second invocation that will wrap the first one

      // TODO: can't we "just" call NSInvocationConstructor which would be an
      // empty root class with an unknown method and then NSInvocationConstructor
      // could figure everything out by itself and construct a NSInvocation by
      // itself ?
      //
      bouncer = [NSInvocation invocationWithMethodSignature:_bouncerSignature];

      [bouncer setTarget:self];
      [bouncer setSelector:@selector( _synchronousInvoke:conditionLock:)];
      [bouncer setArgument:&invocation
                  atIndex:2];
      [bouncer setArgument:&lock
                  atIndex:3];

      // we can't really catch exceptions with this though.. without extending
      // NSInvocation
      [self invokeOnMainThread:bouncer];
   }
   [lock lockWhenCondition:1];  // block until invocation is through

   // get invocation back (and autorelease)
   [invocation mulleGainAccess];

   // rare that we don't autorelease here, but...
   // we can't get exceptions from the invocation anyway, and I want the
   // lock to be gone ASAP, because there could be OS limits...
   [lock release];
}



- (void) setEventPlayer:(id) player
{
   assert( [NSThread mulleIsMainThread]);
   if( player == _eventPlayer)
      return;
   if( _eventPlayer)
      [_eventPlayer autorelease];
   _eventPlayer = [player retain];
}


- (id) eventPlayer
{
   assert( [NSThread mulleIsMainThread]);
   return( _eventPlayer);
}



/*
 * UIScreen
 */
- (NSInteger) _indexOfScreen:(id <UIScreen>) screen
{
   uintptr_t   found;

   assert( [NSThread mulleIsMainThread]);

   found = mulle_array_find_in_range_identical( &_screens,
                                                screen,
                                                mulle_range_make_all());
   return( found == mulle_not_found_e ? NSNotFound : (NSInteger) found);
}


- (NSUInteger) numberOfScreens
{
   NSUInteger   count;

   NSLockingDo( _screensLock)
   {
      count = mulle_array_get_count( &_screens);
   }

   return( count);
}


- (id <UIScreen>) screenAtIndex:(NSUInteger) i
{
   NSUInteger      n;
   id <UIScreen>   screen;

   screen = nil;
   NSLockingDo( _screensLock)
   {
      n = mulle_array_get_count( &_screens);
      if( i < n)
      {
         screen = mulle_array_get( &_screens, i);
         screen = [[screen retain] autorelease];
      }
   }

   return( screen);
}


- (id <UIScreen>) primaryScreen
{
   return( [self screenAtIndex:0]);
}


- (void) _addScreen:(id <UIScreen>) screen
{
   assert( screen);
   assert( [NSThread mulleIsMainThread]);

   NSLockingDo( _screensLock)
   {
      assert( [self _indexOfScreen:screen] == NSNotFound);
      mulle_array_add( &_screens, screen);
   }
}


- (void) _removeScreen:(id <UIScreen>) screen
{
   NSInteger   found;

   NSLockingDo( _screensLock)
   {
      found = [self _indexOfScreen:screen];
      if( found != NSNotFound)
      {
         [screen mullePerformFinalize]; // lop off connection to GLFW
         mulle_array_remove_in_range( &_screens, mulle_range_make( found, 1));
      }
   }
}


- (id <UIScreen>) screenForFrame:(CGRect) frame
            primaryIfNoneMatches:(BOOL) primaryIfNoneMatches
{
   id <UIScreen>   screen;
   id <UIScreen>   best;
   double          largestArea;
   double          area;
   CGRect          intersection;
   CGRect          canvas;
   NSUInteger      i, n;

   best        = nil;
   largestArea = 0.0;

   NSLockingDo( _screensLock)
   {
      n = mulle_array_get_count( &_screens);
      for( i = 0; i < n; i++)
      {
         screen       = mulle_array_get( &_screens, i);
         canvas       = [screen canvas];
         intersection = CGRectIntersection( frame, canvas);
         area         = intersection.size.width * intersection.size.height;
         if( area > largestArea || (i == 0 && primaryIfNoneMatches))
         {
            largestArea = area;
            best        = screen;
         }
      }
      best = [[best retain] autorelease];
   }

   return( best);
}


- (NSUInteger) getScreens:(id <UIScreen> *) screens
                 maxCount:(NSUInteger) maxCount
        intersectingFrame:(CGRect) frame
{
   id <UIScreen>   screen;
   CGRect          canvas;
   NSUInteger      i, n;
   NSUInteger      count;

   assert( screens || ! maxCount);

   count = 0;
   NSLockingDo( _screensLock)
   {
      n = mulle_array_get_count( &_screens);
      for( i = 0; i < n; i++)
      {
         screen = mulle_array_get( &_screens, i);
         canvas = [screen canvas];
         if( CGRectIntersectsRect( frame, canvas))
         {
            if( count < maxCount)
               screens[ count] = [[screen retain] autorelease];
            ++count;
         }
      }
   }

   return( count);
}


/*
 * UIGamepad
 */
//
// A gamepad is identified by its osIndex and its object, because the GUID
// is a product id (two identical pads share it) and the osIndex alone can be
// reused by a different pad after a replug. The object keeps the identity
// exact for add/remove, the osIndex makes "same physical pad" stable across
// unplug/replug events, which deliver a fresh object.
//
// If the gamepad is not present, *firstHoleIndex is set to the first empty
// slot, so that holes get reused instead of growing the array forever.
//
static NSUInteger   UIApplicationIndexOfGamepad( UIApplication *self,
                                                 id <UIGamepad> gamepad,
                                                 NSUInteger *firstHoleIndex,
                                                 BOOL locking)
{
   NSInteger    osIndex;
   NSUInteger   i;
   NSUInteger   index;
   NSUInteger   osIndexIndex;
   NSLock       *lock;
   id <UIGamepad>   other;

   index        = NSNotFound;
   osIndexIndex = NSNotFound;
   osIndex      = [gamepad osIndex];

   if( firstHoleIndex)
      *firstHoleIndex = NSNotFound;

   lock = locking ? self->_gamepadsLock : nil;
   NSLockingDo( lock)
   {
      i = 0;
      mulle_pointerarray_for( &self->_gamepads, other)
      {
         if( ! other)  // hole
         {
            if( firstHoleIndex && *firstHoleIndex == NSNotFound)
               *firstHoleIndex = i;
            i++;
            continue;
         }
         if( other == gamepad)
         {
            index = i;
            break;
         }
         if( osIndexIndex == NSNotFound && [other osIndex] == osIndex)
            osIndexIndex = i;
         i++;
      }

      // not the exact object, but the same OS slot
      if( index == NSNotFound)
         index = osIndexIndex;
   }

   // if it's not in a hole and not in the array, it belongs in the first hole
   if( index == NSNotFound && firstHoleIndex)
      index = *firstHoleIndex;

   return( index);
}


- (NSUInteger) indexOfGamepad:(id <UIGamepad>) gamepad
{
   return( UIApplicationIndexOfGamepad( self, gamepad, NULL, YES));
}


//
// exact object only, no osIndex fallback (used by removal)
//
static NSUInteger   UIApplicationLocalIndexOfGamepad( UIApplication *self,
                                                      id <UIGamepad> gamepad)
{
   NSUInteger      i;
   NSUInteger      index;
   id <UIGamepad>  other;

   index = NSNotFound;
   i     = 0;
   mulle_pointerarray_for( &self->_gamepads, other)
   {
      if( other == gamepad)
      {
         index = i;
         break;
      }
      i++;
   }
   return( index);
}


- (NSUInteger) numberOfGamepads
{
   NSUInteger   count;

   NSLockingDo( _gamepadsLock)
   {
      count = _numberOfGamepads;
   }

   return( count);
}


- (NSUInteger) numberOfGamepadSlots
{
   NSUInteger   count;

   NSLockingDo( _gamepadsLock)
   {
      count = mulle_pointerarray_get_count( &_gamepads);
   }

   return( count);
}


- (void) _addGamepad:(id <UIGamepad>) gamepad
{
   NSUInteger      index;
   NSUInteger      firstHole;
   id <UIGamepad>  old;

   assert( gamepad);

   old = nil;
   NSLockingDo( _gamepadsLock)
   {
      // exact object or same osIndex, or (re)uses the first hole
      index = UIApplicationIndexOfGamepad( self, gamepad, &firstHole, NO);
      if( index == NSNotFound)
         index = mulle_pointerarray_get_count( &_gamepads);
      else
      {
         // an existing entry, replace the stale one
         old = mulle_pointerarray_get_zeroing( &_gamepads, index);
         if( old)
         {
            old = [old retain];
            _numberOfGamepads--;
         }
      }

      [gamepad retain];
      mulle_pointerarray_set_zeroing( &_gamepads, index, gamepad);
      _numberOfGamepads++;
   }

   //
   // drop the temporary retain from above (deferred, so an autoreleased
   // Gamepad in the call stack stays alive) and the reference that the array
   // owned for the replaced Gamepad. The pointerarray does not release, so
   // without the second drop every replacement leaked its predecessor.
   //
   [old autorelease];
   [old release];
}


- (void) _removeGamepad:(id <UIGamepad>) gamepad
{
   NSUInteger      index;
   id <UIGamepad>  old;

   assert( gamepad);

   old = nil;
   NSLockingDo( _gamepadsLock)
   {
      //
      // remove only this exact object: a disconnect for an already unplugged
      // pad must not evict its replacement at the same osIndex
      //
      index = UIApplicationLocalIndexOfGamepad( self, gamepad);
      if( index != NSNotFound)
      {
         old = mulle_pointerarray_get_zeroing( &_gamepads, index);
         if( old)
         {
            old = [old retain];
            mulle_pointerarray_set_zeroing( &_gamepads, index, NULL);
            _numberOfGamepads--;
         }
      }
   }

   // finalize outside of the lock, it may call back into the OS backend
   [old mullePerformFinalize]; // lop off connection to GLFW
   //
   // drop the temporary retain from above (deferred, so the finalize above
   // and any callback still see a live Gamepad) and the reference that the
   // array owned for this pad. The pointerarray does not release, so without
   // the second drop every removed pad leaked.
   //
   [old autorelease];
   [old release];
}


- (id <UIGamepad>) gamepadAtIndex:(NSUInteger) index
{
   id <UIGamepad>   gamepad;

   NSLockingDo( _gamepadsLock)
   {
      gamepad = mulle_pointerarray_get_zeroing( &_gamepads, index);
      gamepad = [[gamepad retain] autorelease];
   }

   return( gamepad);
}


/*
 * UIWindow
 */
- (NSInteger) _indexOfWindow:(id <UIWindow>) window
{
   uintptr_t   found;

   assert( [NSThread mulleIsMainThread]);

   found = mulle_array_find_in_range_identical( &_windows,
                                                window,
                                                mulle_range_make_all());
   return( found == mulle_not_found_e ? NSNotFound : (NSInteger) found);
}


- (NSUInteger) numberOfWindows
{
   assert( [NSThread mulleIsMainThread]);

   return( mulle_array_get_count( &_windows));
}


- (NSUInteger) getWindows:(id <UIWindow> *) buf
                   length:(NSUInteger) length
{
   NSUInteger   n;

   assert( [NSThread mulleIsMainThread]);

   n = mulle_array_get_count( &_windows);
   if( length >= n)
      mulle_array_get_in_range( &_windows, mulle_range_make( 0, n), buf);
   return( n);
}


- (void) _notifyWindowsOfWindowCount
{
   id <UIWindow>   window;
   NSUInteger      count;

   assert( [NSThread mulleIsMainThread]);

   count = mulle_array_get_count( &_windows);
   mulle_array_for( &_windows, window)
      [window applicationDidChangeWindowCount:count];
}


- (void) addWindow:(id <UIWindow>) window
{
   assert( window);
   assert( [self _indexOfWindow:window] == NSNotFound);
   assert( [NSThread mulleIsMainThread]);

   mulle_array_add( &_windows, window);
   [window applicationDidAddWindow:self];
   [self _notifyWindowsOfWindowCount];
}


- (void) removeWindow:(id <UIWindow>) window
{
   NSInteger   found;

   assert( _state != DrawAndSwap && "don't remove windows during a frame, "
                                    "instead use something like "
                                    "glfwSetWindowShouldClose");
   assert( [NSThread mulleIsMainThread]);

   found = [self _indexOfWindow:window];
   if( found == NSNotFound)
   {
      assert( 0);
      return;
   }

   mulle_array_remove_in_range( &_windows, mulle_range_make( found, 1));
   [window applicationDidRemoveWindow:self];
   [self _notifyWindowsOfWindowCount];
}


- (void) removeAllWindows
{
   id <UIWindow>        window;
   struct mulle_array   tmp;

   assert( [NSThread mulleIsMainThread]);

   tmp = _windows;
   mulle_array_init( &_windows,
                     0,
                     tmp.callback,
                     tmp.allocator);

   mulle_array_for( &tmp, window)
   {
      [window applicationDidRemoveWindow:self];
   }

   mulle_array_done( &tmp);
}


//
// A window system backend can be left holding events that refer to a window's
// surface - GLFW's libdecor frames are one. It must not dispatch them after the
// window is destroyed (it dereferences a surface that is gone), and it cannot
// do it later either, because terminating the backend discards the display. So
// the events are drained here, while there is still a window they belong to.
//
// This is also what disposes of the wl_display_sync callback that a
// glfwPostEmptyEvent leaves behind before the display is disconnected.
//
- (void) pollEventsBeforeWindowTeardown
{
   if( ! mulle_array_get_count( &_windows))
      return;

   if( [self respondsToSelector:@selector( os_pollEvents)])
      [self os_pollEvents];
}


- (void) _closeWindows
{
   id <UIWindow>        window;
   struct mulle_array   tmp;

   assert( [NSThread mulleIsMainThread]);

   [self pollEventsBeforeWindowTeardown];

   mulle_array_init( &tmp,
                     mulle_array_get_count( &_windows),
                     mulle_array_get_callback( &_windows),
                     NULL);
   mulle_array_add_array( &tmp, &_windows, mulle_range_make_all());

   mulle_array_for( &tmp, window)
   {
      if( [window shouldClose])
      {
#ifdef RUN_DEBUG
         MulleUILog( "remove Window %#@ and finalize", window);
#endif
         [self removeWindow:window];
      }
   }

   mulle_array_done( &tmp);
}


- (id <UIWindow>) windowForOSWindowHandle:(void *) os_window
{
   id <UIWindow>   window;

   assert( [NSThread mulleIsMainThread]);

   mulle_array_for( &_windows, window)
   {
      if( [window os_window] == os_window)
         break;
   }

   return( window);
}


- (id <UIWindow>) windowAtIndex:(NSUInteger) index
{
   id <UIWindow>    window;
   NSUInteger       count;

   assert( [NSThread mulleIsMainThread]);

   count = mulle_array_get_count( &_windows);
   if( index >= count)
      return( nil);

   window = mulle_array_get( &_windows, index);

   return( window);
}


//
//
//

- (CGPixelSize) standardCursorSize
{
#if defined(_WIN32)
      return( CGPixelSizeMake( 32, 32));
#endif

#if defined(__APPLE__)
      return( CGPixelSizeMake( 32, 32));
#endif

#if defined(__linux__)
   char   *xdg_session_type = (char *) getenv("XDG_SESSION_TYPE");

   if( xdg_session_type && strcmp(xdg_session_type, "wayland") == 0)
   {
      return( CGPixelSizeMake( 32, 32));
   }
   else
   {
      return( CGPixelSizeMake( 32, 32));
   }
#else
   return( CGPixelSizeMake( 32, 32));
#endif
}


- (UICursor *) cursorWithStandardShape:(UICursorStandardShape) shape
{
   return( mulle_map_get( &_standardCursors, (void *) shape));
}


- (void) loadStandardCursors
{
   NSUInteger   shape;
   UICursor     *cursor;

   assert( [NSThread mulleIsMainThread]);

   // convenient for tests
   if( ! [self respondsToSelector:@selector( os_createStandardCursor:)])
   {
      MulleUILog( "Cursor shapes not available, as \
-[UIApplication os_createStandardCursor:] is undefined");
      return;
   }

   for( shape = 1; shape < n_UICursorStandardShapes; shape++)
   {
      cursor = [self os_createStandardCursor:shape];
      mulle_map_set( &_standardCursors, (void *) shape, cursor);
   }
}


- (void) removeStandardCursors
{
   NSUInteger   shape;
   UICursor     *cursor;

   assert( [NSThread mulleIsMainThread]);

   for( shape = 1; shape < n_UICursorStandardShapes; shape++)
   {
      cursor = mulle_map_get( &_standardCursors, (void *) shape);
      if( cursor) // can happen in tests
      {
         [self os_destroyCursor:cursor];
         mulle_map_remove( &_standardCursors, (void *) shape);
      }
   }
}


- (UICursor *) cursorForKeyUTF8String:(char *) s
{
   UICursor  *cursor;

   NSLockingDo( _customCursorLock)
   {
      cursor = mulle_map_get( &_customCursors, (void *) s);
   }
   return( cursor);
}


- (void) removeCustomCursors
{
   UICursor     *cursor;
   char         *key;

   assert( [NSThread mulleIsMainThread]);

   mulle_map_for( &_customCursors, key, cursor)
   {
      [self os_destroyCursor:cursor];
   }
   mulle_map_reset( &_customCursors);
}


- (UICursor *) registerCursorBitmap:(struct CGBitmap) bitmap
                            hotSpot:(CGPixelPoint) hotSpot
                   forKeyUTF8String:(char *) key
                scaleToStandardSize:(BOOL) flag
{
   struct CGBitmapInfo  info;
   struct CGBitmap      scaled;
   struct CGBitmap      *cursorBitmap;
   UICursor             *cursor;

   assert( [NSThread mulleIsMainThread]);

   info = CGBitmapInfoMake( flag
                              ? [self standardCursorSize]
                              : bitmap.info.size,
                            0,
                            CGBitmapEncodingRGBABytes);

   // avoid needless bitmap copy, if it already fits
   if( CGBitmapNeedsConversion( bitmap, info))
   {
      scaled       = CGBitmapConvert( bitmap, info, NULL);
      cursorBitmap = &scaled;
   }
   else
   {
      memset( &scaled, 0, sizeof( scaled));
      cursorBitmap = &bitmap;
   }

   cursor = [self os_createCursorWithBitmap:*cursorBitmap
                                    hotSpot:hotSpot];
   if( cursor)
      NSLockingDo( _customCursorLock)
      {
         mulle_map_set( &_customCursors, key, (void *) cursor);
      }

   CGBitmapDone( scaled);
   return( cursor);
}


//
//
//

- (void) requestTerminate
{
   NSInvocation   *invocation;

   invocation = [NSInvocation mulleInvocationWithTarget:self
                                               selector:@selector( terminate)];
   [self invokeOnMainThread:invocation];
}


- (void) handleRetainedTimer:(NSTimer *) timer   MULLE_UI_MAIN_THREAD_ONLY
{
   [timer autorelease];
   [timer fire];
}


- (void) _removeTimerHolesUnlocked
{
   struct mulle_structarrayenumerator   rover;
   struct UIApplicationTimer            *appTimer;
   struct mulle_structarray             tmp;
   NSUInteger                           n;

   if( _timerHoles)
   {
      n = mulle_structarray_get_count( &_timers);
      // old array in tmp, wipe _timers.

      tmp = _timers;
      mulle_structarray_init( &_timers,
                              sizeof( struct UIApplicationTimer),
                              alignof( struct UIApplicationTimer),
                              n,
                              mulle_structarray_get_allocator( &_timers));
      _timerHoles = 0;

      rover = mulle_structarray_enumerate( &tmp);
      while( mulle_structarrayenumerator_next( &rover, (void **) &appTimer))
         mulle_structarray_add( &_timers, appTimer);
      mulle_structarrayenumerator_done( &rover);

      // now remove tmp
      mulle_structarray_done( &tmp);
   }
}


- (void) removeTimerHoles
{
   NSLockingDo( _timersLock)
   {
      [self _removeTimerHolesUnlocked];
   }
}


// if timer is nil, this will remove all timers of the receiver
// if receiver is nil, it will ignore receiver for check
- (void) removeTimer:(NSTimer *) timer
    forTimerReceiver:(id <UITimerReceiver>) receiver
{
   struct UIApplicationTimer   *appTimer;
   struct mulle_structarray    tmp;
   NSUInteger                  n;

   NSLockingDo( _timersLock)
   {
      n = mulle_structarray_get_count( &_timers);
      if( n)
      {
         // old array in tmp, wipe _timers.
         tmp = _timers;
         mulle_structarray_init( &_timers,
                                 sizeof( struct UIApplicationTimer),
                                 alignof( struct UIApplicationTimer),
                                 n,
                                 mulle_structarray_get_allocator( &_timers));
         _timerHoles = 0;

         // move stuff over to _timers, that's not "timer"
         mulle_structarray_for( &tmp, appTimer)
         {
            if( (! timer || appTimer->timer == timer) &&
                (! receiver || appTimer->receiver == receiver))
            {
               [appTimer->timer autorelease];
               continue;
            }
            mulle_structarray_add( &_timers, appTimer);
         }

         // now remove tmp
         mulle_structarray_done( &tmp);
      }
   }
}


// if receiver is nil, it will ignore receiver for check therefore removing
// all timers
- (void) removeAllTimersForTimerReceiver:(id <UITimerReceiver>) receiver
{
   [self removeTimer:nil
    forTimerReceiver:receiver];
}


- (void) removeAllTimers
{
   return( [self removeTimer:nil
            forTimerReceiver:nil]);
}


- (mulle_absolutetime_t) timestamp
{
   if( ! _timeIsSimulated)
      return( mulle_absolutetime_now());

   return( _simulatedTimestamp);
}


- (BOOL) isTimeSimulated
{
   return( _timeIsSimulated);
}


- (void) setTimeSimulated:(BOOL) flag
{
   assert( [NSThread mulleIsMainThread]);

   // entering simulation starts at the current wall clock, leaving it just
   // falls back to the clock again
   if( flag && ! _timeIsSimulated)
      _simulatedTimestamp = mulle_absolutetime_now();

   _timeIsSimulated = flag;
}


- (void) setSimulatedTimestamp:(mulle_absolutetime_t) timestamp
{
   assert( [NSThread mulleIsMainThread]);

   _simulatedTimestamp = timestamp;
   _timeIsSimulated    = YES;
}


//
// Advance simulated time by the given amount and give timers and invocations
// a chance to run. This has no opinion about frame length, the caller decides.
//
- (void) advanceTimeBy:(mulle_relativetime_t) seconds
{
   assert( [NSThread mulleIsMainThread]);

   if( ! _timeIsSimulated)
      [self setTimeSimulated:YES];

   _simulatedTimestamp += seconds;

   [self fireTimersIfNeeded:_simulatedTimestamp];
   [self runInvocations];
}


- (void) addTimer:(NSTimer *) timer
 forTimerReceiver:(id <UITimerReceiver>) receiver
{
   struct UIApplicationTimer   appTimer;

   assert( [timer isKindOfClass:[NSTimer class]]);
   assert( receiver);

   NSLockingDo( _timersLock)
   {
      // when we have too many holes compact
      if( _timerHoles >= MAX_TIMERHOLES)
          [self _removeTimerHolesUnlocked];

      assert( [timer mulleIsRelativeTimer]);

      appTimer.timestamp      = [self timestamp] + [timer mulleRelativeTimeInterval];
      appTimer.timer          = [timer retain];
      appTimer.receiver       = receiver; // not retained!
      appTimer.repeatInterval = 0.0;

      mulle_structarray_add( &_timers, &appTimer);
   }

   UIApplicationEventLog( nil, "addTimer %#@ fires_in=%.3f receiver=%-#@",
                          timer,
                          [timer mulleRelativeTimeInterval],
                          receiver);

}


- (void) resetTimer:(NSTimer *) timer
{
   struct UIApplicationTimer   *appTimer;

   assert( [timer isKindOfClass:[NSTimer class]]);

   NSLockingDo( _timersLock)
   {
      assert( [timer mulleIsRelativeTimer]);

      mulle_structarray_for( &_timers, appTimer)
      {
         if( appTimer->timer == timer)
         {
            appTimer->timestamp = [self timestamp] + [timer mulleRelativeTimeInterval];
#ifdef RUN_DEBUG
            MulleUILog( "reset Timer %#@ (%.3f)", timer, appTimer->timestamp);
#endif
            break;
         }
      }
   }
}


// A timer's repeat interval is fixed at creation, but the owner often knows
// better how often it needs to be called right now: a terminal polls its pty
// at the frame rate while it is busy and rarely while it is quiet. The
// override belongs to this application, not to the timer. Shortening the
// interval also moves the pending fire forward to now + interval, so waking
// up again does not have to wait for the old slow interval to run out.
- (void) setRepeatTimeInterval:(mulle_relativetime_t) interval
                      forTimer:(NSTimer *) timer
{
   struct UIApplicationTimer   *appTimer;
   mulle_absolutetime_t        next;

   if( interval < 0.0)
      interval = 0.0;

   NSLockingDo( _timersLock)
   {
      mulle_structarray_for( &_timers, appTimer)
      {
         if( appTimer->timer != timer)
            continue;

         appTimer->repeatInterval = interval;
         if( interval > 0.0)
         {
            next = [self timestamp] + interval;
            if( appTimer->timestamp > next)
               appTimer->timestamp = next;
         }
         break;
      }
   }
}


//
// returns timeinterval until next timer wants to fire
//
- (mulle_relativetime_t) fireTimersIfNeeded:(mulle_absolutetime_t) now
{
   struct UIApplicationTimer   *appTimer;
   struct mulle_structarray    fireTimers;
   mulle_absolutetime_t        then;
   mulle_relativetime_t        min;
   mulle_relativetime_t        diff;
   mulle_relativetime_t        repeatInterval;
   NSTimer                     *timer;

   // if capacity is 0, nothing is malloced yet, which is good
   // because presumably most of the times there won't be timers at all
   //
   mulle_structarray_init( &fireTimers,
                           sizeof( struct UIApplicationTimer),
                           alignof( struct UIApplicationTimer),
                           0,
                           NULL);

   NSLockingDo( _timersLock)
   {
      // because firing times may add or remove times, we first need to
      // collect all the timers in another array, then fire them

      min   = INFINITY;
      mulle_structarray_for( &_timers, appTimer)
      {
         timer = appTimer->timer;
         then  = appTimer->timestamp;
         diff  = then - now;

         UIApplicationEventLogVerbose( nil, "Timer %#@ fires_in=%.3f", timer, diff);
         if( diff > 0.0) // time to fire
         {
            if( diff < min)
               min = diff;
            continue;
         }

         // add timer to fire list
         mulle_structarray_add( &fireTimers, appTimer);

         // check if we want to invalidate
         repeatInterval = appTimer->repeatInterval;
         if( repeatInterval <= 0.0)
            repeatInterval = [timer mulleRepeatTimeInterval];
         if( repeatInterval > 0.0)
         {
            // change to "then" + repeatInterval to avoid accumulating errors
            appTimer->timestamp = then + repeatInterval;

            diff = appTimer->timestamp - now;
            if( diff < min)
               min = diff;

            continue;
         }

         // get rid of timer
         [timer autorelease];

         // make this a hole, to be reclaimed sometime later
         appTimer->timer     = nil;
         appTimer->timestamp = INFINITY;
         _timerHoles++;
      }
   }

   //
   // fire all the timers that were accumulated, very often this will
   // be none...
   //
   mulle_structarray_for( &fireTimers, appTimer)
   {
      timer = [appTimer->timer retain];
      UIApplicationEventLog( nil, "Fire Timer %#@ receiver=%-#@", timer, appTimer->receiver);
      [appTimer->receiver handleRetainedTimer:timer];

      min = 0;  // event may have caused changes (like an event)
                // event processing should not wait
   }

   mulle_structarray_done( &fireTimers);

   // return the time until the next time needs to fire (from now)
   return( min);
}

//
//
//

//
// The frameRate of a window gives a "hint", when to call "draw" again. "draw"
// may be called earlier though, it's the windows task to check, if it wants
// to redraw. If it doesn't, it returns the amount of time it wants to wait
// for the next frame. The decoupling of "game" code that runs at fixed
// intervals, will be done with NSTimers, that sort of act like a window.
// We also put them into the loop, query them for when they want to run.
//

//
// File descriptors. The wait below is what makes this portable: every backend
// can sleep for a finite time, so the loop bounds the sleep itself instead of
// asking a backend to watch our descriptors.
//
- (mulle_relativetime_t) fileDescriptorLatency
{
   return( _fileDescriptorLatency ? _fileDescriptorLatency : 1.0 / 120.0);
}


- (void) setFileDescriptorLatency:(mulle_relativetime_t) value
{
   if( value <= 0.0)
      value = 1.0 / 120.0;
   _fileDescriptorLatency = value;
}


- (mulle_relativetime_t) idleLatency
{
   return( _idleLatency ? _idleLatency : 0.25);
}


- (void) setIdleLatency:(mulle_relativetime_t) value
{
   if( value <= 0.0)
      value = 0.25;
   _idleLatency = value;
}


- (BOOL) addFileDescriptor:(int) fd
                    events:(UIOEvent) events
                    source:(id <UIOSource>) source
{
   size_t          capacity;
   short           pollEvents;
   NSUInteger      i;
   struct UIFileDescriptorPoll   *fds;
   id                            *sources;

#if ! __MULLE_UI_HAVE_POLL
   (void) fd;
   (void) events;
   (void) source;
   return( NO);
#endif

   assert( [NSThread mulleIsMainThread]);

   if( fd < 0 || ! source || ! events)
      return( NO);

   for( i = 0; i < _pollCount; i++)
      if( _pollFDs[ i].fd == fd)
         return( NO);

   if( _pollCount == _pollCapacity)
   {
      capacity = _pollCapacity ? _pollCapacity * 2 : 8;
      fds      = malloc( capacity * sizeof( struct UIFileDescriptorPoll));
      sources  = malloc( capacity * sizeof( id));
      if( ! fds || ! sources)
      {
         free( fds);
         free( sources);
         return( NO);
      }
      if( _pollCount)
      {
         memcpy( fds, _pollFDs, _pollCount * sizeof( struct UIFileDescriptorPoll));
         memcpy( sources, _pollSources, _pollCount * sizeof( id));
      }
      free( _pollFDs);
      free( _pollSources);
      _pollFDs      = fds;
      _pollSources  = sources;
      _pollCapacity = capacity;
   }

   pollEvents = 0;
   if( events & UIOEventRead)
      pollEvents |= POLLIN;
   if( events & UIOEventWrite)
      pollEvents |= POLLOUT;

   _pollFDs[ _pollCount].fd      = fd;
   _pollFDs[ _pollCount].events  = pollEvents;
   _pollFDs[ _pollCount].revents = 0;
   _pollSources[ _pollCount]     = [source retain];
   _pollCount++;
   return( YES);
}


- (void) removeFileDescriptor:(int) fd
{
   NSUInteger   i;

   assert( [NSThread mulleIsMainThread]);

   for( i = 0; i < _pollCount; i++)
      if( _pollFDs[ i].fd == fd)
         break;
   if( i == _pollCount)
      return;

   [_pollSources[ i] release];
   _pollCount--;
   if( i != _pollCount)
   {
      _pollFDs[ i]    = _pollFDs[ _pollCount];
      _pollSources[ i] = _pollSources[ _pollCount];
   }
}


- (void) removeAllFileDescriptors
{
   NSUInteger   i;

   assert( [NSThread mulleIsMainThread]);

   for( i = 0; i < _pollCount; i++)
      [_pollSources[ i] release];
   _pollCount = 0;
}


- (NSUInteger) numberOfFileDescriptors
{
   return( _pollCount);
}


// One non-blocking poll. Returns YES if anything was dispatched. Sources are
// retained locally, so a source may remove itself inside the callback.
- (BOOL) _drainFileDescriptors
{
#if ! __MULLE_UI_HAVE_POLL
   return( NO);
#else
   id <UIOSource>   sources[ 16];
   UIOEvent         events[ 16];
   int              rval;
   NSUInteger       i, n;
   short            revents;

   if( ! _pollCount)
      return( NO);

   rval = poll( (struct pollfd *) _pollFDs, (nfds_t) _pollCount, 0);
   if( rval <= 0)
      return( NO);

   n = 0;
   for( i = 0; i < _pollCount && n < 16; i++)
   {
      revents = _pollFDs[ i].revents;
      if( ! revents)
         continue;

      sources[ n] = [_pollSources[ i] retain];
      events[ n]  = 0;
      // HUP/ERR/NVAL are reported as "read" so the source can clean up.
      if( revents & (POLLIN|POLLHUP|POLLERR|POLLNVAL))
         events[ n] |= UIOEventRead;
      if( revents & POLLOUT)
         events[ n] |= UIOEventWrite;
      n++;
   }

   for( i = 0; i < n; i++)
   {
      [sources[ i] handleReadyEvents:events[ i]];
      [sources[ i] release];
   }
   return( n != 0);
#endif
}


// Drain until empty, but at most 8 rounds per iteration: a descriptor that is
// ready and never consumed must not starve timers or frames.
- (void) _serviceRunLoopFileDescriptors
{
   NSUInteger   i;

   for( i = 0; i < 8; i++)
      if( ! [self _drainFileDescriptors])
         break;
}


- (mulle_relativetime_t) _runLoopWaitTimeout:(mulle_relativetime_t) deadline
{
   mulle_relativetime_t   tick;

   tick = _pollCount ? [self fileDescriptorLatency] : [self idleLatency];

   if( deadline > tick)          // also catches INFINITY
      deadline = tick;
   if( deadline < 0.0)
      deadline = 0.0;

   assert( ! isinf( deadline));
   return( deadline);
}


- (BOOL) runLoopIteration
{
   BOOL                   closeWindows;
   id <UIWindow>          window;
   mulle_relativetime_t   callAgainInSeconds;
   mulle_relativetime_t   previous;
   mulle_relativetime_t   now;
   mulle_relativetime_t   timeout;
   mulle_relativetime_t   nextWindowDisplayCallInSeconds;
   mulle_relativetime_t   nextTimerFireCallInSeconds;

   assert( [NSThread mulleIsMainThread]);

   _state = CheckWindows;
   {
      UIApplicationLogVerbose( "-> CheckWindows");
      closeWindows = NO;

      mulle_array_for( &_windows, window)
      {
         if( [window shouldClose])
         {
            closeWindows = YES;
            break;
         }
      }
   }

   // closing is relatively rare and a bit more expensive
   //  so I don't want to call _closeWindows all the time
   if( closeWindows)
   {
      _state = CloseWindows;
      {
         UIApplicationLogVerbose( "-> CloseWindows");
         [self _closeWindows];
      }
   }

   if( ! mulle_array_get_count( &_windows))  // no windows left ?
      return( NO);

   nextWindowDisplayCallInSeconds = INFINITY;
   previous                               = 0.0;
   now                                    = [self timestamp];

   _state = DrawAndSwap;
   {
      UIApplicationLogVerbose( "-> DrawAndSwap");
      mulle_array_for( &_windows, window)
      {
         UIApplicationLog( "calls %#@ to refresh", window);

         callAgainInSeconds = [window displayFrameIfNeeded:now];

         previous = now;
         now      = [self timestamp];

         callAgainInSeconds -= now - previous;
         if( callAgainInSeconds < nextWindowDisplayCallInSeconds)
            nextWindowDisplayCallInSeconds = callAgainInSeconds;
         else
         // principally we'd need to reduce the actualFastestFrameRate
         // by the drawing time spent
            nextWindowDisplayCallInSeconds -= now - previous;

         UIApplicationLog( "%#@ will be called to refresh again in %.6gs (requested %.6gs)", window,
                           nextWindowDisplayCallInSeconds, callAgainInSeconds);
      }
   }

   _state = WindowPropertyChanges;
   {
      UIApplicationLogVerbose( "-> WindowPropertyChanges");
      mulle_array_for( &_windows, window)
      {
         UIApplicationLogVerbose( "calls %#@ to push property changes", window);

         // this will also push mouse state if polling
         [window syncOSWindowPropertyChangesIfNeeded];
      }
   }

   _state = FireTimers;
   {
      UIApplicationLogVerbose( "-> FireTimers");
      nextTimerFireCallInSeconds = [self fireTimersIfNeeded:now];
   }

   _state = InvokeMethods;
   {
      UIApplicationLogVerbose( "-> InvokeMethods");
      [self runInvocations];
   }

   if( UIApplicationRequestRunLoopBreak)
      return( NO);

   _state = PollEvents;
   {
      timeout = nextTimerFireCallInSeconds < nextWindowDisplayCallInSeconds
                  ? nextTimerFireCallInSeconds
                  : nextWindowDisplayCallInSeconds;

      // never INFINITY: see _runLoopWaitTimeout:
      timeout = [self _runLoopWaitTimeout:timeout];

      UIApplicationLogVerbose( "-> PollEvents with timeout: %.17f", timeout);
      [self os_waitEventsWithTimeout:timeout];
      [self _serviceRunLoopFileDescriptors];
      UIApplicationLogVerbose( "<- PollEvents returned");
   }

   // this will generate event callbacks for gamepads to the application
   // but the event will be sent later to the
   _state = PollGamepads;
   {
      UIApplicationLogVerbose( "-> PollGamepads");
      [self os_pollGamepads];
      UIApplicationLogVerbose( "<- PollGamepads");
   }

//         _state = ProcessEvents;
//         {
//            mulle_fprintf( stderr, "%#@: %#@ -> ProcessEvents\n", [NSThread currentThread], self);
//
//            rover = mulle_array_enumerate( &_windows);
//            while( _mulle_arrayenumerator_next( &rover, (void **) &window))
//            {
//               // just process events ASAP for each window,
//               // these are the unretained windows though, which don't have
//               // their own thread
//               [window executeEventQueue];
//            }
//            mulle_arrayenumerator_done( &rover);
//         }
   return( YES);
}


- (void) runLoop
{
   BOOL  keepGoing;

   if( _state == Terminated)
      return;

   // TODO:  call delegate -applicationDidFinishLaunching here ?
   do
   {
      @autoreleasepool
      {
         keepGoing = [self runLoopIteration];
      }

   }
   while( keepGoing);

   _state = Finished;
}


- (int) runApp
{
   [self runLoop];
   return( [self terminate]);
}


- (int) runWindow:(id <UIWindow>) window
{
   [self addWindow:window];
   // keep stack frame a bit smaller by not calling run
   [self runLoop];
   return( [self terminate]);
}



int   UIApplicationMain( int argc, char **argv, Class appClass, id delegate)
{
   UIApplication   *app;

   assert( [NSThread mulleIsMainThread]);

   appClass = appClass ? appClass : [UIApplication class];

   app = [appClass sharedInstance];
   [app setDelegate:delegate];
   return( [app runApp]);
}

@end

//
//  UIEvent.m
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
#import "UIEvent.h"

#import "UIApplication.h"

#import "import-private.h"

#import "import-project.h"

#include <ctype.h>
#include <stdio.h>
#include <string.h>


//
// Events are stamped from the application clock, so a fast-forwarded run
// produces the same stamps as a real-time run of the same length. Without an
// application (bare windows, isolated tests) the wall clock is all there is.
//
static mulle_absolutetime_t   UIEventClockTimestamp( void)
{
   UIApplication   *app;

   app = [UIApplication existingInstance];
   return( app ? [app timestamp] : mulle_absolutetime_now());
}


MULLE_UI_APPLICATION_GLOBAL_VAR
BOOL   UIEventCtrlClickEmulatesRightClick;


//
// Ask the host for the name of a modifier, otherwise use the platform
// convention. Set to NULL (the default) to get the built-in names.
//
MULLE_UI_APPLICATION_GLOBAL_VAR
char   *(*UIEventKeyModifierNameFunction)( NSUInteger modifier);


char   *UIEventKeyModifierNameUTF8String( NSUInteger modifier)
{
   char   *s;

   if( UIEventKeyModifierNameFunction)
   {
      s = (*UIEventKeyModifierNameFunction)( modifier);
      if( s)
         return( s);
   }

   // on Apple a shortcut is written with glyphs, elsewhere with words
   switch( modifier)
   {
   case UIEventKeyModifierPrimary :
#if defined( __APPLE__)
      return( "⌘");
#else
      return( "Ctrl");
#endif

   case UIEventKeyModifierShift :
#if defined( __APPLE__)
      return( "⇧");
#else
      return( "Shift");
#endif

   case UIEventKeyModifierControl :
#if defined( __APPLE__)
      return( "⌃");
#else
      return( "Ctrl");
#endif

   case UIEventKeyModifierAlt :
#if defined( __APPLE__)
      return( "⌥");
#else
      return( "Alt");
#endif

   case UIEventKeyModifierSuper :
      return( "Super");
   }
   return( NULL);
}


static void   appendUTF8String( char **p, char *end, char *s)
{
   size_t   n;
   size_t   total;

   if( ! s || *p >= end - 1)
      return;

   total = (size_t) (end - *p) - 1;
   n     = strlen( s);
   if( n > total)
      n = total;

   memcpy( *p, s, n);
   *p    += n;
   **p    = 0;
}


//
// The key in a label: a named key as is ("Enter"), a printable one as the
// bare upper case character, without the quotes -UIEventKeyUTF8String puts
// around it.
//
static char   *keyNameUTF8String( char *buf, size_t len, NSUInteger key)
{
   char   *s;
   int    c;

   s = _UIEventKeyUTF8String( key);
   if( s)
      return( s);

   c = (int) key;
   if( c > 32 && c < 127)
   {
      snprintf( buf, len, "%c", (char) toupper( c));
      return( buf);
   }
   return( UIEventKeyUTF8String( key));
}


char   *UIEventKeyEquivalentUTF8String( char *buf,
                                        size_t len,
                                        NSUInteger key,
                                        NSUInteger modifiers)
{
   static NSUInteger   order[] =
   {
      UIEventKeyModifierControl,
      UIEventKeyModifierAlt,
      UIEventKeyModifierShift,
      UIEventKeyModifierPrimary,
      UIEventKeyModifierSuper,
      0
   };
   char        *p;
   char        *end;
   char        nameBuf[ 8];
   char        *name;
   NSUInteger  i;
   NSUInteger  bit;
#if defined( __APPLE__)
   // glyphs are juxtaposed: ⌃⌥⇧⌘Z
   int         separator = 0;
#else
   int         separator = '+';
#endif

   if( ! buf || ! len)
      return( NULL);

   buf[ 0]   = 0;
   p         = buf;
   end       = buf + len;
   modifiers = UIEventKeyModifiersNormalized( modifiers);

   for( i = 0; (bit = order[ i]); i++)
   {
      if( ! (modifiers & bit))
         continue;

      name = UIEventKeyModifierNameUTF8String( bit);
      if( ! name)
         continue;

      if( separator && p != buf)
         appendUTF8String( &p, end, "+");
      appendUTF8String( &p, end, name);
   }

   if( separator && p != buf)
      appendUTF8String( &p, end, "+");

   appendUTF8String( &p, end, keyNameUTF8String( nameBuf, sizeof( nameBuf), key));
   return( buf);
}


char   *UIEventKeyUTF8String( NSUInteger key)
{
   char   *s;

   //
   // prefer output like this
   //
   if( key < 127 && isprint( (char) key))
   {
      s = MulleObjC_asprintf( "'%c'", (char) key);
      return( s);
   }

   s = _UIEventKeyUTF8String( key);
   if( s)
      return( s);

   s = MulleObjC_asprintf( "0x%tu", key);
   return( s);
}


#pragma clang diagnostic ignored "-Wobjc-missing-super-calls"

@implementation UIEvent

enum
{
   UIKeyboardEventIndex,     // Keyboard
   UIUnicodeEventIndex,      // Unicode char (interpreted Keyboard)
   UIMouseButtonEventIndex,  // Mouse click
   UIMouseMotionEventIndex,  // Mouse movement
   UIMouseMotionNonPhysicalEventIndex,  // Mouse movement fakes
   UIMouseScrollEventIndex,  // Mouse Scrollwheel
   UIActionEventIndex        // Mouse Scrollwheel
};
#define N_UIEventIndexMax  (UIActionEventIndex + 1)


static struct
{
   struct mulle__pointerqueue   _reuseEventQueues[ N_UIEventIndexMax];
   BOOL                         _reuseEvents;
   BOOL                         _initialized;
} UIEventSelf;


+ (void) enableEventsReuse
{
   unsigned int   i;

   assert( ! UIEventSelf._reuseEvents);

   for( i = 0; i < N_UIEventIndexMax; i++)
      _mulle__pointerqueue_init( &UIEventSelf._reuseEventQueues[ i], 32, 4);
   UIEventSelf._reuseEvents = YES;
}


+ (void) initialize
{
   if( ! UIEventSelf._initialized)
   {
      if( mulle_objc_environment_get_yes_no_default( "MULLE_UI_REUSE_EVENTS", YES))
         [self enableEventsReuse];
      UIEventCtrlClickEmulatesRightClick =
         mulle_objc_environment_get_yes_no_default( "MULLE_UI_CTRL_CLICK_EMULATES_RIGHT", YES);
      UIEventSelf._initialized = YES;
   }
}


static void   deallocateAllEventsInQueue( struct mulle__pointerqueue *p)
{
   struct mulle__pointerqueueenumerator  rover;
   UIEvent                               *event;

   rover = _mulle__pointerqueue_enumerate( p);
   while( _mulle__pointerqueueenumerator_next( &rover, (void **) &event))
      NSDeallocateObject( event);
   mulle__pointerqueueenumerator_done(&rover);
}


+ (void) disableEventsReuse
{
   unsigned int             i;
   struct mulle_allocator   *allocator;

   assert( UIEventSelf._reuseEvents);
   // dont't re-accumulate
   UIEventSelf._reuseEvents = NO;

   allocator = MulleObjCClassGetAllocator( self);
   for( i = 0; i < N_UIEventIndexMax; i++)
   {
      deallocateAllEventsInQueue( &UIEventSelf._reuseEventQueues[ i]);
      _mulle__pointerqueue_done( &UIEventSelf._reuseEventQueues[ i],
                                 allocator);
   }
}


+ (void) deinitialize
{
   if( UIEventSelf._reuseEvents)
      [self disableEventsReuse];
   UIEventSelf._initialized = NO;
}


+ (BOOL) reuseEvents
{
   return( UIEventSelf._reuseEvents);
}


+ (void) setReuseEvents:(BOOL) flag
{
   if( UIEventSelf._reuseEvents == flag)
      return;
   if( UIEventSelf._reuseEvents)
      [self disableEventsReuse];
   else
      [self enableEventsReuse];
}


static id   allocateEventWithIndex( Class self, unsigned int index)
{
   struct mulle__pointerqueue       *p;
   UIEvent                          *event;
   UIEvent                          *reuse;
   struct _mulle_objc_objectheader  *header;
   struct _mulle_objc_class         *cls;

   assert( index < N_UIEventIndexMax);

   p     = &UIEventSelf._reuseEventQueues[ index];
   reuse = _mulle__pointerqueue_pop( p, MulleObjCClassGetAllocator( self));
   if( reuse)
   {
      // since the event is going to be overwritten completely we forego
      // zeroing it
      assert( [reuse class] == self);

      cls    = _mulle_objc_infraclass_as_class( self);
      header = _mulle_objc_object_get_objectheader( reuse);
      _mulle_objc_objectheader_init( header, cls, cls->headerextrasize, 0);
      event  = reuse;
   }
   else
      event = NSAllocateObject( self, 0, NULL);

   assert( [event retainCount] == 1);
   assert( [event class] == self);

   return( event);
}


static void   deallocateEventWithIndex( UIEvent *self, unsigned int index)
{
   struct mulle__pointerqueue   *p;

   assert( index < N_UIEventIndexMax);

   if( ! UIEventSelf._reuseEvents)
   {
      NSDeallocateObject( self);
      return;
   }

   p = &UIEventSelf._reuseEventQueues[ index];
   _mulle__pointerqueue_push( p, self, MulleObjCInstanceGetAllocator( self));
}



+ (void) sendEmptyEvent
{
#ifdef EVENT_DEBUG
   MulleUILog( "send empty event");
#endif

   [[UIApplication sharedInstance] os_sendEmptyEvent];
}


+ (void) waitForEventsTimeout:(mulle_relativetime_t) timeout
{
   [[UIApplication sharedInstance] os_waitEventsWithTimeout:timeout];
}


- (char *) colorizerPrefixUTF8String
{
   char   *result;
   int    color;

   // haques for UIWindow

   switch( [self eventType])
   {
   case UIEventTypePresses : color = 111; break;
   case UIEventTypeUnicode : color = 110; break;
   case UIEventTypeTouches : color = 119; break;
   case UIEventTypeMotion  : color = 101; break;
   case UIEventTypeScroll  : color = 113; break;
   case UIEventTypeWindow  : color = 124; break;
   case UIEventTypeUser    : color = 172; break;
   default                 : return( NULL);
   }

   mulle_asprintf( &result, "\033[38;5;%dm", color);

   return( MulleObjCAutoreleaseAllocation( result, NULL));
}


- (char *) _payloadUTF8String
{
   return( "nil");
}


- (char *) UTF8String
{
   char   *s;
   char   *payload;

   payload = [self _payloadUTF8String];

   s = MulleObjC_asprintf( "<%s %p %s (t:%.6f)>",
                  MulleObjCInstanceGetClassNameUTF8String( self),
                  self,
                  payload,
                  [self timestamp]);
   return( s);
}

- (BOOL) isInputEvent
{
   return( NO);
}

@end


@implementation UIInputEvent

- (instancetype) initWithInputState:(struct UIInputState *) state
{
   _inputState   = *state;
   if( ! _inputState.timestamp)
      _inputState.timestamp = UIEventClockTimestamp();
   _location.x   = CGFLOAT_MIN; // not set
   _locationView = nil;
   
   return( self);
}


- (BOOL) isPhysicalEvent
{
   return( YES);
}

- (BOOL) isInputEvent
{
   return( YES);
}


- (CGPoint) locationInWindow
{
   return( _inputState.locationInWindow);
}


- (NSUInteger) keyModifiers
{
   return( _inputState.keyModifiers);
}


- (NSUInteger) buttonStates
{
   return( _inputState.buttonStates);
}


- (mulle_absolutetime_t) timestamp
{
   return( _inputState.timestamp);
}


//static int   UIEventIsFirstResponderPointSet( UIInputEvent *event)
//{
//   return( event->_location.x != CGFLOAT_MIN);
//}


- (char *) UTF8String
{
   char   *s;
   char   *payload;

   payload = [self _payloadUTF8String];

   s = MulleObjC_asprintf( "<%s %p %s (%.1f %.1f t:%.6f)>",
                  MulleObjCInstanceGetClassNameUTF8String( self),
                  self,
                  payload,
                  _inputState.locationInWindow.x,
                  _inputState.locationInWindow.y,
                  _inputState.timestamp);
   return( s);
}


- (BOOL) isInitialEvent
{
   return( NO);
}

@end


@implementation UIKeyboardEvent

+ (id) alloc
{
   return( allocateEventWithIndex( self, UIKeyboardEventIndex));
}


- (void) dealloc
{
   deallocateEventWithIndex( self, UIKeyboardEventIndex);
}


- (instancetype) initWithInputState:(struct UIInputState *) state
                                key:(NSUInteger) key
                           scanCode:(NSUInteger) scanCode
                             action:(NSUInteger) action
                          isARepeat:(BOOL) isARepeat
{
   self = [self initWithInputState:state];

   _key       = key;
   _scanCode  = scanCode;
   _action    = action;
   _isARepeat = isARepeat;

   return( self);
}


- (UIEventType) eventType
{
   return( UIEventTypePresses);
}


- (char *) _payloadUTF8String
{
   char   *s;
   char   *keyName;

   keyName = UIEventKeyUTF8String( _key);
   s       = MulleObjC_asprintf( "key=%s scancode=%td action=%td",
                                 keyName,
                                 _scanCode,
                                 _action);
   return( s);
}

@end


// Receive a OS unicode character (w/o key press)
@implementation UIUnicodeEvent

+ (id) alloc
{
   return( allocateEventWithIndex( self, UIUnicodeEventIndex));
}

- (void) dealloc
{
   deallocateEventWithIndex( self, UIUnicodeEventIndex);
}


- (instancetype) initWithInputState:(struct UIInputState *) state
                          character:(NSUInteger) character
{
   self = [self initWithInputState:state];

   _character = character;

   return( self);
}

- (UIEventType) eventType
{
   return( UIEventTypeUnicode);
}


- (char *) _payloadUTF8String
{
   return( MulleObjC_asprintf( "character=%td",  _character));
}

@end


@implementation UIMouseMotionEvent

+ (id) alloc
{
   return( allocateEventWithIndex( self, UIMouseMotionEventIndex));
}

- (void) dealloc
{
   deallocateEventWithIndex( self, UIMouseMotionEventIndex);
}


- (UIEventType) eventType
{
   return( UIEventTypeMotion);
}


- (char *) _payloadUTF8String
{
   return( MulleObjC_asprintf( "buttonStates=0x%tx", _inputState.buttonStates));
}


@end


@implementation UIMouseMotionNonPhysicalEvent

+ (id) alloc
{
   return( allocateEventWithIndex( self, UIMouseMotionNonPhysicalEventIndex));
}

- (void) dealloc
{
   deallocateEventWithIndex( self, UIMouseMotionNonPhysicalEventIndex);
}



- (BOOL) isPhysicalEvent
{
   return( NO);
}

@end


@implementation UIMouseButtonEvent

+ (id) alloc
{
   // cast needed: @property( class) changes self type (mulle-objc compiler bug)
   return( allocateEventWithIndex( (Class) self, UIMouseButtonEventIndex));
}


- (void) dealloc
{
   deallocateEventWithIndex( self, UIMouseButtonEventIndex);
}


- (instancetype) initWithInputState:(struct UIInputState *) state
                             button:(NSUInteger) button
                             action:(NSUInteger) action
                         clickCount:(NSUInteger) clickCount
{
   self = [self initWithInputState:state];

   _button     = button;
   _action     = action;
   _clickCount = clickCount;

   return( self);
}


- (UIEventType) eventType
{
   return( UIEventTypeTouches);
}


- (BOOL) isPhysical
{
   return( YES);
}


- (char *) _payloadUTF8String
{
   return( MulleObjC_asprintf( "button=%s action=%s",
               UIEventMouseButtonUTF8String( _button),
               UIEventButtonActionUTF8String( _action)));
}


static NSTimeInterval   UIMouseButtonEvent_doubleClickInterval = 0.4;


+ (NSTimeInterval) doubleClickInterval
{
   return( UIMouseButtonEvent_doubleClickInterval);
}


+ (void) setDoubleClickInterval:(NSTimeInterval) interval
{
   UIMouseButtonEvent_doubleClickInterval = interval;
}

@end


@implementation UIMouseScrollEvent

+ (id) alloc
{
   return( allocateEventWithIndex( self, UIMouseScrollEventIndex));
}


- (void) dealloc
{
   deallocateEventWithIndex( self, UIMouseScrollEventIndex);
}


static struct
{
   CGFloat   _acceleration;
} ClassStatic =
{
   3.0
};


- (instancetype) initWithInputState:(struct UIInputState *) state
                        scrollOffset:(CGPoint) scrollOffset
{
   self = [self initWithInputState:state];
   _scrollOffset = scrollOffset;

   return( self);
}


- (UIEventType) eventType
{
   return( UIEventTypeScroll);
}


+ (CGFloat) scrollWheelAcceleration
{
   return( ClassStatic._acceleration);
}


+ (void) setScrollWheelAcceleration:(CGFloat) value
{
   ClassStatic._acceleration = value;
}


- (CGPoint) scrollOffsetWithAcceleration:(BOOL) accelerate
                            useModifiers:(BOOL) useModifiers
{
   CGPoint   offset;

#ifdef EVENT_DEBUG
   MulleUILog( "modifiers 0x%tx", _inputState.keyModifiers);
#endif

   offset = _scrollOffset;
   if( useModifiers && (_inputState.keyModifiers & UIEventKeyModifierAlt))
   {
      offset.x = _scrollOffset.y;
      offset.y = _scrollOffset.x;
   }

   if( accelerate)
   {
      offset.x = offset.x * ClassStatic._acceleration;
      offset.y = offset.y * ClassStatic._acceleration;
   }

   // TODO: could use shift for coarser and ctrl for finer scrolling
   if( useModifiers && (_inputState.keyModifiers & UIEventKeyModifierShift))
   {
      offset.x *= 4;
      offset.y *= 4;
   }

   if( useModifiers && (_inputState.keyModifiers & UIEventKeyModifierControl))
   {
      offset.x /= 4;
      offset.y /= 4;
   }

   return( offset);
}


- (char *) _payloadUTF8String
{
   return( MulleObjC_asprintf( "scrollOffset=%.2f %.2f", _scrollOffset.x, _scrollOffset.y));
}

@end


@implementation UIScreenEvent

- (instancetype) initWithScreen:(id <UIScreen>) screen
                screenEventType:(UIScreenEventType) screenEventType
{
   self             = [self init];
   _timestamp       = UIEventClockTimestamp();
   _screen          = [screen retain];
   _screenEventType = screenEventType;
   return( self);
}


- (mulle_absolutetime_t) timestamp
{
   return( _timestamp);
}


- (void) dealloc
{
   [_screen release];
   [super dealloc];
}


- (char *) _payloadUTF8String
{
   return( UIScreenEventTypeUTF8String( _screenEventType));
}


- (UIEventType) eventType
{
   return( UIEventTypeScreen);
}

@end



@implementation UIGamepadEvent

- (instancetype) initWithGamepad:(id <UIGamepad>) gamepad
                gamepadEventType:(UIGamepadEventType) gamepadEventType
{
   self              = [self init];
   _timestamp        = UIEventClockTimestamp();
   _gamepad          = [gamepad retain];
   _gamepadEventType = gamepadEventType;
   return( self);
}


- (mulle_absolutetime_t) timestamp
{
   return( _timestamp);
}


- (void) dealloc
{
   [_gamepad release];
   [super dealloc];
}


- (char *) _payloadUTF8String
{
   return( UIGamepadEventTypeUTF8String( _gamepadEventType));
}


- (UIEventType) eventType
{
   return( UIEventTypeGamepad);
}

@end

// 95% renderzeit
//  5% eventzeit
//  30 FPS
//
// Q: how many events do we need to queue ?
//
// Assumption is that event handling takes no time, so an infinite amount of
// events could be handled.
//
// 1s/30 = 0.033s
// 0.033 * 0.95 = queue time = 0.030  30ms
//
//
// Input frequency of mouse ?  lets say 2000Hz for a gaming mice
// Actually could basically drop/filter those ?
//
// 1s/2000 = 0.0005
//
// 8000 / 60 = 133 samples


@implementation UIWindowEvent

- (instancetype) init
{
   _timestamp = UIEventClockTimestamp();
   return( self);
}


- (mulle_absolutetime_t) timestamp
{
   return( _timestamp);
}


- (UIEventType) eventType
{
   return( UIEventTypeWindow);
}


- (char *) colorizerPrefixUTF8String
{
   char   *result;
   int    color;

   switch( [self windowEventType])
   {
   case UIWindowEventTypeClose             : color = 124; break;
   case UIWindowEventTypeRefresh           : color = 126; break;
   case UIWindowEventTypeResize            : color = 127; break;
   case UIWindowEventTypeMove              : color = 129; break;
   case UIWindowEventTypeFramebufferResize : color = 135; break;
   case UIWindowEventTypeFocusGained       : color = 148; break;
   case UIWindowEventTypeFocusLost         : color = 136; break;
   default                                 : return( NULL);
   }

   mulle_asprintf( &result, "\033[38;5;%dm", color);

   return( MulleObjCAutoreleaseAllocation( result, NULL));
}

@end


@implementation UIWindowCloseEvent

- (UIWindowEventType) windowEventType
{
   return( UIWindowEventTypeClose);
}

@end


@implementation UIWindowMoveEvent

- (instancetype) initWithOrigin:(CGPixelPoint) origin
{
   self = [self init];
   _origin = origin;
   return( self);
}


- (UIWindowEventType) windowEventType
{
   return( UIWindowEventTypeMove);
}


- (char *) _payloadUTF8String
{
   return( MulleObjC_asprintf( "origin=%td %td", _origin.x, _origin.y));
}

@end


@implementation UIWindowResizeEvent : UIWindowEvent

- (instancetype) initWithSize:(CGPixelSize) size
{
   self  = [self init];
   _size = size;
   return( self);
}


- (UIWindowEventType) windowEventType
{
   return( UIWindowEventTypeResize);
}


- (char *) _payloadUTF8String
{
   return( MulleObjC_asprintf( "size=%td %td", _size.width, _size.height));
}

@end


@implementation UIWindowFramebufferResizeEvent

- (UIWindowEventType) windowEventType
{
   return( UIWindowEventTypeFramebufferResize);
}

@end


@implementation UIWindowRefreshEvent

- (UIWindowEventType) windowEventType
{
   return( UIWindowEventTypeRefresh);
}

@end


@implementation UIWindowFocusGainedEvent

- (UIWindowEventType) windowEventType
{
   return( UIWindowEventTypeFocusGained);
}

@end


@implementation UIWindowFocusLostEvent

- (UIWindowEventType) windowEventType
{
   return( UIWindowEventTypeFocusLost);
}

@end


@implementation UIUserEvent

- (instancetype) initWithEventIdentifier:(NSUInteger) identifier
{
   _timestamp       = UIEventClockTimestamp();
   _eventIdentifier = identifier;
   return( self);
}


- (mulle_absolutetime_t) timestamp
{
   return( _timestamp);
}


- (UIEventType) eventType
{
   return( UIEventTypeUser);
}


- (char *) _payloadUTF8String
{
   return( MulleObjC_asprintf( "eventIdentifier=%td", _eventIdentifier));
}

@end


@implementation UIActionEvent 

+ (id) alloc
{
   return( allocateEventWithIndex( self, UIActionEventIndex));
}


- (void) dealloc
{
   deallocateEventWithIndex( self, UIActionEventIndex);
}


- (instancetype) initWithInputState:(struct UIInputState *) state
                             action:(SEL) action
                             sender:(id) sender
{
   self = [self initWithInputState:state];
   _action = action;
   _sender = sender;
   return( self);
}


- (UIEventType) eventType
{
   return( UIEventTypeAction);
}


- (char *) _payloadUTF8String
{
   return( MulleObjC_asprintf( "sel=%s obj=%@", MulleObjCSelectorGetNameUTF8String( _action), _sender));
}


@end

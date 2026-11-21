//
// Scripted drag and scroll-wheel events.
//
// A drag is produced by the player tracking the held button state, so a plain
// down / move / up sequence carries a non-zero buttonStates mask on the motion
// events, and the release carries an already-cleared mask. A wheel event is
// delivered as a UIMouseScrollEvent with the parsed offset and must not alter
// the held mask.
//

#include <MulleUIApplication/MulleUIApplication.h>
#include <math.h>


#define T0        2000.0
#define STEP      (1.0 / 60.0)
#define STEPS     90


@interface UIApplication (TestStubs)
@end


@implementation UIApplication (TestStubs)

- (void) os_waitEventsWithTimeout:(mulle_relativetime_t) timeout
{
}

- (void) os_pollGamepads
{
}

@end


@interface EventLogger : NSObject <UIEventReceiver>
{
   NSUInteger   _count;
   NSUInteger   _failures;
   NSUInteger   _draggingMotions;
   NSUInteger   _hoverMotions;
   NSUInteger   _scrolls;
   NSUInteger   _bothDownMotions;
}

- (NSUInteger) count;
- (NSUInteger) failures;
- (NSUInteger) draggingMotions;
- (NSUInteger) hoverMotions;
- (NSUInteger) bothDownMotions;
- (NSUInteger) scrolls;

@end


@implementation EventLogger

- (NSUInteger) count
{
   return( _count);
}


- (NSUInteger) failures
{
   return( _failures);
}


- (NSUInteger) draggingMotions
{
   return( _draggingMotions);
}


- (NSUInteger) hoverMotions
{
   return( _hoverMotions);
}


- (NSUInteger) bothDownMotions
{
   return( _bothDownMotions);
}


- (NSUInteger) scrolls
{
   return( _scrolls);
}


- (void) receiveRetainedEvent:(UIEvent *) event
{
   UIEventType   type;

   type = [event eventType];
   switch( type)
   {
   case UIEventTypeMotion :
      {
         UIMouseMotionEvent   *motion;
         NSUInteger           states;

         motion = (UIMouseMotionEvent *) event;
         states = [motion buttonStates];
         switch( (int) [motion locationInWindow].y)
         {
         case 140 :
         case 180 :
            // between down and up: left button held
            if( ! (states & UIEventMouseButtonLeft))
               _failures++;
            else
               _draggingMotions++;
            break;

         case 250 :
            // left and right held at once
            if( (states & (UIEventMouseButtonLeft | UIEventMouseButtonRight))
                != (UIEventMouseButtonLeft | UIEventMouseButtonRight))
               _failures++;
            else
               _bothDownMotions++;
            break;

         case 300 :
            // after release and before the right press: no button
            if( states != 0)
               _failures++;
            else
               _hoverMotions++;
            break;

         default :
            _failures++;
            break;
         }
      }
      break;

   case UIEventTypeScroll :
      {
         UIMouseScrollEvent   *scroll;
         CGPoint              offset;

         scroll = (UIMouseScrollEvent *) event;
         offset = [scroll scrollOffset];
         if( offset.x != 0.0 || offset.y != -1.0)
            _failures++;
         else
            _scrolls++;
      }
      break;

   default :
      break;
   }
   _count++;
   [event release];
}


- (UIWindowEvent *) handleWindowEvent:(UIWindowEvent *) event
{
   return( event);
}

@end


int main( void)
{
   UINullOSWindow   *osWindow;
   UINullWindow     *window;
   UIEventPlayer    *player;
   EventLogger      *logger;
   UIApplication    *app;
   BOOL             ok;
   NSUInteger       i;

   ok = NO;

   @autoreleasepool
   {
      mulle_printf( "=== scripted drag and scroll ===\n\n");

      app = [UIApplication sharedInstance];
      [app setSimulatedTimestamp:T0];

      osWindow = [UINullOSWindow instance];
      logger   = [EventLogger instance];
      [osWindow setEventsReceiver:logger];

      window = [[[UINullWindow alloc] initWithOSWindow:osWindow] autorelease];
      [app addWindow:window];

      player = [UIEventPlayer instance];
      if( ! [player loadScriptWithUTF8String:
            "0.0  mouseDown button=Left x=100 y=100\n"
            "0.1  mouseMove x=100 y=140\n"
            "0.2  mouseMove x=100 y=180\n"
            "0.3  mouseUp button=Left x=100 y=180\n"
            "0.4  mouseMove x=100 y=300\n"
            "0.5  mouseDown button=Left x=100 y=300\n"
            "0.6  mouseDown button=Right x=100 y=300\n"
            "0.7  mouseMove x=100 y=250\n"
            "0.8  mouseUp button=Left x=100 y=250\n"
            "0.9  mouseUp button=Right x=100 y=250\n"
            "1.0  scroll x=100 y=250 dx=0 dy=-1\n"
            "1.1  terminate\n"])
      {
         mulle_printf( "FAILED: could not load script\n");
         return( 1);
      }

      [player startPlayback];

      for( i = 0; i < STEPS; i++)
         [app advanceTimeBy:STEP];

      ok = [logger failures] == 0
           && [logger draggingMotions] == 2
           && [logger hoverMotions] == 1
           && [logger bothDownMotions] == 1
           && [logger scrolls] == 1;

      mulle_printf( "\ndragging-motions=%lu expected=2\n",
                     (unsigned long) [logger draggingMotions]);
      mulle_printf( "hover-motions=%lu expected=1\n",
                     (unsigned long) [logger hoverMotions]);
      mulle_printf( "both-down-motions=%lu expected=1\n",
                     (unsigned long) [logger bothDownMotions]);
      mulle_printf( "scrolls=%lu expected=1\n", (unsigned long) [logger scrolls]);
      mulle_printf( "failures=%lu\n", (unsigned long) [logger failures]);
      mulle_printf( "RESULT: %s\n", ok ? "PASS" : "FAIL");
   }

   return( ok ? 0 : 1);
}

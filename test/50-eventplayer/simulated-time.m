//
// Replay under simulated time.
//
// The clock is set to a known epoch, the replay is started, and time is only
// advanced through -advanceTimeBy:. Nothing sleeps. Every event must arrive
// within one simulated frame of its scripted relative time, and the delivery
// stamp must come from the simulated clock (a wall clock stamp would be around
// 1.7e9 seconds).
//

#include <MulleUIApplication/MulleUIApplication.h>
#include <math.h>


#define T0        1000.0
#define STEP      (1.0 / 60.0)
#define STEPS     20
#define EXPECTED  3


@interface UIApplication (TestStubs)
@end


@implementation UIApplication (TestStubs)

// no wall clock waiting in this test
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
   NSUInteger   _mismatches;
}

- (NSUInteger) count;
- (NSUInteger) mismatches;

@end


static double   expectedTimes[] = { 0.0, 0.1, 0.2 };


@implementation EventLogger

- (NSUInteger) count
{
   return( _count);
}


- (NSUInteger) mismatches
{
   return( _mismatches);
}


- (void) receiveRetainedEvent:(UIEvent *) event
{
   double   expected;
   double   t;
   BOOL     ok;

   t        = [event timestamp] - T0;
   expected = _count < EXPECTED ? expectedTimes[ _count] : -1.0;
   ok       = expected >= 0.0 && t >= -0.001 && fabs( t - expected) <= STEP + 0.001;
   if( ! ok)
      _mismatches++;

   mulle_fprintf( stdout, "event %lu type=%ld expected=%.3f within-step=%s\n",
                  (unsigned long) _count + 1,
                  (long) [event eventType],
                  expected,
                  ok ? "YES" : "NO");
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
   BOOL             simulated;
   NSUInteger       i;

   ok = NO;

   @autoreleasepool
   {
      mulle_printf( "=== replay under simulated time ===\n\n");

      app = [UIApplication sharedInstance];
      [app setSimulatedTimestamp:T0];

      osWindow = [UINullOSWindow instance];
      logger   = [EventLogger instance];
      [osWindow setEventsReceiver:logger];

      window = [[[UINullWindow alloc] initWithOSWindow:osWindow] autorelease];
      [app addWindow:window];

      player = [UIEventPlayer instance];
      if( ! [player loadScriptWithUTF8String:
            "0.0 mouseMove x=10 y=10\n"
            "0.1 mouseDown button=Left x=10 y=10\n"
            "0.2 mouseUp button=Left x=10 y=10\n"])
      {
         mulle_printf( "FAILED: could not load script\n");
         return( 1);
      }

      [player startPlayback];

      // fast-forward through 20 frames, no sleeping
      for( i = 0; i < STEPS; i++)
         [app advanceTimeBy:STEP];

      simulated = [app timestamp] < T0 + 10.0;
      ok        = [logger count] == EXPECTED
                  && [logger mismatches] == 0
                  && simulated;

      mulle_printf( "\nevents=%lu expected=%d\n",
                     (unsigned long) [logger count],
                     EXPECTED);
      mulle_printf( "mismatches=%lu\n", (unsigned long) [logger mismatches]);
      mulle_printf( "clock-simulated=%s\n", simulated ? "YES" : "NO");
      mulle_printf( "RESULT: %s\n", ok ? "PASS" : "FAIL");
   }

   return( ok ? 0 : 1);
}

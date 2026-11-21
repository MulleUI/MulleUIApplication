#include <MulleUIApplication/MulleUIApplication.h>
#include <math.h>

// Descriptors are POSIX-only in this implementation (no poll(2) on Windows, so
// -addFileDescriptor: returns NO there). The test skips instead of pretending.
#if ! defined( _WIN32)
#  include <fcntl.h>
#  include <unistd.h>
#endif


static NSUInteger            gInfiniteWaits;
static NSUInteger            gTimedWaits;
static mulle_relativetime_t  gLargestWait;
static mulle_relativetime_t  gSmallestWait = 1000.0;


//
// The backend stub: this is what a real backend would receive. It records what
// it is asked for, so the test can assert the loop's contract without any
// windowing system.
//
@implementation UIApplication ( TestStubs)

- (void) os_waitEventsWithTimeout:(mulle_relativetime_t) timeout
{
   if( isinf( timeout))
   {
      gInfiniteWaits++;
      UIApplicationRequestRunLoopBreak = YES;
      return;
   }

   gTimedWaits++;
   if( timeout > gLargestWait)
      gLargestWait = timeout;
   if( timeout < gSmallestWait)
      gSmallestWait = timeout;

   if( timeout > 0.0)
      mulle_relativetime_sleep( timeout);
}

- (void) os_pollGamepads
{
}

@end


#if ! defined( _WIN32)
@interface PipeSource : NSObject <UIOSource>
{
   int          _fileDescriptor;
   NSUInteger   _hits;
}
@end


@implementation PipeSource

- (id) initWithFileDescriptor:(int) fd
{
   _fileDescriptor = fd;
   _hits           = 0;
   return( self);
}

- (NSUInteger) hits
{
   return( _hits);
}

- (void) handleReadyEvents:(UIOEvent) events
{
   char   buf[ 64];

   _hits++;
   read( _fileDescriptor, buf, sizeof( buf));
}

@end
#endif


static void   runForSeconds( UIApplication *app, mulle_relativetime_t seconds)
{
   mulle_absolutetime_t   until;
   NSUInteger             i;

   until = mulle_absolutetime_now() + seconds;
   for( i = 0; i < 100000; i++)
   {
      if( mulle_absolutetime_now() >= until)
         break;

      @autoreleasepool
      {
         if( ! [app runLoopIteration])
            break;
      }

      if( UIApplicationRequestRunLoopBreak)
         break;
   }
}


int main( void)
{
#if defined( _WIN32)
   mulle_printf( "SKIPPED: file descriptors are POSIX only (no poll on Windows)\n");
   return( 0);
#else
   UIApplication    *app;
   UINullOSWindow   *osWindow;
   UINullWindow     *window;
   PipeSource       *source;
   NSUInteger       idleWaits;
   NSUInteger       busyWaits;
   int              fds[ 2];
   int              rc;

   rc = 0;

   @autoreleasepool
   {
      app      = [UIApplication sharedInstance];
      osWindow = [UINullOSWindow instance];
      // async frame rate: without a tick the deadline would be INFINITY
      [osWindow setFrameRate:UIWindowFrameRateAsync];

      window = [[[UINullWindow alloc] initWithOSWindow:osWindow] autorelease];
      [app addWindow:window];

      // 1. idle: no descriptors, no timers -> a few wakes, never INFINITY
      gTimedWaits = 0;
      runForSeconds( app, 0.30);
      idleWaits = gTimedWaits;

      mulle_printf( "idle:    %lu waits in 0.30s (expect <= 3)\n", idleWaits);
      mulle_printf( "largest idle wait %.4fs (expect <= idleLatency)\n", gLargestWait);
      if( gInfiniteWaits)
      {
         mulle_printf( "FAIL: backend received INFINITY\n");
         rc = 1;
      }
      if( idleWaits > 3)
      {
         mulle_printf( "FAIL: idle loop is not sleeping (idleLatency not applied)\n");
         rc = 1;
      }

      // 2. one registered descriptor -> tick rate, and data is delivered
      if( pipe( fds) < 0)
         abort();
      fcntl( fds[ 0], F_SETFL, O_NONBLOCK);

      source = [[[PipeSource alloc] initWithFileDescriptor:fds[ 0]] autorelease];
      if( ![app addFileDescriptor:fds[ 0] events:UIOEventRead source:source])
      {
         mulle_printf( "FAIL: could not register descriptor\n");
         return( 1);
      }

      gTimedWaits  = 0;
      gLargestWait = 0.0;
      gSmallestWait = 1000.0;
      write( fds[ 1], "hello", 5);
      runForSeconds( app, 0.20);
      busyWaits = gTimedWaits;

      mulle_printf( "fds:     %lu waits in 0.20s (expect >= 15)\n", busyWaits);
      mulle_printf( "largest  %.4fs (expect <= %.4fs)\n",
                    gLargestWait, [app fileDescriptorLatency]);
      mulle_printf( "hits     %lu (expect 1)\n", [source hits]);
      mulle_printf( "smallest %.6fs (expect >= 0)\n", gSmallestWait);

      if( busyWaits < 15)
      {
         mulle_printf( "FAIL: registered descriptor does not drive the tick\n");
         rc = 1;
      }
      if( gLargestWait > [app fileDescriptorLatency] + 0.0001)
      {
         mulle_printf( "FAIL: wait exceeded fileDescriptorLatency\n");
         rc = 1;
      }
      if( [source hits] != 1)
      {
         mulle_printf( "FAIL: source was not notified exactly once\n");
         rc = 1;
      }
      if( gSmallestWait < 0.0)
      {
         mulle_printf( "FAIL: negative timeout reached the backend\n");
         rc = 1;
      }

      // 3. removal returns the loop to the idle rate
      [app removeFileDescriptor:fds[ 0]];
      if( [app numberOfFileDescriptors] != 0)
      {
         mulle_printf( "FAIL: descriptor was not removed\n");
         rc = 1;
      }

      gTimedWaits = 0;
      runForSeconds( app, 0.30);
      mulle_printf( "idle2:   %lu waits in 0.30s (expect <= 3)\n", gTimedWaits);
      if( gTimedWaits > 3)
      {
         mulle_printf( "FAIL: tick continues without descriptors\n");
         rc = 1;
      }

      close( fds[ 0]);
      close( fds[ 1]);
      [app removeAllFileDescriptors];

      mulle_printf( "infinite waits: %lu (expect 0)\n", gInfiniteWaits);
      mulle_printf( "RESULT: %s\n", rc ? "FAIL" : "PASS");
   }

   return( rc);
#endif
}

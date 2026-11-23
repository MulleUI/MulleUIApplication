#import <MulleUIApplication/MulleUIApplication.h>


//
// Regression: calling -terminate from inside a frame callback (here
// -displayFrameIfNeeded:, which the runLoop calls while _state is
// DrawAndSwap) must not silently tear down a live graphics context. It
// aborts with an error that names -requestTerminate.
//
// The expected abort is described by window-terminate-in-frame.errors.
//

@interface UIApplication( DummyOSSupport)
@end

@implementation UIApplication( DummyOSSupport)

- (void) os_waitEventsWithTimeout:(mulle_relativetime_t) timeout
{
}

- (void) os_pollGamepads
{
}

@end



@interface TerminatingWindow : NSObject <UIWindow>
{
   UIApplication   *_app;
}

- (void) setApplication:(UIApplication *) app;

@end


@implementation TerminatingWindow

- (void) setApplication:(UIApplication *) app
{
   _app = app;
}

- (void *) os_window
{
   return( NULL);
}

- (id <UIOSWindow>) OSWindow
{
   return( nil);
}

- (char *) pasteboardCString
{
   return( NULL);
}

- (void) setPasteboardCString:(char *) s
{
   MULLE_C_UNUSED( s);
}

- (id <UIGraphicsContext>) renderGraphicsContext
{
   return( nil);
}

- (void) applicationDidAddWindow:(UIApplication *) app
{
}

- (void) applicationDidRemoveWindow:(UIApplication *) app
{
}

- (void) applicationDidChangeWindowCount:(NSUInteger) count
{
}

- (mulle_relativetime_t) displayFrameIfNeeded:(mulle_absolutetime_t) now
{
   // this is a frame callback: -terminate must refuse to tear down here
   [_app terminate];
   return( INFINITY);
}

- (void) syncOSWindowPropertyChangesIfNeeded
{
}

- (void) setNeedsRefresh
{
}

- (BOOL) shouldClose
{
   return( NO);
}

@end



int   main( void)
{
   UIApplication      *app;
   TerminatingWindow  *window;

   app = [UIApplication sharedInstance];
   if( ! app)
   {
      mulle_fprintf( stderr, "sharedInstance failed\n");
      exit( 1);
   }

   window = [TerminatingWindow instance];
   [window setApplication:app];
   [app addWindow:window];

   // the runLoop enters DrawAndSwap and calls displayFrameIfNeeded:, which
   // terminates from within the frame - this must abort with guidance
   [app runLoop];

   mulle_fprintf( stderr, "terminate from frame callback did not abort\n");
   return( 1);
}

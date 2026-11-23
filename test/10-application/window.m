#import <MulleUIApplication/MulleUIApplication.h>


@interface MyWindow : NSObject <UIWindow>
{
   id   _renderGraphicsContext;
}
@end


@implementation MyWindow

- (void *) os_window;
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


- (void) applicationDidAddWindow:(UIApplication *) app
{
   assert( [NSThread mulleIsMainThread]);
}


- (void) applicationDidRemoveWindow:(UIApplication *) app
{
   assert( [NSThread mulleIsMainThread]);
}


- (mulle_relativetime_t) displayFrameIfNeeded:(mulle_absolutetime_t) now
{
   return( INFINITY);
}


- (void) syncOSWindowPropertyChangesIfNeeded
{
}


- (void) setNeedsRefresh
{
}


- (void) applicationDidChangeWindowCount:(NSUInteger) count
{
}


- (BOOL) shouldClose
{
   return( NO);
}

@end


// just a leak checking test really
int   main( void)
{
   UIApplication   *app;

   app = [UIApplication new];
   if( ! app)
   {
      fprintf( stderr, "sharedInstance failed\n");
      exit( 1);
   }

   [app addWindow:[MyWindow instance]];

   [app release];

   return( 0);
}
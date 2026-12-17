#import <MulleUIApplication/MulleUIApplication.h>


@interface UIApplication( DummyOSSupport)
@end

@implementation UIApplication( DummyOSSupport)

- (void) os_init
{
}

- (void) os_finalize
{
}

- (void *) os_createStandardCursor:(NSUInteger) shape
{
   return( NULL);
}

@end


//
// UIApplication gets gamepads as events, which arrive on the main thread.
// These private methods are what the event handling uses.
//
@interface UIApplication( GamepadPrivate)

- (void) _addGamepad:(id <UIGamepad>) gamepad;
- (void) _removeGamepad:(id <UIGamepad>) gamepad;

@end


@interface TestGamepad : NSObject <UIGamepad>
{
   char        *_guidUTF8String;
   char        *_nameUTF8String;
   NSInteger   _osIndex;
}
@end

@implementation TestGamepad

+ (id <UIGamepad>) gamepadAtOSIndex:(NSUInteger) i
{
   return( nil);
}

+ (NSRange) osIndexRange
{
   return( NSRangeMake( 0, 16));
}

- (instancetype) init
{
   return( [super init]);
}

- (instancetype) initWithOSIndex:(NSInteger) osIndex
                guidUTF8String:(char *) guid
{
   _osIndex        = osIndex;
   // instance owned memory, not MulleObjC_strdup, whose result is autoreleased
   // and must not be freed in -dealloc
   _guidUTF8String = MulleObjCInstanceDuplicateUTF8String( self,
                                             guid ? guid : "0300000000000000");
   return( self);
}

- (void) dealloc
{
   MulleObjCInstanceDeallocateMemory( self, _guidUTF8String);
   [super dealloc];
}

- (char *) guidUTF8String
{
   return( _guidUTF8String);
}

- (BOOL) isJoystick
{
   return( NO);
}

- (NSInteger) osIndex
{
   return( _osIndex);
}

- (void) getGamepadInfo:(struct UIGamepadInfo *) info
{
   memset( info, 0, sizeof( *info));
}

- (void) mullePerformFinalize
{
   // nothing to do for the fake
}

- (CADirection) direction
{
   return( 0);
}

- (BOOL) stateOfGamepadButton:(UIGamepadButton) button
{
   return( NO);
}

- (BOOL) getAnalogStickWithIndex:(NSUInteger) index
                            axes:(float [ 3]) axes
{
   return( NO);
}

- (BOOL) getDigitalStickWithIndex:(NSUInteger) index
                        direction:(CADirection *) direction
{
   return( NO);
}

- (void) os_pollGamepadInfo
{
}

@end


static int   check( char *msg, NSUInteger have, NSUInteger expect)
{
   if( have != expect)
   {
      fprintf( stderr, "%s: have %lu, expected %lu\n",
                      msg, (unsigned long) have, (unsigned long) expect);
      return( 1);
   }
   return( 0);
}


int   main( void)
{
   UIApplication      *app;
   TestGamepad        *p1;
   TestGamepad        *p2;
   TestGamepad        *p1_again;
   NSAutoreleasePool  *pool;
   int                fails;

   fails = 0;
   pool  = [NSAutoreleasePool new];

   app = [UIApplication new];
   if( ! app)
   {
      fprintf( stderr, "failed\n");
      exit( 1);
   }

   check( "empty slots", [app numberOfGamepadSlots], 0);
   check( "empty count", [app numberOfGamepads], 0);
   if( [app gamepadAtIndex:0])
   {
      fprintf( stderr, "gamepadAtIndex:0 should be nil\n");
      fails++;
   }

   // two identical pads (same GUID) must get distinct slots
   p1 = [[TestGamepad alloc] initWithOSIndex:0
                             guidUTF8String:"0300000000000000"];
   p2 = [[TestGamepad alloc] initWithOSIndex:1
                             guidUTF8String:"0300000000000000"];

   [app _addGamepad:p1];
   [app _addGamepad:p2];

   fails += check( "two twins, slots", [app numberOfGamepadSlots], 2);
   fails += check( "two twins, count", [app numberOfGamepads], 2);
   if( [app gamepadAtIndex:0] != p1 || [app gamepadAtIndex:1] != p2)
   {
      fprintf( stderr, "twins did not get distinct slots\n");
      fails++;
   }

   // unplug p1, slot 0 becomes a hole, p2 keeps slot 1
   [app _removeGamepad:p1];

   fails += check( "after remove, slots", [app numberOfGamepadSlots], 2);
   fails += check( "after remove, count", [app numberOfGamepads], 1);
   if( [app gamepadAtIndex:0])
   {
      fprintf( stderr, "slot 0 should be a hole\n");
      fails++;
   }
   if( [app gamepadAtIndex:1] != p2)
   {
      fprintf( stderr, "p2 must keep slot 1\n");
      fails++;
   }

   // replug p1 (same osIndex), it reclaims the hole, array does not grow
   p1_again = [[TestGamepad alloc] initWithOSIndex:0
                                   guidUTF8String:"0300000000000000"];
   [app _addGamepad:p1_again];

   fails += check( "after replug, slots", [app numberOfGamepadSlots], 2);
   fails += check( "after replug, count", [app numberOfGamepads], 2);
   if( [app gamepadAtIndex:0] != p1_again)
   {
      fprintf( stderr, "replug should reclaim slot 0\n");
      fails++;
   }
   if( [app gamepadAtIndex:1] != p2)
   {
      fprintf( stderr, "replug must not shift p2\n");
      fails++;
   }

   // removing an unknown gamepad is a no-op (p1 was already removed)
   [app _removeGamepad:p1];
   fails += check( "remove unknown, count", [app numberOfGamepads], 2);

   [p1 release];

   // repeated plug/unplug cycles must not grow the array
   [app _removeGamepad:p1_again];
   [app _removeGamepad:p2];
   [p1_again release];
   [p2 release];
   fails += check( "all removed, count", [app numberOfGamepads], 0);
   fails += check( "all removed, slots", [app numberOfGamepadSlots], 2);

   {
      int   k;

      for( k = 0; k < 50; k++)
      {
         TestGamepad   *pad;

         pad = [[TestGamepad alloc] initWithOSIndex:0
                                     guidUTF8String:"0300000000000000"];
         [app _addGamepad:pad];
         [app _removeGamepad:pad];
         [pad release];
      }
   }
   fails += check( "cycles, slots bounded", [app numberOfGamepadSlots], 2);
   fails += check( "cycles, count", [app numberOfGamepads], 0);

   [app release];
   [pool release];
   return( fails ? 1 : 0);
}

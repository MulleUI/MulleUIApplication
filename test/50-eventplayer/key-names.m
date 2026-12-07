#include <stdio.h>

#import <MulleUIApplication/MulleUIApplication.h>


//
// The player's key= lookup is UIEventKeyParseUTF8String(), the inverse of
// _UIEventKeyUTF8String(). This test pins the two together, so a key name can
// never again resolve to the wrong key or vanish from the script language.
//
static int   failures;


static void   expectKey( char *name, NSUInteger expected)
{
   NSUInteger   got;

   got = UIEventKeyParseUTF8String( name);
   if( got != expected)
   {
      mulle_printf( "  %s: expected %ld, got %ld\n",
                     name,
                     (long) expected,
                     (long) got);
      failures++;
   }
}


int   main( void)
{
   int              before;
   NSUInteger       checked;
   NSUInteger       key;
   NSUInteger       mismatches;
   UIEventPlayer   *player;
   BOOL             result;
   char            *s;

   player = [UIEventPlayer instance];

   mulle_printf( "=== UIEventPlayer key name test ===\n\n");

   // Test 1: the invariant that keeps the two lists from drifting apart
   mulle_printf( "Test 1: every named key round trips\n");
   checked    = 0;
   mismatches = 0;
   for( key = UIEventKeyFirst; key <= UIEventKeyLast; key++)
   {
      s = _UIEventKeyUTF8String( key);
      if( ! s)
         continue;
      checked++;
      if( UIEventKeyParseUTF8String( s) != key)
      {
         mulle_printf( "  %s does not round trip to %ld\n", s, (long) key);
         mismatches++;
      }
   }
   if( mismatches)
   {
      failures += (int) mismatches;
      mulle_printf( "  Round trip: FAILED (%lu names)\n", (unsigned long) checked);
   }
   else
      mulle_printf( "  Round trip: SUCCESS (%lu names)\n", (unsigned long) checked);

   // Test 2: the names the old table dropped or mis-resolved
   mulle_printf( "\nTest 2: punctuation and digits\n");
   before = failures;
   expectKey( "Apostrophe",   UIEventKeyApostrophe);
   expectKey( "Comma",        UIEventKeyComma);
   expectKey( "Minus",        UIEventKeyMinus);
   expectKey( "Period",       UIEventKeyPeriod);
   expectKey( "Slash",        UIEventKeySlash);
   expectKey( "0",            UIEventKey0);
   expectKey( "1",            UIEventKey1);
   expectKey( "2",            UIEventKey2);
   expectKey( "3",            UIEventKey3);
   expectKey( "4",            UIEventKey4);
   expectKey( "5",            UIEventKey5);
   expectKey( "6",            UIEventKey6);
   expectKey( "7",            UIEventKey7);
   expectKey( "8",            UIEventKey8);
   expectKey( "9",            UIEventKey9);
   expectKey( "Semicolon",    UIEventKeySemicolon);
   expectKey( "Equal",        UIEventKeyEqual);
   expectKey( "LeftBracket",  UIEventKeyLeftBracket);
   expectKey( "Backslash",    UIEventKeyBackslash);
   expectKey( "RightBracket", UIEventKeyRightBracket);
   expectKey( "GraveAccent",  UIEventKeyGraveAccent);
   if( failures == before)
      mulle_printf( "  Punctuation and digits: SUCCESS\n");
   else
      mulle_printf( "  Punctuation and digits: FAILED\n");

   // Test 3: Escape under its canonical name, plus the deprecated alias
   mulle_printf( "\nTest 3: function keys and Escape\n");
   before = failures;
   expectKey( "Escape",           UIEventKeyEscape);
   expectKey( "F10",              UIEventKeyF10);
   expectKey( "F25",              UIEventKeyF25);
   expectKey( "UIEventKeyEscape", UIEventKeyEscape);
   expectKey( "KeypadEnter",      UIEventKeyKeypadEnter);
   if( failures == before)
      mulle_printf( "  Function keys and Escape: SUCCESS\n");
   else
      mulle_printf( "  Function keys and Escape: FAILED\n");

   // Test 4: the menu chords are now writable in a script
   mulle_printf( "\nTest 4: chords load end to end\n");
   result = [player loadScriptWithUTF8String:
      "0.00 keyDown key=Comma mods=Control|Shift\n"
      "0.05 keyUp key=Comma mods=Control|Shift\n"
      "0.10 keyDown key=Equal mods=Control|Shift\n"
      "0.15 keyUp key=Equal mods=Control|Shift\n"
      "0.20 keyDown key=KeypadEnter\n"
      "0.25 keyUp key=KeypadEnter\n"
      "1.00 terminate\n"];
   if( result)
      mulle_printf( "  Chord: SUCCESS\n");
   else
   {
      mulle_printf( "  Chord: FAILED\n");
      failures++;
   }

   result = [player loadScriptWithUTF8String:
      "0.00 keyDown key=UIEventKeyEscape\n"
      "0.05 keyUp key=UIEventKeyEscape\n"
      "1.00 terminate\n"];
   if( result)
      mulle_printf( "  Deprecated alias: SUCCESS\n");
   else
   {
      mulle_printf( "  Deprecated alias: FAILED\n");
      failures++;
   }

   // Test 5: an unknown name still fails the load
   mulle_printf( "\nTest 5: unknown names rejected\n");
   before = failures;
   expectKey( "NoSuchKey", NSUIntegerMax);
   expectKey( "comma",     NSUIntegerMax);
   if( failures == before)
      mulle_printf( "  Unknown names not parsed: SUCCESS\n");
   else
      mulle_printf( "  Unknown names not parsed: FAILED\n");

   result = [player loadScriptWithUTF8String:
      "0.0 keyDown key=NoSuchKey\n"];
   if( ! result)
      mulle_printf( "  Unknown key rejected: SUCCESS\n");
   else
   {
      mulle_printf( "  Unknown key rejected: FAILED\n");
      failures++;
   }

   mulle_printf( "\n=== All tests completed ===\n");

   if( failures)
   {
      mulle_printf( "%d checks failed\n", failures);
      return( 1);
   }
   return( 0);
}

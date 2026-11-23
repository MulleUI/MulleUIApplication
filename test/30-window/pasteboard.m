#import <MulleUIApplication/MulleUIApplication.h>


//
// A null window has no system clipboard. UIPasteboard must not abort and must
// still provide an in-process copy/paste fallback.
//
int   main( void)
{
   UINullWindow   *window;
   UIPasteboard   *pasteboard;
   char           *text;

   window = [[UINullWindow alloc] initWithOSWindow:[UINullOSWindow instance]];

   pasteboard = [UIPasteboard pasteboardWithWindow:window];
   text       = [pasteboard textUTF8String];
   printf( "empty : %s\n", text ? text : "(null)");

   [pasteboard setTextUTF8String:"in-app clipboard"];

   // a fresh pasteboard instance must see the same in-process text
   pasteboard = [UIPasteboard pasteboardWithWindow:window];
   text       = [pasteboard textUTF8String];
   printf( "paste : %s\n", text ? text : "(null)");

   [window release];

   return( 0);
}
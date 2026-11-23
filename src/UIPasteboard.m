//
//  UIPasteboard.m
//  MulleUIApplication
//
//  Copyright (c) 2020 Nat! - Mulle kybernetiK.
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
#import "UIPasteboard.h"

#import "import-private.h"


//
// In-process fallback clipboard. UIPasteboard itself is a short-lived wrapper
// around the window's OS clipboard (see the comment in UIPasteboard.h), so the
// fallback text has to live outside the instance.
//
// It is only touched from the main thread: copy/paste menu actions and OSC 52
// handling all run there, same as the OS clipboard itself.
//
static char   *_fallbackTextUTF8String;


static void   _setFallbackTextUTF8String( char * s)
{
   struct mulle_allocator   *allocator;
   char                     *duplicate;

   allocator = &mulle_default_allocator;
   duplicate = s ? mulle_allocator_strdup( allocator, s) : NULL;
   mulle_allocator_free( allocator, _fallbackTextUTF8String);
   _fallbackTextUTF8String = duplicate;
}


@implementation UIPasteboard

- (void) dealloc
{
   [_window release];
   [super dealloc];
}


+ (instancetype) pasteboardWithWindow:(id <UIWindow>) window
{
   UIPasteboard   *pasteboard;

   pasteboard = [UIPasteboard instance];
   [pasteboard setWindow:window];
   return( pasteboard);
}


- (char *) textUTF8String
{
   char   *s;

   //
   // Prefer the OS clipboard. A window that cannot provide one (headless
   // backend, or an OS window that does not implement the selector) answers
   // NULL; fall back to the in-process clipboard instead of losing copy/paste
   // within the application.
   //
   if( [_window respondsToSelector:@selector( pasteboardCString)])
   {
      s = (char *) [_window pasteboardCString];
      if( s && *s)
         return( s);
   }

   return( _fallbackTextUTF8String);
}


- (void) setTextUTF8String:(char *) s
{
   //
   // Always remember the text in-process, so it can be pasted back even when
   // there is no OS clipboard. Then hand it to the OS, when it can take it.
   //
   _setFallbackTextUTF8String( s);

   if( [_window respondsToSelector:@selector( setPasteboardCString:)])
      [_window setPasteboardCString:s];
}

@end

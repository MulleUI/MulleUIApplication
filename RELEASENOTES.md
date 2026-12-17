### 0.2.1


fix: release a gamepad when it is replaced or removed

* `_addGamepad:` retained the pad for the slot array and
  `_removeGamepad:` (and the replace path in `_addGamepad:`) retained it again
  only to autorelease it, which cancelled out. The reference owned by the array
  was never dropped, so every unplugged or replaced gamepad leaked.

### 0.2.0








* README now explains adding MulleUIApplication as a CMake FetchContent
  subproject, alongside the existing mulle-sde and clib instructions
* API reference covers file descriptor polling driven by the run loop
  (`UIOSource`, `-addFileDescriptor:events:source:`) and simulated time
  (`-timestamp`, `-setTimeSimulated:`, `-advanceTimeBy:`)
* documents `UIApplication +existingInstance`,
  `-setRepeatTimeInterval:forTimer:`, `UIEventKeyParseUTF8String()`,
  `UIWindowStyleColorEmoji` and the process-wide pasteboard fallback
* describes tick-based `UIEventPlayer` playback (`-dispatchEventsForTick:`)
  and the mandatory OS pasteboard accessors
  `-pasteboardCString` / `-setPasteboardCString:`


feature: parse every key name in event scripts

* new UIEventKeyParseUTF8String() resolves a canonical key name back to its key code, the exact inverse of UIEventKeyUTF8String(), so the two lists can never drift apart
* an event script can now name punctuation, digits, function keys F13..F25, the keypad keys, the lock keys and the left/right modifier keys (Comma, Period, Slash, Semicolon, Apostrophe, the brackets, Backslash, GraveAccent, 0..9, CapsLock, ScrollLock, NumLock, PrintScreen, Pause, Menu, ...), making framework menu shortcuts such as Ctrl-Shift-Comma replayable
* key=Escape now presses Escape (256) instead of the letter E, and key=Equal / key=Minus reach Equal (61) and Minus (45) instead of E and M; the old spelling key=UIEventKeyEscape still resolves to Escape as a deprecated alias
* a unicode text= value containing ": " is no longer mistaken for a window index, so scripts that type a URL, a time or a key: value pair parse correctly instead of failing





feature: add simulated time, descriptor polling and tick-based event replay

* add a simulated application clock (`timestamp`, `setTimeSimulated:`, `setSimulatedTimestamp:`, `advanceTimeBy:`) for deterministic fast-forward runs and replays
* add `UIOSource` and file descriptor registration to the run loop (`addFileDescriptor:events:source:`, `removeFileDescriptor:`, `removeAllFileDescriptors`, `numberOfFileDescriptors`) with configurable `fileDescriptorLatency` and `idleLatency`
* add `setRepeatTimeInterval:forTimer:` to override a timer's repeat interval per application
* add tick-based event replay via `dispatchEventsForTick:` and `usesTickTimeline`; scripts accept `tick N` timelines plus `MouseDrag` and `Scroll` events with mouse button states
* stamp `UIEvent` instances from the application clock so simulated and real-time runs produce matching timestamps
* add `UIWindowStyleColorEmoji` window style
* `-terminate` now refuses to run during frame rendering and directs callers to `-requestTerminate`


feature: add window close veto, key equivalents and gamepad slot API

* new `UIWindowDelegate` protocol: a window can refuse a close request via `-windowShouldClose:` and the pending request is withdrawn from the OS window
* key equivalents: `-performKeyEquivalent:` and the virtual `UIEventKeyModifierPrimary` let shortcuts be declared once (Ctrl on Windows/Linux, Command on Apple)
* `UIEventKeyEquivalentUTF8String` builds shortcut labels ("Ctrl+Shift+Z", "⌘⇧Z") with a `UIEventKeyModifierNameFunction` hook for localized modifier names
* new `-numberOfGamepads` and `-numberOfGamepadSlots`; gamepads now live in stable, sparse slots so unplugging leaves a hole and replugging reclaims it
* event replay understands `unicode text="..."`, injecting typed characters as `UIUnicodeEvent`s at the last mouse location
* `UIControl` no longer swallows key events, so keys such as Tab and Escape reach the window instead of dead-ending in a focused control
* new graphics context methods for retained-on-main-thread rendering: `-repossessDrawnFramebuffer`, `-recycleRenderedFramebuffer:`, `-RGBABytesBitmapOfFramebuffer:allocator:` and `-haveGraphicsContext`


### 0.1.1

Various small improvements

* an event script can now name every key: `key=` resolves against the same name
  list that `UIEventKeyUTF8String()` emits, so `Comma`, `Period`, `Slash`,
  `Semicolon`, `Apostrophe`, the brackets, `Backslash`, `GraveAccent`, the digits
  `0`..`9`, `F13`..`F25`, the keypad keys, `CapsLock`, `ScrollLock`, `NumLock`,
  `PrintScreen`, `Pause`, the left/right modifier keys and `Menu` are reachable
  from a script. They had no script name before, so shortcuts the framework's own
  menus advertise (Ctrl-Shift-Comma and friends) could not be replayed
* `key=Escape` now presses Escape (256), not the letter `E`; `key=Equal` and
  `key=Minus` now reach Equal (61) and Minus (45), not `E` and `M`. The old
  spelling `key=UIEventKeyEscape` still resolves to Escape as a deprecated alias
* a `unicode text=` value containing `": "` is no longer mistaken for a window
  index: the `N:` prefix is only recognized when the colon directly follows the
  leading digits. Scripts that type a URL, a time or a `key: value` pair used to
  fail with a misleading "Failed to parse time" error

## 0.1.0




feature: add OS window graphics capability resolution

* new `effectiveWindowStyleMask:graphicsHints:` class method on the UIOSWindow protocol lets callers resolve which style bits a backend can honor before creating a window; the returned mask is binding
* new `osGraphicsContextClass` method lets an OS window report the concrete UIGraphicsContext subclass it needs
* `UIApplicationRunWindow()` global function removed in favor of `-runWindow:` — **BREAKING**


### 0.0.1

Various small improvements

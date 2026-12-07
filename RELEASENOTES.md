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

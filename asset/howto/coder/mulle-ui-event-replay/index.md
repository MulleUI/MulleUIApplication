<!-- keywords: mulle-ui-event-replay, replay, headless, UIEventPlayer, UINullWindow, UINullOSWindow, CI, testing, script -->
# mulle-ui-event-replay

Replay events on a null window to test UI behavior headlessly.

Use this topic for scripted event replay and headless (CI-friendly) testing without a real window backend.

## Understand first

```bash
mulle-sde api apropos UIEventPlayer
mulle-sde api apropos UINullWindow
mulle-sde code search loadScriptWithContentsOfFile
mulle-sde code search UINullOSWindow
```

## Local references (MulleUIApplication)

- `src/UIEventPlayer.h`
- `src/UINullOSWindow.h`
- `src/UINullWindow.h`
- `EVENT_SCRIPT_FORMAT.md`
- `test/50-eventplayer/app-replay.m`
- `test/50-eventplayer/parse.m`

## Quick recipe: headless event replay

```objc
UINullOSWindow   *nullOSWindow;
UINullWindow     *window;
UIEventPlayer    *player;

nullOSWindow = [UINullOSWindow instance];
[nullOSWindow setEventsReceiver:logger];

window = [[[UINullWindow alloc] initWithOSWindow:nullOSWindow] autorelease];
[app addWindow:window];

player = [UIEventPlayer instance];
[player loadScriptWithContentsOfFile:"events.txt"];
[player startPlayback];
```

With `UIGame`, use `-[UIGame startReplayWithContentsOfFile:]` instead of
calling `UIEventPlayer` directly. `UIGame` retains the player so it can call
`-dispatchEventsForTick:` during the simulation step. It rejects seconds-based
scripts; use tick-stamped events for `UIGame` replay.

## Event script format

Scripts use either relative monotonic time or simulation ticks. Supported
events:

```
0.0 mouseMove x=100 y=100
0.1 mouseDown button=Left x=100 y=100
0.2 mouseUp button=Left x=100 y=100
0.5 keyDown key=A
0.6 keyUp key=A
0.7 unicode text="Hello World"
1.0 terminate
```

### Drags and held buttons

The player tracks which mouse buttons are currently down. `mouseDown` sets the
bit before the event is delivered, `mouseUp` clears it before delivery, so the
released button is not reported as still held. A `mouseMove` between a down and
an up therefore carries the held mask, which is what makes `UIResponder` call
`mouseDragged:` instead of `mouseMoved:`.

```
0.10 mouseDown button=Left x=300 y=200
0.20 mouseMove x=300 y=240
0.30 mouseMove x=300 y=280
0.40 mouseUp   button=Left x=300 y=280
```

A `mouseMove` accepts an explicit `button=Left` or `buttons=Left|Right`
(`|` or `,` separated). The explicit value wins for that event and updates the
tracked mask:

```
0.20 mouseMove x=300 y=240 buttons=Left
```

`mouseDrag` is shorthand for a motion event that uses the tracked mask; it fails
to load with a line-numbered error if no button is down at that point:

```
0.10 mouseDown button=Left x=300 y=200
0.20 mouseDrag x=300 y=240
```

Each line is one event at one time. A `mouseDrag` is a single motion, not an
interpolated path over a duration. To script a smooth drag, write one motion
line per sampled point (or per tick).

### Scroll wheel

`scroll` delivers a `UIMouseScrollEvent`. `dx=`/`dy=` are notches (as the backend
delivers them), and at least one is required. `x=`/`y=` are optional and default
to the last mouse location. A wheel event never changes the held button mask.

```
1.00 scroll x=320 y=200 dx=0 dy=-1
1.10 scroll dy=1
```

Tick-stamped scripts replace the seconds field with `tick N`:

```
tick 6 keyDown key=Left
tick 30 keyUp key=Left
tick 60 keyDown key=Space
tick 72 keyUp key=Space
tick 90 terminate
```

Do not mix seconds and tick events in one script. Tick scripts do not start an
`NSTimer`; the owner (normally `UIGame`) calls `-dispatchEventsForTick:` at
each simulation step. Events at the same tick are dispatched in script order.

`unicode` types text: every UTF-32 character of `text` becomes one `UIUnicodeEvent`
(all at the same script time, they are dispatched one after the other). The value
is taken literally, either bare (`text=Hello`) or quoted with `"` or `'` so that
spaces are possible (`text='a b'`). The event carries the location of the last
mouse script event, which is where the OS would send it.

Multi-window: prefix with window index `N:`:

```
0: 0.0 mouseMove x=50 y=50
1: 0.1 mouseDown button=Left x=200 y=200
```

## Key facts

- Script time must stay monotonic
- Tick scripts must also stay monotonic, because due events are consumed in order
- Window prefixes use **application window index**, not OS handles
- Invalid window indices abort by default; use `-setAbortOnInvalidWindowIndex:NO` for sparse scripts
- `UINullWindow` strips retained-style flags — good for routing/replay tests, not retained-buffer behavior
- Replay input timing is deterministic, but game logic can still be random. Do not seed with `time(NULL)` when a replay must reproduce the same state; use a fixed seed or a deterministic test mode

## Deterministic replay

Replay fixes input timing, not game randomness. A run is only reproducible when
every other source of variation is controlled.

- Seed the session RNG once from a fixed value (constant or environment
  variable). Never seed with `time(NULL)`.
- Advance the RNG only from the simulation update. Do not advance it from
  `drawInContext:`, event handlers, logging, layout, or other incidental code.
  A variable number of draw calls per frame changes RNG consumption and makes
  replays drift.
- Do not read wall-clock time in simulation logic. Use the simulated frame time
  or delta provided by the application.
- Use tick-stamped replay with `UIGame` for deterministic stepping. Tick events
  are applied at simulation boundaries, not wall-clock seconds.
- Tick replay can be combined with `--mulleui-advance-ticks` and
  `--mulleui-dump-tick` in the game template; like all executable arguments,
  place them after `--`. Do not combine it with the frame-based
  `--mulleui-fast-forward` or `--mulleui-dump-frames`.
- To reach a nontrivial state, add an explicit app test mode that installs a
  deterministic scenario or spawn table (for example via
  `-DMYGAME_TEST_SCENARIO=capture`). Do not add temporary forced-sequence hooks
  to the source.
- The `mulle-ui/game-developer` template provides `--selftest` as a direct
  headless test of the fixed-tick loop and game rules. It drives
  `-advanceTicks:` / `-advanceToTick:` and must print its result and exit
  immediately. Use `--replay` for input-driven paths and
  `--scenario default|goal|win|lose` for a built-in state setup.
- Keep `mulle-sde` options before `--`. Everything after `--` goes to the
  executable, so `--timeout` placed after `--` is not seen by `mulle-sde`:

  ```bash
  mulle-sde run --timeout 90 -- --replay
  ```

  The frame-bounded run options also ignore the default timeout, so set an
  explicit `--timeout` for long replays.

For a game-specific recipe, see `mulle-sde howto cat mulle-ui-game/coder` and
`mulle-sde howto cat mulle-ui-pure-window/debugger`.

## API spellings

The exported API is:
- `loadScriptWithUTF8String:`
- `loadScriptWithContentsOfFile:`
- `loadScriptWithFILE:`
- `startPlayback`
- `stopPlayback`
- `dispatchEventsForTick:`
- `isPlaying`
- `usesTickTimeline`

Some older tests show `loadScriptFrom...` — prefer the exported header names.

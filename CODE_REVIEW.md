# Instrument Forge code review — 2026-10-28

## Fixed

- **Voice timer retention:** natural completion, voice stealing, panic, and destruction now cancel outstanding timeout/release tasks. Previously every note retained its Sound, voice, and engine closure for up to 60 seconds. Voice-off lookup now uses an ID table instead of scanning active voices. Timers clear their own handles before removal so they never cancel themselves.
- **Invalid input and startup:** the client waits for required replicated modules/folder, skips malformed JSON/invalid definitions, and agrees with the server that instance and definition names must match. Core schema checks now cover touch settings and duplicate bindings. Direct Engine callers cannot pass NaN/out-of-range MIDI notes or nonfinite velocity.
- **Out-of-range keyboard notes:** octave controls respect the MIDI ceiling for the selected base note. Base 84 can reach +2 octaves rather than producing notes above 127 at +3.
- **Multiplayer sessions:** a sender must panic before changing instruments, even with zero held notes, to clear ringing tails and listeners. Pedal events require a valid instrument. Remote clients ignore releases/pedal events for another instrument. Character/mute cleanup preserves rate budgets, and uncovered-note attempts consume scan budget. A malformed character root is ignored.
- **Spatial playback:** rolloff is configured before starting remote Sounds. Invalid hearing-distance values use a safe default.
- **Per-note world scans:** bound parts are indexed by instrument and MIDI note; hits visit only matching parts. Bind actions add a CollectionService tag, and runtime attribute changes update the index. Startup still supports previously bound, untagged parts. Dynamically binding an existing untagged world part from game code should also add the InstrumentForgePart tag.
- **Runtime cleanup:** service listeners and per-part attribute listeners disconnect on controller destruction. Pending color pulses are cancelled and original colors restored.
- **Editor errors:** key-name lookup is protected because indexing a nonexistent Roblox enum member throws; duplicate bindings are rejected. Unchanged textbox blur no longer creates undo entries/rebuilds. Editor rebuilds retain the requested scroll position. The 128-row limit is enforced before adding samples.
- **Range dragging:** a temporary transparent widget overlay captures drag movement/release across the widget; leaving the widget, losing focus, hiding, rebuilding, and unloading finalize and disconnect the drag. Each actual drag creates at most one bounded undo entry. This uses widget GUI input, not UserInputService, which does not handle Studio widget input.

## Verification

- 32 pure mapping/schema assertions.
- 95 protocol validation assertions.
- 17 audio engine assertions, including a 2,000-note voice-stealing stress loop that retains only two live timers at polyphony 2 and zero timers after teardown.
- 8 tests executing actual server source with deterministic Roblox service mocks: nearby-only routing, no performer echo, release after a listener leaves range, invalid-instrument rejection, mute/unmute, respawn, and disconnect.
- All six Luau source files compile; Rojo builds the distributable.

The test suite passes 152 assertions. These are automated logic/mocked-service checks. Live Studio drag interaction, generation/undo, authorized audio, and two-player/hardware playback remain unverified. Reopen Studio and regenerate instruments in existing places to deploy the revised generated runtime.

## API references checked

- [Roblox task scheduler API](https://create.roblox.com/docs/reference/engine/libraries/task) for cancellable delayed tasks.
- [ChangeHistoryService](https://create.roblox.com/docs/reference/engine/classes/ChangeHistoryService) confirms cancelled recordings revert captured changes; generation already uses that rollback path.
- [Studio widget input](https://github.com/Roblox/creator-docs/blob/main/content/en-us/studio/build-studio-widgets.md) documents GUI overlays for widget input instead of UserInputService.

## Follow-up: play keys also moved/jumped the character

Replaced passive UserInputService keyboard handling with InputController, which binds the configured keyboard/gamepad keys and performance modifiers at ContextActionPriority.High and returns Sink. The same callback plays/releases notes so sinking an input does not silence the instrument. The touch interface remains independent. Hiding the panel, disabling the GUI, switching definitions, or destroying the controller removes/rebuilds only Instrument Forge's binding; Roblox movement actions are never removed. Text focus bypasses note presses, and Cancel with KeyCode.Unknown releases all owned keys.

Added 21 mocked input-ownership assertions covering default play keys, Space, gamepad A, priority, repeats, cancellation, focus, hiding, rebinding, and teardown. The full suite now passes 173 assertions; the seven source files compile and the plugin builds. Actual character movement in a live Studio session still needs verification. Existing generated places must be regenerated to install InputController and the revised client.

API reference: [ContextActionService](https://create.roblox.com/docs/reference/engine/classes/ContextActionService).

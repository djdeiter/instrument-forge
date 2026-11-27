# Instrument Forge

A native Roblox Studio instrument-authoring plugin. Build keyboards, drum kits, sampler pads, or custom musical objects from Roblox audio assets, then generate an editable Luau runtime with multiplayer playback.

## Install and start

Install Instrument Forge from the Creator Store, then reopen your place and choose **Plugins → Instrument Forge**. For a local build, copy `dist/InstrumentForge.rbxmx` into the folder shown by Studio's **Plugins Folder** command.

1. Select Keyboard, Drum Kit, Sampler Pads, or Custom. Choosing a category starts a fresh draft; editor Undo restores the previous draft.
2. Name the instrument. Assign permitted Roblox audio IDs to every enabled sample. The Starters tab includes 15 presets using 63 original uploaded samples. Custom audio is also supported; the plugin does not upload audio.
3. Set root MIDI notes (`60 = C4`), ranges, transpose, and velocity bounds. A comma-separated list of audio IDs supplies round-robin takes. Add another row with the same root and a different velocity interval for a velocity layer.
4. Use **Auto-map roots** to divide A0–C8 at root-note midpoints, or drag the green range handles. Pink keys indicate gaps at preview velocity 100. Click a key to preview. Direct numeric fields cover MIDI 0–127, including notes outside the visual A0–C8 map.
5. Configure polyphony, attack, release, volume, input bindings, and touch panel settings in **Controls**.
6. In **Build**, validate and generate. Press Play. Click the runtime instrument title to cycle through generated instruments.

A repeated instrument name updates its definition. Different names create multiple instruments. Select a generated definition in Explorer and use **Load selected generated instrument** to edit it. The draft persists in local plugin settings; editor Undo/Redo is separate from Studio's generation/binding undo history. Draft history itself is session-only.

## Controls

| Input | Default behavior |
| --- | --- |
| A W S E D F T G Y H U J | Chromatic notes, or pad rows |
| Z / X; gamepad D-pad left/right | Octave down/up |
| Space; gamepad L2 | Sustain while held |
| Left Shift | Softer keyboard velocity |
| Gamepad A/B/X/Y/LB/RB | First six notes/pads |
| Touch or mouse | White/black keyboard keys or pad grid |
| On-screen octave buttons | Mobile octave changes |
| On-screen Sustain | Toggle sustain |

While the instrument panel is visible, its keyboard/gamepad bindings consume input before default character movement and jumping. Hide the panel to restore those controls. Typing in a focused text box does not play notes.

Keyboard/gamepad note bindings are editable using Roblox `KeyCode` names. Octave, sustain, and soft-velocity modifier bindings are fixed in this version. Touch panel height, transparency, and labels are editable. One octave is displayed at a time; there is no swipe keyboard. Touch velocity is fixed at 100. Non-keyboard one-shots ring out after release; looping samples use release/sustain. The voice manager steals the oldest voice at the configured polyphony limit and caps any individual voice at 60 seconds.

## Multiplayer

Generation installs:

- `ReplicatedStorage.InstrumentForge`: Core, Engine, InputController, NetworkGuard, and JSON instrument definitions.
- `ServerScriptService.InstrumentForgeServer`: server validation, event distribution, and lifecycle cleanup.
- `StarterPlayer.StarterPlayerScripts.InstrumentForgeClient`: local controls, prediction, and remote spatial playback.
- `ReplicatedStorage.InstrumentForge.Performance`: a RemoteEvent created by the server when Play starts.

The performer hears an immediate local voice. Other nearby players hear Sounds attached locally to the performer's character root. The server sends only approved instrument/note/velocity events; clients cannot request arbitrary asset IDs, playback speeds, volumes, or target players. No server purchase, damage, or other gameplay action is tied to this remote.

**Audience distance:** set the generated folder's `HearingDistance` attribute (default 150 studs; server clamps to 10–1000). Listeners in range when a note starts receive it. Walking into range does not join an already sounding note. Releases reach prior listeners even if they leave the radius. Audio falloff follows character positions.

**Server limits:** 40 note/pedal-down events per second with an 80-event burst allowance, at most the instrument's configured polyphony in held notes, one active instrument per player, MIDI notes 0–127, velocity 1–127, and sample-coverage checks. Note-off, sustain-up, and panic remain available when the note budget is exhausted. Duplicate/unknown note IDs are ignored; abandoned held notes expire after 60 seconds. Player removal, character removal/death, and mute clear remote performances. Respawn and mute preserve the player rate budget. Invalid uncovered-note attempts also consume that budget before a sample-coverage scan.

**Game-specific permission:** by default all players can play all generated instruments. Server game code can set `player:SetAttribute("InstrumentForgeMuted", true)` to stop that player's network performance. Ownership, seats, paid unlocks, and team rules should be enforced by server game logic; a client-side hidden UI is not authorization. Muting prevents broadcast; it does not prevent a modified client from playing audio privately to itself.

**Synchronization:** this is live event playback, not a sample-accurate shared transport. Network delay and Roblox asset loading affect timing. Preload your permitted assets in your game's loading flow for consistent starts. Local prediction can play a note that the server rejects under rate/held-note limits. Round-robin sequences advance per listener, so a listener entering mid-performance may hear a different alternate take.

## Model binding

Select BaseParts, select a sample row, and choose **Bind selected parts to current sample**. The plugin records instrument-name and MIDI-note attributes and an InstrumentForgePart tag. The client indexes bound parts by instrument/note rather than scanning the world on each hit. Parts pulse mint during the local player's performance and restore their original color. This is visual feedback, not skeletal drum-stick/keyframe animation or proximity interaction. Model pulses are currently local to the performer; multiplayer audio is spatialized at the performer, not at a bound world model.

## Runtime API

For custom local scripts, require the generated Engine and pass a decoded definition:

```lua
local root = game.ReplicatedStorage.InstrumentForge
local definition = game.HttpService:JSONDecode(root.Instruments["Grand Piano"].Value)
local engine = require(root.Engine).new(definition, game.SoundService)
local voice = engine:noteOn(60, 100)
engine:noteOff(voice)
engine:setSustain(false)
engine:panic()
engine:destroy()
```

This low-level API plays locally; the generated controller handles networking. Custom controllers can use the same validated `Performance` protocol: `on, name, token, note, velocity`; `off, name, token`; `sustain, name, boolean`; `panic`. Tokens must be positive integers up to 2147483647 and unique among held notes. Always send releases and panic on teardown. Send panic before switching instrument names, even after every held note has been released. No external app, DAW, HTTP service, or MIDI device is required.

## Build and verify

Install the official Rojo and Luau command-line tools, then:

```sh
./scripts/build.sh
python3 scripts/test.py --luau /path/to/luau
```

The package is generated directly from the Luau sources; there is no hidden dependency or download at runtime. Studio permission may be required for plugin-created scripts. Generated modules are overwritten when regenerating; keep custom extensions outside managed objects.

**Verified:** Rojo package builds; all seven source files compile with Luau; 32 mapping assertions, 95 networking protocol assertions, 17 engine lifecycle assertions, 8 server routing assertions, and 21 input ownership assertions pass. Engine and server tests use deterministic Roblox audio/timer/player stubs, not actual audio hardware or a live multiplayer session. The engine suite includes 2,000 rapid notes to check bounded timer retention.

Recommended two-player check: generate with an audio asset permitted in the test experience; use Studio's Server & Clients test with two players; play notes/chords, sustain, switch instruments, walk out of hearing range, respawn, disconnect, and verify no stuck audio. Test mute from the server and confirm the performer is no longer heard by the other client.

## Roblox references

- [Studio plugin dock widgets](https://create.roblox.com/docs/reference/engine/classes/Plugin)
- [Sound playback and spatial properties](https://create.roblox.com/docs/reference/engine/classes/Sound)

Pitch shifting uses Sound.PlaybackSpeed, changing duration with pitch. This is not time stretching. Audio ownership/access must be tested in the actual experience; a syntactically valid asset ID does not prove it can be heard.

Published by Los Palmos LLC. Not affiliated with or endorsed by Roblox Corporation. Support: admin@lospalmos.org


Starter audio: audio asset IDs are included, with original WAVs and mappings under assets/starter-pack. Roblox must permit the destination experience to use these assets; uploading under the seller account alone does not establish access for buyers. All starter samples are one-shots, including finite pad/organ notes and ambience; they are not seamless sustained loops. FX and drum kits are mapped to consecutive keys beginning at C4 for easy performance. Existing drafts are preserved; choose Starters to load an included preset.

## What this is

HardRock Composer is a REAPER ReaScript (Lua) that generates a complete rock session: tracks, routing, plugins with presets, markers and regions, generated MIDI drums, bass line, chord guide and automation. The repository _is_ the script folder inside REAPER's `Scripts/` directory, so the checked-out branch is what REAPER runs.

## Commands

```sh
lua Tests/run.lua                         # full suite, outside REAPER (Lua 5.4+)
git ls-files -z '*.lua' | xargs -0 -n 1 luac -p   # syntax check, as CI does
```

Run a single suite, such as `MusicTest`. `run.lua` has no filter, so this command repeats its setup:

```sh
lua -e 'package.path="Tests/?.lua;./?.lua;Core/?.lua;Data/?.lua;"..package.path; TESTS_DIR="Tests/"; REPO_ROOT="./"; reaper=require("MockReaper").api; require("MusicTest"); os.exit(require("Test").Run() and 0 or 1)'
```

- A new test suite must be added to the `suites` list in `Tests/run.lua`.
- CI (`.github/workflows/tests.yml`) runs the syntax check and the suite with Lua 5.4.9 (REAPER's version) and Lua 5.5.1. Code must work on 5.4, so it cannot use 5.5-only features.
- In REAPER, the entry point is `Main.lua`. `ExportPresets.lua` saves the loaded HRC plugin states into `Presets/`.

## Architecture

**Data-driven engine.** `Core/` contains logic only. Musical and project data live in `Data/` (track layout, DrumKit note map, palette) and `Styles/<Style>/`:

- `SongSettings.lua`: tempo, signature, key, bass, swing, humanization, seeds;
- `SongStructure.lua`: sections with chords, energy, transitions, feel, hits, ending, per-section bass;
- `Drums.lua`: hand-written patterns, `grooves` rules and `fills` rules.

`Styles/Index.lua` lists the styles. Do not hard-code musical values in `Core/`. Refer to things by `id` (`context.registry.tracks.kick`), never by display name.

**Every REAPER call goes through `Core/Reaper.lua`.** This is what lets `Tests/MockReaper.lua` replace the `reaper` API with in-memory state. In the same way, `Tests/FakeImGui.lua` stands in for ReaImGui, which lets the tests drive `UI/Window.lua` and its tabs (`UI/*Tab.lua`). Every UI function receives the ImGui module as a parameter. FakeImGui only exposes the functions in use, so a new ImGui call must be added there; it also checks that every Push is popped.

**Flow:**

```
Main.lua → UI/App (ReaImGui, if installed) → Window
                                           → Session (user choices, saved with ExtState per style)
         → Generator.Run(style, options)   → Session.Apply (choices applied to a copy of the style)
                                           → Builder.Build
```

The window does not call `Generator.Run`: it calls `Generator.Start`, which returns a job that runs one Builder stage per `Step()` (a coroutine), so that a progress bar can be drawn between two frames. `Generator.Run` steps the job to the end in one go.

`Builder` runs fixed stages after `Validator`, which reports every data error before the project is touched:

```
Project → Tracks → Routing → Properties → Plugins → Song → Markers → Regions
        → patterns/grooves/fills → Arrangement → Bass → ChordGuide → Automation
```

The stages share a `context`: `context.registry` holds tracks, plugins, grooves and fills, and `context.song` holds the laid-out sections.

`Builder.Build(style, "update_midi")` ("Update MIDI only") skips Project, Tracks, Routing, Properties and Plugins. Instead, `Update.Locate` finds the existing tracks before any change, then the Tempo and `Update.Clear` stages run, followed by the usual song stages.

- The update relies on marks (`Core/Marks.lua`): `P_EXT:HRC_ID` on tracks and items, and marker indexes saved in the project ExtState. Anything new that the generator writes into a project must be marked, or an update will duplicate it.
- A project generated before the marks existed is found by its track names.

**Drum plan.** This is the central musical structure. `Arrangement.DrumPlan(section, next, registry, qnPerBar, options)` returns segments `{bar, pattern, fromQN, toQN, transition}`. Several pieces feed it:

- grooves (`DrumGroove`);
- fills, builds and arrival crashes (`DrumFill`, `Transitions`);
- breaks and endings (`Breaks`);
- energy ramps (`Energy`).

`Bass` recomputes the same plan to lock onto kicks and to play runs with transition fills. A change to the plan therefore affects both the drums and the bass.

**Determinism.** Every random draw uses `Core/Random.lua`, seeded from `settings.drum_seed` or `structure_seed`, mixed with a name: see `DrumGroove.Seed(seed, name)` and `DrumFill.Generator(seed, sectionId, bar)`. The same style and choices must always produce exactly the same project. A new draw must use its own name salt so that it does not shift existing draws. Engine-only changes are expected to leave the MIDI of unchanged styles identical; check this by dumping every note before and after.

**Positions.** Drum and bass patterns use sixteenths within the bar: 16 per bar in 4/4, 24 in 12/8. `Timing` converts bars, QN and swing. `MidiWriter` writes patterns, applying dynamics (energy), humanization and swing.

`ARCHITECTURE.md`, written in French, is the reference for the module responsibilities and for the style data formats (grooves, fills, transitions, energy ramps, breaks, bass options).

## Conventions

- Code and code comments are in English. `ARCHITECTURE.md`, `ROADMAP.md` and `CHANGELOG.md` are written in French. `README.md` is in English.
- One feature per commit, and every commit passes `lua Tests/run.lua` on its own.
- A sprint ends with:
  - `CHANGELOG.md`: an entry `## Commit #NNNN — Title` (Added / Changed);
  - `Version.lua`: the version bumped (`0.N.0-alpha`);
  - `ROADMAP.md`: sprint items ticked (✅ / 🚧 / ⬜);
  - `ARCHITECTURE.md` and `README.md` updated.
- Data errors belong in `Validator`, with explicit messages. Tests assert those messages with `Test.Contains`.

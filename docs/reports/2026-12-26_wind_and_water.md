# 1.5.0-alpha: wind, hair, fights, ships, light and water (2026-12-26)

The developer's words are in `IDEAS.md` (2026-12-26). Pictures: `docs/screenshots/2026-12-26/v150_*`. Play-test list:
`docs/playtests/PLAYTEST_0.5.0.md`.

## What changed
| You said | What it was | What there is now |
|---|---|---|
| Cloth moves all the time, regularly, not by the wind | Every wave in the cloth was "clock x wind": each tiny change of wind made it jump | One air for the whole game. Gusts are patches that travel: you see one cross a meadow, reach a flag, fill a sail. No wind, no movement. |
| Clothes mix up, little detail | Layers were only pressed flat | Each garment is kept outside the one beneath it. Hems, seams, stitches, mended patches. |
| Grass too geometric | Photo tufts on flat cards | Near you every blade is a curve of its own; it bends for the wind and for your feet. |
| Hair and beards strange | Shapes of fur and shells | Strands laid over the skull and along the jaw, straight, wavy, coarse and coiled, lit the way hair is. |
| Boats more detailed and realistic | Simple hulls | A new shipwright: planks, wales, rails, rigging, blocks, carving, stern windows, gear on deck, every class its own. |
| Personalise and upgrade | A list of upgrades | A "Your ship" screen at any shipyard: paint, sails, carving, name, and two new upgrades (rudder, rigging). |
| A lesson in navigation, quests, guided part | One text at the start | The game always says the one next thing to do. A teacher comes aboard and takes you through nine steps, from casting off to tacking and mooring. Then a letter to carry, and mail runs against the clock on the notice boards. |
| Combat messy, no awareness, no styles | Everybody the same, all at once | Eight ways of fighting. Two attack, the others circle. Nobody hits a friend or walks off an edge. Gold flash: parry (Q). Red flash: dodge (Ctrl). |
| Light doesn't react | One wash of colour, black ground at dusk | Clouds stand over the world and dim the place beneath them. Sand and sea throw light back. The day comes into a room at the windows. At dusk only the sun's side is orange. |
| Water doesn't react | The same water everywhere | Calm behind an island, rough before it. Waves break on rocks, posts and hulls. Gusts darken it. You see the floor through clear shallows. |
| A balance | Waves threw you about | Waves push a swimmer about a third less. |

## Speed
1920x1080, High, a million people, RX 5700 XT, quiet PC. Average of two runs each, taken in turns.

| | 1.4.0 | 1.5.0 |
|---|---|---|
| Start town, standing / walking | 77 / 83 fps | 68 / 69 fps |
| Biggest town, standing / walking | 56 / 67 fps | 54 / 60 fps |
| Slowest 5% of frames, biggest town, standing / walking | 24 / 25 ms | 24 / 24 ms |
| Video memory | 2.51 GB | 2.60 GB |
| Loading | 37 s | 37 s |

So it is slower: about a tenth in towns' streets, up to a sixth walking in the start town. Where exactly has not been split up yet.

## Found and fixed on the way
- What you saw through water was lit twice, which made shallows black at dusk.
- The moon hung as a grey ball in front of the setting sun.
- The foam behind a boat glowed in the dark.
- Lamplit window panes shone yellow into the room by day.
- You played the jump animation whenever you were hit.
- Fights had become twice as deadly with the new runs of blows. Each blow is lighter now.
- The sailing teacher was invisible aboard.

## Tests
C# tests pass. All 90 Godot test files that were run pass, except that `map_view` never prints a result line (as before;
its checks pass). Not run: `ai_talk` and `llm` (they start the real AI model; the AI was not changed). New: `test_fighters`,
`test_ship_style`, `test_guide`, `test_world_light`; `test_fluid` is split in two. Changed on purpose: tests that press
attack now wait until the blow lands, and the swimmer test expects a gentler sea.

## Not done, and why
- Stealth: next, as you said.
- The wind that drives your ship is not weaker behind an island, only the water is calmer: getting stuck there is no fun.
- Swell does not bend round an island's corners.
- Nobody has played it yet: tests and pictures can't tell how the fights FEEL.
- The Windows export was not rebuilt.

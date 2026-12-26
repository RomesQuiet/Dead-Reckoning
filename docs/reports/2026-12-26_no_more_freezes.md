# 1.6.1-alpha: no more freezes on the way (2026-12-26)

Developer: "continue working on the performance while I play". Measured without a window, at low priority, with another game
running: the milliseconds are the game's own thread, not frame rates. No frame rate was measured.

| What | Before | After |
|---|---|---|
| Sailing up to the biggest town: worst single stop | 1655 ms | 37 ms |
| ...all the building work on the way | 10.9 s | 3.4 s |
| One 64 m piece of ground put in place (about 8 in a row each 64 m) | 21 ms | 2.9 ms |
| Preparing one person of the crowd (without body or first step) | 2.1 ms | 0.4 ms |
| Ship traffic, per frame | 0.43 ms | 0.07 ms |

1.4.0 is the "before" of the first two rows, 1.6.0 of the others.

## Why it froze
- Houses were built 30 a frame, whatever they cost, and their walls on the game's own thread.
- Each new size of box and each piece of ground was sent to the graphics card and read back, and the game waited for it.
- The game waited each frame for the water's worker thread.
- Each person read their behaviour and dialogue from the disk again.

## Tried and dropped
People further off taking every other step without looking: 7% of the crowd's cost when measured in turns in one run. Not worth it.

## Left
- The crowd in the biggest town is still the dearest part (about 0.12 ms a person and step), spread over many small things.
- Frame rates and pictures: need the game's window, with no other game running.

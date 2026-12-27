# 1.12.0-alpha: no stop at midnight, islands with ways of their own (2026-12-27)

Developer: "continue working on the performance while I play, and review your last work on NPCs and uniqueness and diversity of the world."

## Speed (a million people, headless, biggest town, idle priority; `tests/probe_parts.gd`)
Every game midnight (each 24 minutes of play) the game stood still:

| | Before | After | Why |
|---|---|---|---|
| People moving island, births, deaths | 214 to 1190 ms | 0.1 ms | each was looked for in a list of tens of thousands, one by one; now taken out together, on the crowd's own thread |
| Raids on islands you are not at | 543 ms | 5 to 15 ms | thousands of crews were copied over to find 30 |
| The world's books (ships, crews, Marines) | 55 to 123 ms | 2 to 5 ms | worked out on another thread; only news that somebody hears comes over |

Also: the C# half of the game was always built without the compiler's optimisations when run from the project folder. Two lines in the project files. It did not change the average: Low, 1280x720, a million people: 111 to 140 fps, before 110 to 144.
Tried and dropped: .NET's low-latency memory mode (no gain).
Left: .NET stops of 3 to 10 ms about twice a second while things stream in.

## Review of the talking (real AI, 34 lines of a newcomer)
| Found | Now |
|---|---|
| Nearly every answer ended in a question ("Why do you ask?") | statements; my own worked examples had taught it that |
| "Teach me to fight", "take 20 coins", "take me to your house" were talked about, not done | read by the game itself, done at once |
| "Take me to <an unknown place>" led to some rock | a place, a person or their own door by name; else they say they don't know it |
| After a deal the box closed on your next line | (1.11.1) |
| A very long talk is read again for 3 to 5 s before an answer | that happens while you read and type |
| Two lines for each trade | five or six |

## Uniqueness
See ADR-017. On a feast day three in four come to the square from four in the afternoon. In the test world: 34 islands, 34 ways of living, 17 greetings. Pictures: `docs/screenshots/2026-12-27/v1120_*`.

## Not checked
Midnight itself in the game's window (measured without one); how feasts feel with a full square; whether the colours are too even within one island.

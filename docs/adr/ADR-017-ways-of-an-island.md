# ADR-017: every island has ways of its own (2026-12-27)

**Status:** built (1.12.0-alpha). **Context:** developer: "review your last work on NPCs and uniqueness and diversity of the world". The review: clothes, words, evenings and the AI ignored the island a person lives on. From the snow to the desert people dressed and talked alike.

**Decision.** `src/sim/customs.gd` gives each island a greeting, a farewell, an oath, a saying, a boast, a dish, three cloth colours, one thing most people wear and why, pastimes they are given to, and a feast every 7, 9 or 11 days. It is worked out from the island's seed, culture, land and history (places.gd), not stored, so old worlds have it and no other dice move. It shows in:
- clothes (`looks._their_ways`; uniforms, pirates and captains stay as they were),
- greetings, passing words, overheard talk, the AI's notes (`talk.their_way`, `Customs.ai_note`),
- what they do of an evening (`pastime._ways`), and the square on a feast day (`src/view/feast.gd`: poles and pennants, taken down the day after),
- play: ask for their ways and you know them (`player.ways_known`, saved, on the map); greeting somebody their way pleases them once a day, another island's greeting gets a look.

**Options left out.** Names by culture: people of existing worlds would be renamed. New generation of towns by custom: needs a new BUILDER, which ends saved worlds.

**Consequences.** New words go in data/customs.json, tests/test_customs.gd checks that no line has a hole. People you already know may wear other colours than before.

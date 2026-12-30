# ADR-022: Stories, grown from what happened

**Status:** accepted (developer, 2026-12-30: "every quest looks like a sidequest... like the building generator, there should be a quest generator, with quests that have many possibilities and are long, and many things happen, dynamic, created just because it happened in the world, and they should really have interesting stories"), built in 0.31.0-alpha, waits for the play-test.

**Context.** Quest chains were 2-4 fixed steps with a phrase picked for each, one person in three had one, and nothing you did changed them.

**Decision.** One generator makes long stories (about 11 scenes). `src/sim/story.gd` (pure) + `data/stories.json` (all words) + `src/view/stories.gd` (plays them).
- **Spark:** a story exists only because of a real event: a raid, a ship stolen, cargo lost, a house shot down, a boat sunk, a killing, a brawl, a fight at sea, hunger, relief money, a change of flag, neighbours turned pirate, a debt, a relative abroad, or something YOU did. One event = one story, told by whoever it befell.
- **Truth:** decided at the start: a neighbour did it (19 motives, chosen by their real purse, nerve, pride, whom they envy), the giver did it, a captain came for an old score, the missing one wants to stay missing, or it was you.
- **Clues** are read off the real culprit (trade, street, temper, first letter) and picked so that together they leave one suspect. So you can work it out, and you can be wrong: an innocent is driven out, really.
- **Scenes** are chosen one at a time from what you did (flags), who is alive, whether the crew still sails, and what was told already. Nothing "fails" because you were slow: the culprit runs, the story turns.
- **Verbs** are the game's own: talk, search, follow unseen, fight, men who come for you, hail or beat a ship, take somebody across, wait, a moment in the street.
- **Ends:** 28, by what you decided. Days later somebody remembers you (a gift, a letter, a knife).
- **Law (ADR-020/021):** cast, crews, coins and moves are real; tests/test_stories.gd counts every coin.

**Options left out.** Letting the AI write the plot: a small model forgets who did it. It does know each person's secret in free talk (`ai_note`).

**Consequences.** Chains (`chain_gen.gd`, `data/chains.json`, wrongs.json "shapes") are gone; only the guide's letter still uses the step machinery. Small favours and boards stay as "small jobs", shown under the story.

**Changed the same day (0.32.0; developer: "stories don't connect and there isn't much the player can do apart from talking and travelling").** Scenes were drawn nearly by dice. Now the middle of a story is made of CHAINS (a scene's `then`): each link hands over the next (a planted paper -> the box it names; an empty house -> the camp -> the walk home; a runner -> what he sank; a false lamp -> the men it calls -> their stores; three lies -> who digs). A new chain starts with a `why`, spoken by whoever or whatever the last scene ended with (`from`). More than half of the scenes are deeds (test_story measures it). Stories are tied together too: people remember you (`story_people`), and three sawn coins (`story_halves`) lead to the captain who paid for all of it.
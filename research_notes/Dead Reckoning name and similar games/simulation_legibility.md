# Simulation Legibility and Cheap Off-Screen Simulation in Big Sim Games

Context: notes for a solo game with ~20,000 simulated NPCs (jobs, money, memories, gossip, information travelling at ship speed). Research done 2026-12-01 with a small search budget (about 13 calls); most findings come from search snippets plus one full article fetch. Verify quotes against the originals before publishing them.

## RimWorld: AI storyteller, apophenia, how much simulation is needed

### Takeaway
Sylvester's position is that a simulation should be simple enough to observe and understand. The player's imagination does the rest of the storytelling. Simulation the player cannot see adds cost but no story.

### Cited Findings
- Sylvester argues a simulation should be "not overly complex, and that a player can observe and comprehend." His negative example is Ultima Online, where players could not see how one species' decline affected another — [Game Developer: How RimWorld fleshes out the Dwarf Fortress formula](https://gamedeveloper.com/design/how-i-rimworld-i-fleshes-out-the-i-dwarf-fortress-i-formula)
- He says RimWorld "shows enough that it constrains the imagination a little bit" and that "the real engine of story is the gameplay systems themselves" — [same article](https://gamedeveloper.com/design/how-i-rimworld-i-fleshes-out-the-i-dwarf-fortress-i-formula)
- The AI Storyteller is described as an "algorithm that generates events from a categorized database, based on a few statistics about what's happening in the game." It "eases off when the colony population drops" — [same article](https://gamedeveloper.com/design/how-i-rimworld-i-fleshes-out-the-i-dwarf-fortress-i-formula)
- Apophenia, as covered by RPS: the human tendency to see patterns in randomness. Sylvester is quoted saying players get more story meaning from an event than the mechanics actually represent — [Rock Paper Shotgun, "How RimWorld Generates Great Stories" (2016, via mirror)](https://hn.jakechampion.name/reader/https://www.rockpapershotgun.com/2016/08/12/how-rimworld-generates-great-stories)
- Simple graphics are deliberate: they leave room for the player's interpretation, and the time saved goes to story content. Source is a 2021 community transcription of Sylvester's notes, not verified against the original — [GitHub gist](https://gist.github.com/sogaiu/43062593347ba62464c45b25ddabc878)
- Different storytellers exist for different players: one supports players who just like building, another gives a steadier classic challenge curve — [Breitbart interview with Sylvester, 2016](https://www.breitbart.com/tech/2016/10/03/games-are-just-systems-rimworld-developer-tynan-sylvester-on-the-measure-of-a-game-by-the-emotion-it-creates)
- His GDC talk framed RimWorld as designed "not as a game, but as a story generator" — [Game Developer: RimWorld, Dwarf Fortress and procedurally generated storytelling](https://gamedeveloper.com/design/rimworld-dwarf-fortress-and-procedurally-generated-story-telling)
- Sylvester wrote *Designing Games: A Guide to Engineering Experiences* (O'Reilly) — [O'Reilly author page](https://www.oreilly.com/pub/au/5379)

### Inferences
- With 20k NPCs, most gossip and memory detail will never be seen. Simulate in full detail only what can show up on screen (dialogue, logs, prices). Let apophenia fill the gaps.
- A storyteller layer that watches a few summary stats and injects events can give pacing that pure emergence won't.

### Gaps
- I did not find or fetch the book's chapter text on apophenia ("Elegance" and "Narrative" chapters), or the Ludeon blog post on graphics and apophenia.

## Dwarf Fortress and Caves of Qud: legibility through text, legends and generated history

### Takeaway
Both games make deep history readable mainly as text. Dwarf Fortress has Legends mode. Caves of Qud generates history as in-world accounts (myths, texts, word of mouth) rather than simulating it faithfully, and it deliberately bends cause and effect.

### Cited Findings
- Adams: Legends mode is where players read the stories the world generates. A whole class of players don't play either of the traditional modes and just read — [PC Gamer: Dwarf Fortress creator doesn't like playing games like DF](https://pcgamer.com/the-creator-of-dwarf-fortress-doesnt-really-like-to-play-games-like-dwarf-fortress)
- At Gamescom 2026, Adams discussed how he decides whether a simulation is worth adding, and why people value mechanics-driven stories over AI-generated ones (excerpt only) — [PC Gamer, 2026](https://www.pcgamer.com/gaming-industry/game-development/dwarf-fortress-creator-says-we-have-a-natural-lean-towards-human-made-stories-but-but-were-all-going-to-be-very-sorely-tested-in-the-coming-years-by-ai/)
- In 2016 Adams said DF was "42%" of the way to simulating existence. Features that don't make the cut get "kicked down the road" — [PC Gamer, 2016](https://www.pcgamer.com/uk/dwarf-fortress-creator-on-how-hes-42-towards-simulating-existence/2)
- Grinblat's GDC 2018 talk covers generating histories for Caves of Qud — [GDC Vault: Procedurally Generating History in Caves of Qud](https://gdcvault.com/play/1025379/Procedurally-Generating-History-in-Caves)
- Grinblat and Bucklew (2017) used a state machine plus a replacement grammar to generate mythic biographies that "subvert historical cause and effect" — [PCG Workshop paper](https://pcgworkshop.com/archive/grinblat2017subverting.pdf)
- Qud's history system is based on historical accounts (word of mouth, ancient texts) rather than pure simulation. It draws on Dwarf Fortress and Epitaph. Each world has 5 generated sultan periods — [Caves of Qud wiki: World generation](https://wiki.cavesofqud.com/wiki/World_generation); [Wikipedia](https://Www.Wikipedia.org/wiki/Caves_of_Qud)
- GDC 2019 talk on village generation, and a Unity case study on systems-driven design — [Game Developer](https://www.gamedeveloper.com/design/tapping-into-the-potential-of-procedural-generation-in-caves-of-qud); [Unity](https://unity.com/resources/systems-driven-design-in-caves-of-qud)

### Inferences
- Qud's approach fits ship-speed information: what an NPC "knows" can be an account that may be distorted or out of date, not ground truth. Gossip then becomes both cheap and legible, since the account itself is the text the player reads.
- A searchable log or chronicle, in the style of Legends mode, makes the off-screen simulation visible after the fact.

### Gaps
- I did not fetch the GDC talk transcripts, so I have no direct quotes on how text logs are filtered to avoid overload.

## Crusader Kings III: making relationships and secrets readable

### Takeaway
CK3 turns hidden social state into named, discrete objects (Secrets, Hooks), with a strength attached. It also hyperlinks every important term into nested tooltips and shows numeric breakdowns.

### Cited Findings
- Characters acquire Secrets by doing frowned-upon or illegal things. A spymaster can uncover them and turn them into Hooks (blackmail). A hook's source sets its strength — [CK3 Dev Diary #5: Schemes, Secrets and Hooks](https://forum.paradoxplaza.com/forum/threads/ck3-dev-diary-5-schemes-secrets-and-hooks.1289167)
- Hooks and secrets can be used against the player. Players can show mercy by dropping a hook — [Prima guide](https://primagames.com/gaming/crusader-kings-3-intrigue-schemes-hooks-secrets); [Dev Diary #5](https://forum.paradoxplaza.com/forum/threads/ck3-dev-diary-5-schemes-secrets-and-hooks.1289167)
- Nested tooltips ("tooltips will, themselves, have tooltips") were part of an explicit push to make the game easier to learn — [PC Gamer](https://pcgamer.com/the-crusader-kings-3-team-is-working-hard-to-make-the-game-easier-to-learn)
- A preview called the tooltip system the most important accessibility feature, because every important term is highlighted — [Shacknews preview](https://shacknews.com/article/118072/crusader-kings-3-hands-on-preview-evolving-the-intricacies-of-lineage-statecraft?amphtml=1)
- The UI breaks down values such as prestige income into their components — [CK3 Dev Diary #87](https://www.paradoxinteractive.com/zh-CN/games/crusader-kings-iii/news/dev-diary-87-royal-modding)

### Inferences
- Reify gossip and memories into a small set of typed facts ("knows X about Y", source, age, reliability) that the UI can hyperlink. Raw scalar opinions are harder to show.
- Opinion breakdowns ("+10 shared voyage, -20 owes money") make NPC attitudes explainable.

### Gaps
- I could not read the full Dev Diary #5 text; I only saw fragments.

## Kenshi: scope, off-screen simulation, solo-dev lessons

### Takeaway
Kenshi took about 12 years, mostly by one person (Chris Hunt) at first. It is the clearest example of the time cost of a solo open-world sim. I found nothing about how it simulates off-screen agents.

### Cited Findings
- Development was primarily led by one person over twelve years. Released 6 December 2018 — [Wikipedia: Kenshi](https://www.wikipedia.org/wiki/Kenshi_(video_game))
- Hunt started in 2006 but spent the early years learning programming — [GamePressure](https://www.gamepressure.com/newsroom/kenshi-comes-from-12-years-of-work-by-lone-developer/zd5d13). Other secondary sources date the start of real work to 2008 (dates conflict).
- He worked part-time as a security guard to fund the early years. Early access came in 2013. A small team (Lo-Fi Games) joined later — [Siliconera](https://www.siliconera.com/kenshis-eight-year-development-journey-from-one-man-rpg-to-a-teams-success/); [MeinMMO](https://mein-mmo.de/en/one-of-the-best-open-world-games-on-steam-was-developed-by-a-man-and-took-him-12-years,1020467)
- Hunt: making a game is like writing a book; you need the motivation to work every day without getting bored (2017, reported via MeinMMO) — [GameSkinny](https://www.gameskinny.com/culture/behind-the-scenes-with-the-developers-of-kenshi/)
- Hunt: "too many games let the player succeed," which he finds "mind-numbingly boring" — [PC Gamer](https://www.pcgamer.com/games/survival-crafting/too-many-games-let-their-players-succeed-says-developer-of-notoriously-tough-survival-rpg-kenshi-and-thats-mind-numbingly-boring-to-me)
- Interview on surviving Greenlight and a decade of development — [PCGamesInsider](https://www.pcgamesinsider.biz/indie-interview/68200/surviving-steam-greenlight-and-decade-of-development-with-lo-fi-games-chris-hunt/)

### Inferences
- Early access and an early small team made a decade-long solo project viable financially.

### Gaps
- No primary source found on how Kenshi handles off-screen squads and faction simulation. The common belief that only loaded cells simulate in full is unverified.

## Mount & Blade II: Bannerlord and X4: off-screen armies, ships and economy

### Takeaway
Both use level-of-detail simulation. Bannerlord runs every party on an abstract campaign map and resolves fights with autoresolve. X4 splits the world into "high attention" (full physics near the player) and "low attention" (simplified maths elsewhere). Both draw recurring complaints that the abstraction breaks: economy exploits in Bannerlord, and combat results in X4 that differ by attention level.

### Cited Findings
- Bannerlord: lords, bandits, caravans and hideouts are all "parties" in a sandbox simulation of a feudal world — [Bannerlord Dev Blog 3: Unexpected Parties](https://taleworlds.com/en/Games/Bannerlord/Blog/4)
- Developers used heat maps of party paths and the flow of goods to check map AI — [Dev Blog: Heat Maps](https://gamebanshee.com/k4yqu)
- Pathfinding cost: many parties constantly compute distances to potential targets, so it needed optimizing — [Dev Blog 30/05/19](https://taleworlds.com/en/Games/Bannerlord/Blog/112)
- Economy design intent: cheaper goods help a town develop and benefit its lord — [Dev Blog: Economy and Trade](https://gamebanshee.com/k4cr3)
- Player complaints: prices collapsed after patch 1.4.2 (2020); AI caravans "evened out prices everywhere," killing trade profit; crafting or looting out-earns workshops and caravans — [Steam thread](https://steamcommunity.com/app/261550/discussions/0/2948125678382965939); [Steam thread](https://steamcommunity.com/app/261550/discussions/0/3129415222163720997); [Tom's Guide opinion](https://www.tomsguide.com/opinion/i-hate-to-say-it-but-bannerlord-hasnt-fulfilled-its-potential-not-even-close). These are anecdotal and span many versions.
- X4: an Egosoft developer said high/low attention and the older IS/OOS terms are equivalent. Objects are fully simulated near the player and simplified elsewhere — [Steam discussion](https://steamcommunity.com/app/392160/discussions/0/603027953652077751); [PCGH](https://www.pcgameshardware.de/X4-Foundations-Spiel-61270/Specials/Timelines-DLC-Update-Vulkan-Tech-Test-Release-1449923/galerie/3896065/)
- Community estimates of the high-attention radius vary (about 40–150 km). Patch 4.10 improved low-attention capital-ship combat. Players found weapon effectiveness differs between modes (smart missiles strong in low attention, no friendly fire) — [Steam discussion](https://steamcommunity.com/app/392160/discussions/0/6664812048260991709); [SteamDB patch notes](https://steamdb.info/patchnotes/7350010)

### Inferences
- The main LOD risk is divergence: if the abstract and detailed models give different results, players notice and exploit it, as with X4 combat. Run both tiers from the same rules and stats where possible.
- In Bannerlord, perfectly efficient AI traders flattened price differences. With ship-speed information, stale prices become a natural source of arbitrage, which is a design advantage.

### Gaps
- No Egosoft primary document on how low-attention economy and trade work. I did not search for X4 economy complaints specifically.

## Wildermyth: generated characters players care about

### Takeaway
Wildermyth gets attachment by tying a generated personality to visible life changes (aging, maiming, romance, rivalry), alternating handcrafted and procedural story layers, and carrying favourite heroes forward through its Legacy system.

### Cited Findings
- Each hero has a generated history that shapes their personality and gives quest hooks. Personality decides who falls in love and who hates each other — [Turn Based Lovers interview](https://turnbasedlovers.com/10-turns-interview/with-wildermyth-developer)
- Heroes age, form relationships, get maimed, die and retire. Favourites go into the Legacy and can be recruited in later campaigns — [GameBanshee interview](https://gamebanshee.com/xykr3)
- Nate Austin describes the game as alternating "layers of handcrafted and procedural content" — [Wikipedia: Wildermyth](https://en.wikipedia.org/wiki/Wildermyth)
- Devlog on legacy villains: "a monster isn't the same thing as a story" — [Design Journal: Villains](https://wildermyth.itch.io/wildermyth/devlog/81164/design-journal-villains)
- Podcast: "Balancing Procedural and Intimate Storytelling in Wildermyth" — [Game Maker's Notebook](https://gamemakersnotebook.libsyn.com/balancing-procedural-and-intimate-storytelling-in-wildermyth)

### Inferences
- With 20k NPCs, keep this depth for a small "promoted" set: the crew and recurring contacts get full memory and history. Everyone else stays statistical until they are promoted.

### Gaps
- Podcast content not transcribed.

## The Sims and level-of-detail simulation for off-screen agents in general

### Takeaway
Will Wright says the real simulation runs partly in the player's head. The computer model only needs to match the player's mental model. The engineering version of this idea is simulation LOD, as in Kingdom Come and AC Unity.

### Cited Findings
- Wright: the player reverse-engineers the simulation. The computer model is "an intermediate model to the model in the player's head" — [Game Studies interview (Pearce)](https://www.gamestudies.org/0102/pearce); [Salon 2000](https://www.salon.com/2000/02/17/wright_5)
- Wright: some things the computer isn't suited for, "we actually run that in the player's imagination" — [GamesBeat Q&A](https://gamesbeat.com/?p=60077)
- Sims 2 behaviour was changed to match the model in the player's head more closely — [GamesRadar](https://www.gamesradar.com/the-sims-2-inside-the-mind-of-will-wright/2)
- Warhorse, GDC: AI simulation LOD for thousands of NPCs in KCD and KCD2 keeps frame time and memory down, and the scripting layer stays unaware of LOD levels — [GDC Vault](https://gdcvault.com/play/1035718/Supporting-Thousands-of-NPCs-in); [schedule](https://schedule.gdconf.com/session/supporting-thousands-of-npcs-in-kingdom-come-deliverance-kingdom-come-deliverance-ii/915120). A secondary source says KCD2 has about 2,400 NPCs (unverified) — [GameDev.net](https://gamedev.net/news/supporting-thousands-of-npcs-in-kingdom-come-deliverance-kingdom-come-deliverance-ii-r5526/)
- AC Unity: swapped low-res and high-res NPCs from a pool without the player noticing. About 40 full AIs supported thousands of crowd NPCs — [GDC Vault: AI Recycling](https://www.gdcvault.com/play/1022141/contactUs)
- Chenney (2001): simulation LOD means reducing the cost of AI and physics "without significantly reducing the quality of the behaviors" — [Simulation Level of Detail](https://www.academia.edu/52854015/Simulation_Level_Of_Detail)

### Inferences
- Suggested setup for 20k NPCs, in tiers: (1) full agents near the player or ship; (2) daily coarse updates for NPCs on the same station; (3) statistical or aggregate updates elsewhere, with events resolved lazily when the player arrives. Information delay at ship speed hides the gaps between tiers, because the player only ever sees stale reports from far away.
- Keep game logic and scripts unaware of the LOD tier, as Warhorse did, so the tiers don't diverge.

### Gaps
- No transcript of the Warhorse talk, so the specific LOD tiers are unknown.
- I found no primary source on The Sims' off-lot simulation of neighbourhood Sims (for example, Sims 3 "story progression").

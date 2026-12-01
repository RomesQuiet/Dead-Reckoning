# Living-World NPC Simulation and LLM NPC Conversation: Lessons for "Dead Reckoning"

Research date: 1 December 2026. Search budget was limited to about 12 calls. Claims marked "(background knowledge, unverified this session)" are widely reported but I did not fetch a source for them in this session. The report writer should treat them as lower confidence or check them before using them.

## Which games did NPC simulation with memory, gossip, reputation and travelling information, and how did players receive it?

### Takeaway
The systems players remember are the ones that turn simulation into a personal story about the player: the Nemesis orcs who remember you, Dwarf Fortress legends, RimWorld colonist dramas. Ambitious world-ecology simulations (Ultima Online's ecology, Oblivion's Radiant AI) were cut back or broke down, either because players wrecked them or because their results were invisible or chaotic.

### Cited Findings
- **Ultima Online (1997) ecology.** The design had creatures like dragons seeking to satisfy "something like Maslow's hierarchy of needs" instead of waiting to be killed — [MIT Technology Review, 2023](https://www.technologyreview.com/2023/02/17/1068027/ultima-online-oldest-metaverse/amp/).
- The popular account is Starr Long's: players "just killed everything," so fast that spawning could not keep up and the simulation never got going — quoted in [Ultima Codex](https://ultimacodex.com/2012/02/the-making-of-ultima-online/).
- Raph Koster disputes that account. He says the ecology ran in alpha, was rewritten during beta by an engineer who did not like or understand it, and that the AI was disabled for reasons unrelated to the ecology's collapse. He also says no dragons ever raided villages — [Raph Koster, "Did players destroy the UO ecology?"](https://www.raphkoster.com/?p=46439); see also [UO's resource system](https://raphkoster.com/?p=517). The sources conflict, and the developer accounts do not agree with each other.
- Richard Vogel is relayed as saying that much of the world simulation was removed because players did not behave as expected — [jtauber blog, 2004](https://jtauber.com/blog/2004/03/13/free_markets_and_ecosystem_simulation/). This is a secondhand account.
- **Oblivion's Radiant AI (2006).** It was dialed back before release because, left unchecked, it could throw the world into chaos. A programmer confirmed the team had to stop some NPCs from attacking each other — [The Escapist](https://escapistmagazine.com/?p=44251).
- When early Skyrim Radiant plans were pitched, Todd Howard asked whether the team had "any ideas that don't involve murder" — [FRVR](https://frvr.com/blog/news/elder-scrolls-designer-explains-that-radiant-ai-is-an-enormous-investment-for-bethesda-but-every-improvement-actually-makes-it-less-noticeable-to-players/).
- Bruce Nesmith, Skyrim's lead designer, on the FRVR Podcast (October 2025): "The quirkiness of Radiant AI in Oblivion is what makes it noticeable." Skyrim's smoother version was more widespread but less noticeable, and the system was an "enormous" investment that took several games to get right — [FRVR, 16 Oct 2025](https://frvr.com/blog/news/elder-scrolls-designer-explains-that-radiant-ai-is-an-enormous-investment-for-bethesda-but-every-improvement-actually-makes-it-less-noticeable-to-players/).
- Skyrim's Radiant system grew from a napkin drawing by Howard. The idea was to move from NPCs reacting to each other toward the world reacting to the player — [PC Gamer](https://www.pcgamer.com/games/the-elder-scrolls/skyrims-version-of-radiant-ai-was-developed-from-a-drawing-todd-howard-made-on-a-napkin/).
- Players still enjoy Oblivion's NPC needs-and-goals quirks, such as an elf stealing food when hungry, as comedy — [PC Gamer](https://www.pcgamer.com/games/the-elder-scrolls/after-hearing-the-king-of-funny-elder-scrolls-clips-explain-how-oblivion-npcs-work-i-have-a-newfound-respect-for-elves-who-steal-food-when-theyre-hungry-and-husbands-who-fight-their-wives-dogs).
- **Shadow of Mordor / Shadow of War (Nemesis system).** Warner Bros. holds a patent on it that runs to 11 August 2036. Granted in 2021, it is criticised as broad. It came back into the news when Warner Bros. shut down Monolith in February 2025 — [TechRadar](https://www.techradar.com/gaming/shadow-of-mordors-nemesis-system-will-remain-warner-bros-property-until-2036); [Push Square, Feb 2025](https://pushsquare.com/news/2025/02/fans-are-fuming-warner-bros-patented-the-nemesis-system-but-isnt-using-it).
- Fans still praise the Nemesis system years later. One commenter called a Nemesis encounter "the single best 'boss' encounter I've experienced" — [Push Square](https://pushsquare.com/news/2025/02/fans-are-fuming-warner-bros-patented-the-nemesis-system-but-isnt-using-it).
- **Dwarf Fortress.** Tarn Adams has given several GDC talks on world, myth and history generation (2016, 2017, 2020, 2025) — [PC Gamer](https://pcgamer.com/dwarf-fortress-creator-on-how-hes-42-towards-simulating-existence); [Game Developer](https://gamedeveloper.com/design/-i-dwarf-fortress-i-figuring-out-how-to-simulate-the-universe-one-step-at-a-time).
- Adams says dwarves are "allowed to embody bigger emotions... make bigger mistakes" — [PC Gamer](https://www.pcgamer.com/games/sim/dwarf-fortress-dwarves-are-more-human-than-human-creator-says-theyre-allowed-to-embody-bigger-emotions-theyre-allowed-to-make-bigger-mistakes-theyre-allowed-to-do-anything).
- Adams is openly hostile to generative AI — [PC Gamer](https://pcgamer.com/games/sim/dwarf-fortress-creator-is-so-tired-of-hearing-about-ai-press-a-button-and-it-writes-a-really-sh-tty-wrong-essay-about-something-and-they-still-take-your-job).
- The Steam release required optimisation work — [Game Developer](https://www.Gamasutra.Com/programming/how-tarn-adams-upgraded-and-optimized-dwarf-fortress-for-its-official-steam-release).

### Inferences
- Dead Reckoning's "information travels at ship speed" rule is closest in spirit to Dwarf Fortress's adventure-mode rumour system and Crusader Kings' secrets. No mainstream game seems to have made information latency the core, visible mechanic, which makes it a differentiator, but also a legibility risk (see the next section).
- The Nemesis lesson is to put memory where the player can see it. A few memorable named NPCs who reappear matter more than 20,000 accurate ledgers. Copy the general idea, not the patented specifics: the patent covers a hierarchy of nemesis characters that changes in response to player interactions. Get a legal read before shipping anything close to it.
- The lesson of Ultima Online and Radiant AI is to tune the simulation for player experience, not for realism. Add guard rails such as "no murder chains" and throttles on how many important NPCs can die. Expect players to exploit or wipe out any open ecology.

### Gaps
- I did not fetch primary sources this session for RimWorld (Tynan Sylvester's "story generator" framing, from his book *Designing Games*), Kenshi, Bannerlord's base campaign simulation, Crusader Kings III, X4 or Elite Dangerous background simulations, The Sims, Wildermyth, Caves of Qud or Daggerfall.
- The following points come from background knowledge and are unverified this session:
  - RimWorld markets itself as an AI storyteller that generates stories and is explicitly not a simulation for its own sake.
  - Caves of Qud generates sultan histories and village gossip, and Freehold Games has GDC/Roguelike Celebration talks on procedural history.
  - Wildermyth turns simulation outcomes into comic-panel story vignettes.
  - X4 simulates its whole economy, with every ship trading.
  - Daggerfall (1996) had a huge procedural world, but its rumours and NPCs were notoriously generic.
- Primary sources for these are needed before stating them as findings.

## The core design problem: deep simulation players never notice. How did games make it legible, and what failed?

### Takeaway
Simulation that players cannot see might as well not exist. Smoothing a simulation can even make it less noticeable, as Nesmith says of Radiant AI. The successful games surface causes through notifications, thought or mood readouts, legends and story framing, and they let some quirkiness show.

### Cited Findings
- Nesmith said Oblivion's quirky Radiant AI is what made it noticeable, while Skyrim's smoother version went largely unnoticed despite the investment — [FRVR](https://frvr.com/blog/news/elder-scrolls-designer-explains-that-radiant-ai-is-an-enormous-investment-for-bethesda-but-every-improvement-actually-makes-it-less-noticeable-to-players/).
- inZOI lets players read the thoughts of its AI characters, a deliberate legibility layer for ACE-driven behaviour — [TweakTown](https://www.tweaktown.com/news/104210/the-sims-like-inzoi-lets-you-read-thoughts-of-its-nvdia-ace-ai-characters/index.html).
- Even so, GamesRadar said the inZOI demo "kinda just looks like regular NPC AI." Invisible sophistication reads as ordinary scripting — [GamesRadar](https://gamesradar.com/games/simulation/the-sims-rival-inzoi-uses-special-nvidia-ai-tech-to-power-its-characters-but-this-kinda-just-looks-like-regular-npc-ai-to-me).
- The Bannerlord mod AI Influence turns conversations into news, rumours and political events that spread between NPCs and can trigger wars or peace. That makes conversation effects visible in the world — [Player2 blog](https://blog.player2.game/p/how-a-solo-modders-attempt-to-make); [smods catalogue](https://catalogue.smods.ru/archives/402946).

### Inferences
Recommendations for Dead Reckoning:
- Show the information front. Use a "word of your deeds has reached Port X" log, and have NPCs say how they heard ("A sloop from Tortuga brought the tale three days ago").
- Make NPCs explain why: "You sank my brother's ship" should cite the memory entry. Make sure some consequences reach the player as stories rather than only as stat changes.
- Concentrate visibility. Track every islander, but promote a small set of "notable" NPCs per island who recur and carry memory, Nemesis-style.

### Gaps
- I did not find a citable RimWorld, Wildermyth or Crusader Kings III developer quote on legibility this session.

## Performance and scope lessons from big NPC simulations

### Takeaway
I found no fresh primary source this session. The standard industry practice (background knowledge) is level-of-detail simulation: full agent simulation near the player, coarse statistical updates elsewhere, and on-demand "catch-up" simulation when the player arrives.

### Cited Findings
- Tarn Adams documented the optimisation and upgrade work needed for Dwarf Fortress's Steam release — [Game Developer](https://www.Gamasutra.Com/programming/how-tarn-adams-upgraded-and-optimized-dwarf-fortress-for-its-official-steam-release).
- Nesmith calls Radiant AI an "enormous" investment spanning several games — [FRVR](https://frvr.com/blog/news/elder-scrolls-designer-explains-that-radiant-ai-is-an-enormous-investment-for-bethesda-but-every-improvement-actually-makes-it-less-noticeable-to-players/). That is a scope warning for a solo developer.

### Inferences
- For 20,000 islanders, run three tiers:
  - Tier 0: island aggregates such as prices, mood and rumours present.
  - Tier 1: individual records updated in batches at low frequency.
  - Tier 2: full agents only at the player's current port.
- Information propagation is cheap if it is modelled as messages attached to ships, not per-NPC broadcasts. Each rumour is one object with a list of the islands that know it, and spreading it within an island can be probabilistic.
- Large late-game Dwarf Fortress worlds are known to slow down (background knowledge). Cap how much history accumulates by pruning or summarising old memories.

### Gaps
- No primary sources were fetched for Bannerlord, Kenshi or X4 off-screen simulation abstraction, or for Dwarf Fortress FPS-death data.

## LLM free-text NPC conversation in shipped or demoed games: reception, what works, what fails, local vs cloud, Steam rules

### Takeaway
Reception is split but real. Where Winds Meet (2025) showed millions of players will happily poke at chatbot NPCs, mostly for comedy and boundary-pushing. Suck Up! shows that a tight, single-goal frame works ("persuade the NPC to let you in"). Small local models (inZOI) disappoint on depth. Local models in mods bring latency and VRAM pain. Steam requires disclosure of player-facing generative AI.

### Cited Findings

**Where Winds Meet (NetEase, November 2025)**
- The game reached 2 million players in its first weekend, with a 190,000 concurrent peak on Steam — [GamesRadar](https://www.gamesradar.com/games/action-rpg/open-world-action-rpg-where-winds-meet-tops-2-million-players-in-its-first-weekend-with-a-concurrent-peak-of-190-000-on-steam-alone-as-it-rakes-in-very-positive-reviews).
- The AI chatbot NPCs "overshadowed the combat" in coverage — [PCGamesN](https://www.pcgamesn.com/where-winds-meet/reception-ai-chatbots).
- Players immediately pushed the NPCs into absurd and sexual scenarios, such as convincing a guard the player was pregnant with his child — [PC Gamer](https://www.pcgamer.com/games/rpg/wuxia-mmo-where-winds-meet-is-full-of-ai-chatbot-npcs-and-people-are-doing-all-the-standard-obscene-stuff-to-them-i-made-him-think-that-my-character-was-pregnant-with-his-child); [OpenCritic](https://opencritic.com/news/24174/where-winds-meet-players-are-now-flirting-with-ai-npcs-and-theyre-getting-some-raunchy-replies).
- Some outlets praised the feature: "unironically the game's best feature" — [Wccftech](https://wccftech.com/where-winds-meet-ai-chatbot-npcs-are-unironically-the-games-best-feature/); "working surprisingly well" — [GamePressure](https://www.gamepressure.com/newsroom/can-we-get-on-board-with-ai-in-games-where-winds-meet-proves-ther/zf8986).
- Others said the feature is acceptable only because it is limited and does not take over the narrative — [GamingBolt](https://gamingbolt.com/?p=632199).

**Suck Up! (Proxima, 2024)**
- The game is constrained: the LLM's key job is to decide whether to let the vampire in — [OpenAI community thread](https://community.openai.com/t/vampire-game-where-you-convince-llm-to-let-you-in/604295).
- It used purchased AI tokens to cover cloud API costs — [The Magic Rain](https://themagicrain.com/?p=42121).
- One listing shows a Steam "Mixed" rating from about 210 reviews — [Discord listing](https://discord.com/game/suck-up-1445976573827219578); [Steam page](https://store.steampowered.com/app/2726370/Suck_Up/).
- The game spread virally through YouTubers — [Naavik podcast](https://naavik.co/podcast/finding-success-with-ai-agents-and-content-creators/).
- Release dates conflict across sources. My background knowledge says it first launched on its own site in late 2024 and on Steam in 2025.

**inZOI with Nvidia ACE**
- Its "Smart Zoi" runs a 0.5B-parameter Mistral NeMo Minitron model on device — [Nvidia](https://www.nvidia.com/en-au/geforce/news/nvidia-ace-naraka-bladepoint-inzoi-launch-this-month/).
- The model takes about 1 GB of VRAM — [PC Gamer](https://www.pcgamer.com/hardware/graphics-cards/with-nvidia-ace-taking-up-1-gb-of-vram-in-inzoi-team-green-will-need-to-up-its-memory-game-if-ai-npcs-take-off-in-pc-gaming).
- GameStar wrote that the "idea and implementation diverge enormously," and many players cannot use the feature because of hardware gating — [GameStar](https://www.gamestar.de/artikel/inzoi-nvidia-ace-ki-meinung,3431176.html).
- PC Gamer warned that smaller models hallucinate more — [PC Gamer](https://www.pcgamer.com/games/life-sim/inzoi-is-creating-a-newfangled-life-sim-npc-that-can-grow-and-develop-its-own-personality-with-nvidias-ai-tech).

**Bannerlord mods**
- The AI Influence mod (by MFive, in beta) supports OpenRouter cloud models, a Player2 local server and Ollama local models. It ties dialogue to diplomacy, actions and rumours — [Player2 blog](https://blog.player2.game/p/how-a-solo-modders-attempt-to-make); [smods](https://catalogue.smods.ru/archives/402946).
- An earlier ChatGPT/Inworld Bannerlord mod drew attention, but players reported long load times — [GamePressure](https://www.gamepressure.com/newsroom/bannerlord-inworld-ai-mod-caladria-brings-npcs-to-life/zb52c1); [TechSpot](https://www.techspot.com/news/97572-mount-blade-ii-mod-uses-chatgpt-procedurally-generate.html).

**Skyrim Mantella**
- The mod gives NPCs memory, and the project's own pages say it runs on local or cloud models — [Nexus](https://www.nexusmods.com/skyrimspecialedition/mods/98631); [GitHub](https://github.com/art-from-the-machine/Mantella).
- Its docs warn that small models struggle with long-term conversation and memory summarising — [Mantella docs](https://art-from-the-machine.github.io/Mantella/).
- One user reported about 45-second replies from a local model on a modest PC running Skyrim VR — [Reddit r/skyrimvr](https://redlib.nohost.network/r/skyrimvr/comments/1f52sav/mantella_ai_npcs_easy_install_faster_responses/lmxrndr/?context=3).
- An academic thesis cites more than 200,000 Nexus downloads — [Leiden thesis](https://theses.liacs.nl/pdf/2024-2025-KroesBBrandon.pdf).
- A 2025 overhaul was covered by [PC Gamer](https://www.pcgamer.com/games/the-elder-scrolls/this-skyrim-mod-that-makes-npcs-ai-chatterboxes-just-got-a-massive-overhaul/).

**Steam AI disclosure policy**
- Valve first allowed most AI games in January 2024, with required disclosure covering pre-generated and live-generated content and guardrails against illegal output — [PC Gamer](https://www.pcgamer.com/valve-updates-its-steam-policy-on-ai-so-it-can-release-the-vast-majority-of-games-that-use-it).
- Around 16–17 January 2026, Valve rewrote the form. AI "efficiency tools" used behind the scenes are now exempt, while AI content players consume (art, text, audio, and in-game live generation) must still be disclosed — [PC Gamer](https://www.pcgamer.com/software/ai/steam-updates-ai-disclosure-form-to-specify-that-its-focused-on-ai-generated-content-that-is-consumed-by-players-not-efficiency-tools-used-behind-the-scenes/); [VGC](https://www.videogameschronicle.com/news/valve-has-significantly-rewritten-steams-rules-for-how-developers-much-disclose-ai-use); [Notebookcheck](https://www.notebookcheck.net/Steam-updates-AI-disclosure-form-requiring-developers-to-report-visible-and-in-game-AI-but-not-background-tools.1206103.0.html).
- Secondary trackers give conflicting adoption figures, so I am not reporting them.

**Industry caution**
- Todd Howard says Bethesda is "incredibly cautious" about AI and leans toward big-data or tooling uses — [PCGamesN](https://www.pcgamesn.com/ai/bethesda-todd-howard-interview-elder-scrolls-6-fallout-remasters).

### Inferences
**What works**
- A single clear goal per conversation: persuade, bargain, interrogate, recruit.
- The LLM outputs a structured intent (a JSON action plus a line of dialogue) that the simulation validates. AI Influence's link from dialogue to diplomacy is the model to follow.
- Prompts grounded in the NPC's actual memory and knowledge records. This is exactly where Dead Reckoning's "nobody knows what nobody told them" rule gives the LLM a strong context boundary.

**What fails**
- Open chit-chat with nothing at stake reads as bland.
- Long latency.
- Small local models losing coherence.
- Players jailbreaking for laughs. Plan for Where Winds Meet-style abuse: clamp outputs, never let the LLM directly change world state, and keep a fallback to scripted dialogue.

**Local models**
- A local model avoids Suck Up!'s per-token cost and the token-purchase backlash, and works offline.
- The costs are VRAM shared with rendering (about 1 GB for 0.5B in inZOI; a 3–8B model needs much more), hardware gating that shuts out part of the audience, and quality limits.
- Make chat optional, async-friendly (a "thinking" animation, short replies), and give it a scripted fallback.

**Disclosure**
- Live-generated dialogue counts as player-facing AI content on Steam. Disclose it and describe the guardrails.
- Some players and reviewers are hostile to AI on principle; Tarn Adams is one prominent voice. Being transparent and making chat a toggle helps. Clearly labelling which NPCs are AI was cited as a plus for Where Winds Meet.

### Gaps
- I did not research Vaudeville, 1001 Nights, Retail Mage, Inworld demos (for example Ubisoft's NEO NPC) or Nvidia ACE's Covert Protocol this session.
- I could not verify Suck Up! sales or revenue figures.
- I found no systematic latency benchmarks for local NPC models.
- I could not confirm whether Valve's AI moderation is enforced or voluntary; sources conflict.

## Concrete, actionable lessons for a small team (synthesis)

### Takeaway
Simulate broadly and cheaply, surface narrowly and loudly, and use the LLM as a voice for structured simulation state, never as the source of truth.

### Cited Findings
- These lessons build on the findings in the sections above: [FRVR/Nesmith](https://frvr.com/blog/news/elder-scrolls-designer-explains-that-radiant-ai-is-an-enormous-investment-for-bethesda-but-every-improvement-actually-makes-it-less-noticeable-to-players/), [Koster](https://www.raphkoster.com/?p=46439), [Player2/AI Influence](https://blog.player2.game/p/how-a-solo-modders-attempt-to-make), [PC Gamer on Steam policy](https://www.pcgamer.com/software/ai/steam-updates-ai-disclosure-form-to-specify-that-its-focused-on-ai-generated-content-that-is-consumed-by-players-not-efficiency-tools-used-behind-the-scenes/).

### Inferences
1. **Legibility first.** Every simulated consequence that touches the player needs a visible trace: a log line, an NPC line that names its source, or a ledger the player can inspect.
2. **Use a few named recurring NPCs.** Promote about 1–3% of islanders to "notables" with rich memory. Leave the rest as statistics.
3. **Model information as cargo.** Rumours ride ships, and that rule is both cheap to run and a strong design hook. Show "news fronts" on the map.
4. **Expect players to break it.** Ultima Online's ecology did not survive players. Add population floors, murder throttles and economy stabilisers.
5. **Keep the LLM in a box.**
   - It receives a compact fact sheet: the NPC's traits, the memories it holds about the player, and the rumours it knows.
   - It returns one intent from a fixed list plus a line of dialogue.
   - The game rules decide the outcome.
   - Cap reply length, stream tokens, and fall back to templated lines.
6. **Make chat optional and hardware-gated, with graceful degradation.** Budget VRAM explicitly and do not make progress depend on it.
7. **Disclose on Steam, and label AI NPCs in game.**
8. **Stop scope creep.** Radiant AI took Bethesda several games. Ship a vertical slice with one island cluster first.

### Gaps
- None of these inferences have been tested on Dead Reckoning itself. Validate them with prototypes.

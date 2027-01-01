# PROJECT SPECIFICATION & DEVELOPMENT BLUEPRINT

> **INSTRUCTION FOR AI ASSISTANTS:**
> Read this document carefully before generating code, suggesting architectures, or creating timelines.
>
> * **Section 1 & Section 2** contain **User-Confirmed Facts, Constraints, and Vision.** Do not alter, invent, or contradict these.
> * **Section 3** contains **AI-Generated Technical Suggestions** (explicitly *not* user-invented facts). Treat these strictly as starting proposals to discuss and adapt with the user.
> * **Sections 5–10** are **AI-Generated Expansions** (open questions, risks, predictions, suggestions). They are also *not* user facts. Open questions in Section 5 become facts only after the user answers them and the answer is recorded in Section 9 (Decision Log).

---

## 1. Developer Profile & Constraints (Confirmed Facts)

* **Schedule & Availability:** Part-time solo developer. The developer is currently in the 9th grade (Portugal) and must prioritize school studies over game development. Timelines, task sizes, and milestones must be realistic for limited weekly hours (e.g., weekends and school breaks).
* **Technical & Art Experience:**
  * **3D Modeling:** No current experience in 3D modeling.
  * **External Help:** The developer believes they *may* be able to get help with 3D modeling, however, all development plans and pipelines must strictly account for a **"zero help / solo-only" fallback scenario.**
* **Budget & Engine Licensing:**
  * **Engine Cost:** Must be $0 upfront / free to use.
  * **Engine Preference:** Undecided (the developer mentioned Unreal Engine as a possibility, open to recommendations).
* **Target Platforms & Release Order:**
  1. **PC (Windows)** — Primary launch target.
  2. **Consoles** — Post-launch expansion.
  3. **macOS** — Later post-launch expansion (after consoles).
  4. **Mobile** — Undecided; potentially 3 to 4 years after initial launch, if at all.
* **Primary AI Development Tool:** Claude (e.g., Claude Code / Claude Sonnet) will be used heavily to assist with coding, architecture, and system design.

---

## 2. Core Game Vision (Confirmed User Ideas)

* **Genre & World Inspiration:** A massive, story-enriching, visually engaging open-world simulation inspired by a One Piece-style universe.
* **Player Freedom:** Complete freedom to choose your own path (non-linear progression, multiple approaches to problems, and many meaningful choices and decisions).
* **Combat:** Complex, deep combat mechanics (supporting varied fighting styles, powers, and tactical approaches).
* **Autonomous AI NPCs:**
  * NPCs make real, independent choices over time.
  * NPCs remember past interactions and events, evolve over time, and can dynamically help (or oppose) the player based on their own decisions and world events.
* **Visual Target:** Visually rich and appealing, though not requiring hyper-realistic, AAA-budget graphics (explicitly does *not* need to look like GTA VI).
* **Multiplayer Plan:** Launch as single-player first, with multiplayer added at a later stage.

---

## 3. Technical & Development Suggestions (AI Proposals — Not User Facts)

*The following subsections are purely technical recommendations designed to achieve the vision in Section 2 while respecting the constraints in Section 1. Nothing in Section 3 was stated by the user as a requirement.*

### A. Suggested Engine Selection (Free / $0 Upfront)

* **Primary Suggestion — Godot Engine (4.x with C# or GDScript):**
  * *Why it fits:* 100% free and open-source (MIT license, zero royalties ever). Lightweight enough to run smoothly on mid-range PCs/laptops without heavy hardware demands. Uses clean, human-readable text files (`.gd`, `.cs`, `.tscn`) that Claude Code can read, write, refactor, and debug directly without friction. Supports PC, macOS, mobile, and consoles (via third-party porting tools/publishers like W4 Games).
* **Alternative Suggestion — Unreal Engine 5:**
  * *Why it fits:* Free to use until the game earns $1 million USD gross revenue (5% royalty after). Includes built-in multiplayer replication, ocean/water plugins, and high-end visual rendering out of the box.
  * *Trade-offs for a Solo Student:* High hardware requirements (heavy disk space and RAM/GPU usage), steeper C++ compile times, and binary asset files (`.uasset` / Blueprints) that AI coding tools cannot easily inspect or edit directly via text.

### B. Suggested Visual & 3D Art Strategy (Assuming "Zero Help" Fallback)

To achieve a visually rich look without 3D modeling experience or external artists:

* **Art Direction:** Stylized 3D (cel-shaded/toon shaders, anime-inspired, or stylized hand-painted/low-poly). Stylized lighting, water shaders, and atmosphere create strong visual identity without needing realistic textures or complex sculpting.
* **Asset Pipeline (Solo / No Modeling Experience):**
  * **Modular Environment & Prop Packs:** Source free or low-cost stylized 3D packs (islands, ships, pirate/navy towns, rocks, trees) from repositories like Quaternius, Kenney, Sketchfab (CC-BY), or engine asset stores.
  * **Characters:** Use VRoid Studio (free) to create customizable anime/stylized 3D human characters and NPCs without manual 3D modeling, or use modular stylized character packs.
  * **Animations:** Use Mixamo (free) and pre-made combat animation packs rather than animating by hand from scratch.

### C. Suggested Architecture for "Real Choice" AI NPCs, Factions & Internet Usage

To prevent expensive server costs, avoid forcing players to have an active internet connection for basic single-player gameplay, and keep performance fast, a **Hybrid Simulation Architecture** is proposed:

1. **Core World & Faction Simulation (100% Offline / Local — No Internet Required):**
   * **Utility AI / GOAP (Goal-Oriented Action Planning):** Every major NPC has personality traits, stats, needs, long-term goals (e.g., hunt bounties, seek rare powers, protect a town, build a crew, trade goods), and a structured **Memory Log** of past events and player interactions.
   * **Background World Tick System:** Even when the player is on a different island, unloaded NPCs and factions continue simulating simplified actions on a timer—forming alliances, raiding territories, gaining/losing strength, raising bounties, and traveling between islands.
   * **Why Offline Core Matters:** The simulation runs locally on the player's PC at zero cost, never breaks if the internet drops, and ensures deterministic, bug-free gameplay logic.
2. **Optional LLM Integration (For Dynamic Dialogue & Roleplay Only):**
   * **Local Small Language Models (SLMs) or Optional Cloud APIs (BYOK — Bring Your Own Key):** An LLM can be integrated strictly as a "dialogue generator" that reads an NPC's structured Memory Log, faction allegiance, and current mood to generate natural, unscripted conversations.
   * **Safety Guardrail:** The LLM should *not* directly control game mechanics, combat, or quest flags. All actual NPC decisions and world changes remain governed by the deterministic Utility AI / Faction rules so AI hallucinations cannot break quests or soft-lock the story.

### D. Suggested Multiplayer Strategy ("Single-Player First, Multiplayer Later")

Adding multiplayer after building a complex single-player simulation typically requires rewriting most of the codebase. To avoid that:

* **Architectural Rule from Day 1:** Structure the code using a **Client-Server / Authoritative State** pattern from the very beginning. During single-player mode, the player's PC simply runs both the local server and the client seamlessly in the background.
* **Data Separation:** Keep all simulation math, combat hit detection, inventory, NPC memories, and world state isolated from UI, camera, and visual effects. When multiplayer is added post-launch, the core simulation logic will already be network-ready.

### E. Suggested Phased Roadmap (Scaled for a 9th-Grade Student's Schedule)

Rather than trying to build a massive world all at once, development is broken into small, self-contained milestones suited for part-time student hours:

* **Phase 0: Setup & Foundations (1–2 Months)**
  * Finalize engine choice (Godot or Unreal), initialize a Git / GitHub repository for free version control and backups, and connect Claude Code.
  * Set up basic third-person character movement, camera controls, and a clean project folder structure.
* **Phase 1: The "Vertical Slice" Prototype (4–6 Months)**
  * *Strict Micro-Scope:* 1 small starter island, 1 small sail boat, 1 core melee fighting style + 1 special ability system, and 3–5 autonomous AI NPCs.
  * *Goal:* Prove that sailing, combat feel, and NPC memory/choice reactions are fun on a tiny scale before expanding.
* **Phase 2: Core Simulation & Faction Loop (6–9 Months)**
  * Expand to 3–4 islands and establish rival factions (e.g., pirate crews, naval/world authorities, merchants, revolutionaries).
  * Build dynamic bounty/reputation systems, NPC crew recruitment (allied NPCs boarding your ship and fighting alongside you), and branching quest outcomes.
* **Phase 3: Content & Story Expansion (12+ Months)**
  * Build data-driven templates (JSON / engine Resource files) for islands, abilities, items, and story arcs so Claude Code can help scale content modularly without breaking core code.
  * Gradually add major story arcs, boss encounters, and deeper multi-approach quests.
* **Phase 4: PC Launch & Long-Term Expansion (Post-Release)**
  * Polish, optimize, and launch single-player on PC (Steam / Itch.io).
  * **Post-Launch Step 1:** Implement online co-op / multiplayer using the Day-1 server-authoritative architecture.
  * **Post-Launch Step 2:** Port to Consoles, followed later by macOS.
  * **Post-Launch Step 3 (3–4+ Years Post-Launch):** Evaluate mobile hardware feasibility and UI adaptation if demand justifies it.

---

## 4. Guidelines for AI Assistants Working on This Project

1. **Respect Part-Time Pace:** Keep tasks modular, well-documented, and easy to pause and resume between school weeks.
2. **Prioritize Maintainability:** Always write clean, modular, decoupled code with clear comments so the developer can understand and maintain every system.
3. **Assume Solo Art Constraints:** Never propose workflows that require custom AAA 3D modeling or motion-capture animation unless the user explicitly states they have acquired dedicated 3D art help.
4. **Enforce Data-Driven Design:** Store abilities, NPC traits, dialogue trees, faction stats, and quests in external data files (e.g., JSON, CSV, or engine Resource files) rather than hardcoding them into scripts.

---

# AI-GENERATED EXPANSION (Sections 5–10)

> **Status of everything below:** proposals, questions, and forecasts written by an AI assistant. None of it is a user-confirmed fact. When the user answers a question, record the answer in **Section 9 (Decision Log)** and only then treat it as settled.

---

## 5. Open Questions for the Developer

These are the questions whose answers most change the plan. Each has a **suggested default** the AI will assume until told otherwise (so work is never blocked), and a note on **why it matters**.

### 5.1 Time & Life Constraints

| # | Question | Why it matters | Suggested default until answered |
|---|----------|----------------|----------------------------------|
| Q1 | Roughly how many hours per week can you realistically spend on the game during school weeks? During holidays/summer? | Every timeline in this document scales linearly with this number. | 6–8 h/week in school weeks; 20–30 h/week in long breaks. |
| Q2 | Do you want a fixed "no game dev" rule during exam periods? | Protects grades and avoids burnout/guilt. | Yes — pause fully ~2 weeks before major tests/exams. |
| Q3 | What do you plan to do after 12th grade (university, work, full-time on the game)? | Determines whether the game is a long hobby, a portfolio piece, or a future business. | Treat as a long-term hobby + portfolio project; no financial dependence on it. |
| Q4 | Is a parent/guardian aware of and supportive of the project? | Needed for publishing (see Q16–Q17): minors generally cannot sign store/payment agreements alone. | Assume a guardian will co-sign any legal/financial step. |

### 5.2 Skills & Hardware

| # | Question | Why it matters | Suggested default |
|---|----------|----------------|-------------------|
| Q5 | What programming experience do you have (none / Scratch / Python / C# / GDScript / other)? | Decides GDScript vs C# and how much Claude must explain vs. just write. | Beginner — prefer GDScript, with Claude explaining each new concept. |
| Q6 | What computer do you have (CPU, RAM, GPU, free disk space)? Is it Windows or Mac? | Decides if Unreal is even viable; affects build/test speed. | Assume a mid-range laptop → Godot. |
| Q7 | Have you ever finished a small game (even a tiny one)? | Finishing experience is the best predictor of finishing a big project. | Assume no → insert Phase 0.5 (below). |
| Q8 | Are you comfortable with a slow, steady "learn while building" approach, or do you want Claude to write most code while you direct? | Changes how Claude should document and explain. | Hybrid: Claude writes, then explains every new system in plain language. |

### 5.3 Design Vision

| # | Question | Why it matters | Suggested default |
|---|----------|----------------|-------------------|
| Q9 | What is the **one-sentence pitch** of the game, in your words? | Everything else is judged against it; stops scope creep. | *To be written by the developer* — see §7.1 template. |
| Q10 | What is the **core fantasy**: being a pirate captain, an explorer, a fighter, a ruler, a rebel? | Decides which system gets the most polish (sailing vs. combat vs. politics). | Captain + fighter hybrid. |
| Q11 | Which gets priority when time runs short: **combat depth**, **NPC/world simulation**, **sailing & exploration**, or **story**? | You cannot max all four as a solo part-time dev. Ranking = survival strategy. | 1) NPC/world simulation, 2) sailing/exploration, 3) combat, 4) story. |
| Q12 | How long should one full playthrough be (10 h, 30 h, 100 h+)? | "Massive" is not measurable. A number is. | 15–25 h for v1.0, expandable via updates. |
| Q13 | What does "powers" mean here — Devil-Fruit-like unique abilities, martial-arts styles, magic, or all three? | Defines the ability data model and balance workload. | A small set of original power "schools" (e.g., 5–6) rather than hundreds of unique powers. |
| Q14 | Do you want a **fixed story with a beginning and end**, or a **sandbox with emergent stories**? | Fixed stories need writing/cutscenes (costly); emergent stories need strong simulation (your stated strength). | Emergent-first, with a light authored main arc. |
| Q15 | What are 3 existing games that feel closest to what you want (and one thing you'd change in each)? | Concrete references beat adjectives. | None assumed — ask. |

### 5.4 Legal, Publishing & Money

| # | Question | Why it matters | Suggested default |
|---|----------|----------------|-------------------|
| Q16 | Will the game ever be **sold**? Or free/portfolio only? | Selling brings tax, store, age and contract rules. | Decide later; build as if it could be sold. |
| Q17 | Who will own the store accounts and receive payments (you, a parent/guardian, a company)? | Minors usually need a guardian for Steam/itch.io payouts and tax forms. | Guardian-owned account when the time comes. |
| Q18 | How "One Piece-like" is acceptable? | One Piece is trademarked/copyrighted. "Inspired by" the *genre* (pirates, seas, crews, bounties, fruit-like powers) is fine; names, characters, logos, ship designs, and direct copies are **not**. | Original world, names, factions, and powers; only the *feel* is borrowed. |
| Q19 | Are you OK with only using assets with licenses that allow **commercial** use (CC0, CC-BY with credit)? | Avoids having to delete assets or get a takedown after launch. | Yes — track every asset in a license ledger (§6.6). |
| Q20 | Is $0 a **hard** limit forever, or "$0 until the vertical slice proves it works"? | A few small purchases (an asset pack, a domain, Steam's one-time fee) can save months. | $0 until Phase 2; revisit with a guardian. |

### 5.5 Technical Preferences

| # | Question | Why it matters | Suggested default |
|---|----------|----------------|-------------------|
| Q21 | Do you want the game to run on low-end PCs (integrated graphics)? | Sets the visual/performance budget from day one. | Target: 1080p/30–60 fps on a 5–7-year-old mid-range PC. |
| Q22 | Is **optional LLM dialogue** a launch feature or a "someday" feature? | LLM dialogue adds cost, privacy, moderation and safety concerns (see §6.4). | "Someday" — design hooks for it but ship without it. |
| Q23 | Should the game support **mods** eventually? | Data-driven design makes this cheap *if planned early*. | Yes, as a bonus of data-driven content. |
| Q24 | What languages should the game support? (Portuguese and English at least?) | Localization is much cheaper if all text lives in tables from day one. | English + Portuguese (PT-PT); all text in translation tables. |
| Q25 | Do you want controller support from day one? | Console ports need it; retrofitting input later is painful. | Yes — design all input around actions, not keys. |

---

## 6. AI Suggestions & Recommendations (Beyond Section 3)

### 6.1 Add a "Phase 0.5": Finish a Tiny Game First

*Rationale:* Most failed ambitious projects fail from inexperience with *finishing*, not from lack of ideas.

* Build 1–2 throwaway games in **2–4 weeks each** (e.g., a 2D/3D "sail between islands and collect things" toy; a small arena fighter).
* Goal is **learning the engine's workflow**, not making something good. Delete or archive them afterward.
* Success criterion: you can build, export, and share a `.exe` with a friend.

### 6.2 Scope Control Tools

* **The "Fun Test" gate:** each phase ends with a short playtest (you + 1–2 friends/family). If it isn't fun at the small scale, *do not expand* — fix first.
* **Feature budget:** at any time, no more than **one** major system "in progress." Others are on the backlog.
* **"Cut list":** keep a ranked list of features you will drop *first* if time runs out (see §8.3).
* **"Not now" file:** every new idea goes into `IDEAS.md` instead of the current sprint. Review once a month.
* **Rule of thirds:** plan for ⅓ building new features, ⅓ fixing/polishing, ⅓ learning/refactoring. Solo devs who skip polish never ship.

### 6.3 Working Effectively with Claude

* Keep a root-level `CLAUDE.md` (project memory) containing: engine/version, folder layout, naming conventions, current phase, and a link to this spec.
* Work in **small, testable steps** (one system, one commit). Ask Claude to explain *why*, not just *what*.
* Use **automated tests** for the deterministic simulation core (NPC decisions, faction math, memory) — Claude is very good at writing these, and they stop regressions as the game grows.
* Add a **debug overlay** early: NPC state, goals, memory entries, faction relations. Emergent simulation is nearly impossible to tune without seeing inside it.
* Keep Claude sessions focused: "Implement NPC memory log per spec §6.5" works better than "make the AI better."
* **Always review what Claude writes before accepting it** — you are the developer, Claude is the assistant. If you don't understand a piece, ask for it to be simplified.

### 6.4 NPC Simulation: Concrete Starting Design

A proposed minimum model, deliberately small, to be tuned in the vertical slice:

* **NPC data (per character):** id, name, faction, personality traits (e.g., 5 sliders 0–1: bravery, greed, loyalty, curiosity, aggression), needs (food, money, safety, glory), current goal, relationships (map of NPC/faction → value −100…100), and a memory list.
* **Memory entry:** `{ event_type, actor, target, location, day, emotional_weight, decay_rate }`. Old low-weight memories fade; high-weight ones (betrayal, rescue) persist.
* **Decision loop:** every N in-game minutes, the NPC scores available actions with **Utility AI** (needs × traits × relationships × opportunities) and picks one (with a bit of randomness for variety).
* **Faction layer:** each faction has resources, goals, and diplomacy values; periodically it "decides" to raid, trade, ally, or hunt bounties. Faction decisions create **world events** that NPCs react to.
* **Simulation levels of detail (LOD):** full simulation near the player; simplified "abstract" simulation (just numbers) far away; no simulation for trivial NPCs. This keeps performance good and makes the "massive world" feasible.
* **Determinism & saves:** use a seeded random number generator and store the seed + state in save files; this makes bugs reproducible and enables later multiplayer.
* **Player-visible feedback:** NPCs must *show* that they remember (dialogue lines, behavior changes, bounty posters, rumors). A hidden simulation that players can't perceive is wasted effort — "readability over realism."

### 6.5 LLM Dialogue — Cautions (If Ever Added)

* **Cost & availability:** cloud APIs cost money per use and need internet. BYOK shifts cost to the player but adds friction; a local SLM adds download size (hundreds of MB to several GB) and needs decent hardware.
* **Safety & age rating:** unscripted text can produce inappropriate content. This can affect store age ratings. Needs content filters and a "disable LLM dialogue" toggle.
* **Consistency:** LLM text can contradict game facts. Always feed it **structured facts** and keep a fallback of hand-written/template lines.
* **Console certification:** platform holders may restrict or require review of runtime-generated text.
* **Recommendation:** build a **template-based dialogue system** first (fill-in-the-blank lines driven by memories/traits). It already gives 80% of the "NPC remembers me" feeling and is free, fast, and safe. LLM becomes an optional "premium" layer later.

### 6.6 Asset & License Management

* Keep an `ASSETS.md` ledger: file name, source URL, author, license, date downloaded, whether attribution is required.
* Prefer **CC0** (no credit needed) > **CC-BY** (credit needed) > anything else (check carefully). Avoid "non-commercial" (CC-NC) assets if you might ever sell the game.
* Keep a consistent style: mixing many unrelated asset packs makes a game look messy. Use a **unifying layer** — same toon shader, same color palette/LUT, same lighting — to tie it together.
* For AI-generated assets (images, textures, music): check the license/terms of each tool and platform rules (Steam requires disclosure of AI-generated content). Treat as "use with care."
* Music/SFX: free sources include OpenGameArt, Kenney audio packs, and Freesound (check each license).

### 6.7 Technical Architecture Details (Expanding §3.C–D)

* **Separate the project into layers:**
  1. `sim/` — pure game logic, no engine nodes (world state, NPCs, factions, combat math). Testable without opening the game.
  2. `net/` (later) — replication, command/event messages.
  3. `view/` — scenes, models, animation, VFX, UI.
  4. `data/` — JSON/CSV/Resources: abilities, items, factions, NPC templates, dialogue, quests.
* **Commands & events:** the player (and AI) issue **commands** ("move", "attack", "use ability"); the simulation outputs **events** ("damage dealt", "NPC died"). The view only listens to events. This is the key trick that makes both save/load and multiplayer easier.
* **Honest caveat:** "server-authoritative from day one" has a real cost: more up-front complexity, slower early progress, and harder debugging for a beginner. A middle path: keep the **separation** (sim vs. view, commands vs. events) from day one — which is cheap — but postpone *actual networking code* until after launch. This delivers most of the benefit with far less initial burden.
* **Large world strategies:** instead of one giant seamless map, use **separate island scenes** connected by an ocean "overworld" (sailing between loading zones). This is how many open-sea games stay performant and is far more achievable solo. Water can be a single large stylized plane with shader waves.
* **Save system:** save only the *simulation state* (data), not scene nodes. Version your save format from the first day (`save_version: 1`) and write migrations.
* **Version control:** commit often with clear messages; tag a version at the end of each phase; keep large binary assets in Git LFS or a separate backup (cloud drive + external disk). **3-2-1 backups** (3 copies, 2 media, 1 offsite).
* **Performance budgets:** decide early (e.g., max NPCs fully simulated near player = 30; max drawn characters = 50; max draw calls; target frame time). Profile every month.

### 6.8 Combat Design Suggestions

* "Complex and deep" is best achieved by **few rules that interact richly**, not many separate moves. Example axes: stamina, stance/guard break, elemental or "power school" counters, positioning/terrain, and crew synergy.
* Start with **one weapon/fighting style, 4–6 moves, 1 dodge, 1 block** and make them feel great (hit-stop, camera shake, sound, animation canceling) before adding more.
* **Animation is the bottleneck.** Using Mixamo/pack animations constrains moves to what exists. Design combat around available animations, and use **procedural effects** (VFX, shaders, screen shake, slow-mo) to make limited animation feel powerful.
* Data-drive abilities: each ability = a data row (cost, cooldown, damage type, range, tags, effect list). New powers should require **zero new code** in most cases.
* **Enemy AI** reuses the NPC Utility AI — one system, many uses.

### 6.9 Naming, Tone & World (Legally Safe Inspiration)

* Create an **original** world bible early: a world map (sea regions), 4–6 factions with distinct goals, 3–5 "power schools," a currency, a few historical events. Even 3–5 pages is enough to keep tone consistent.
* Borrow *structures* (crews, bounties, grand voyage, rival powers, mysterious treasure), not *specifics* (names, characters, designs, trademarks).
* Write a short **tone guide**: adventure-comedy, emotional highs, big-hearted heroes, memorable silly-but-serious villains, etc. This helps both you and Claude produce consistent text.

### 6.10 Health & Sustainability (Important for a Student)

* Set a **weekly cap** (and stick to it). A project that takes 6 years can't survive burnout in year 1.
* Make each session end in a **"resumable state"**: write a 3-line note in `NEXT.md` — what you did, what's broken, what to do next.
* Celebrate small wins: screenshot or short video at the end of each milestone (also useful for marketing later).
* Share progress publicly *only* if it motivates you — and with guardian awareness; avoid sharing personal info online.

---

## 7. Templates to Fill In (Helps Claude Help You)

### 7.1 One-Sentence Pitch (developer to write)

> "A ______ game where you ______ in a world where ______, and the thing that makes it special is ______."

### 7.2 Design Pillars (pick 3–4; every feature must serve at least one)

1. ______ (e.g., "The world lives without you.")
2. ______ (e.g., "Every choice has a consequence someone remembers.")
3. ______ (e.g., "Sailing feels like freedom.")
4. ______ (e.g., "Fights are readable, flashy, and tactical.")

### 7.3 Definition of Done (per feature)

- [ ] Works in the game (not just in a test scene)
- [ ] Data-driven (no hardcoded values that should be data)
- [ ] Has a debug view or log
- [ ] Has at least a basic automated test (for sim logic)
- [ ] Documented in 3–5 lines in `docs/`
- [ ] Committed with a clear message and tagged if milestone

### 7.4 Suggested Initial Folder Structure

```
project-root/
├── CLAUDE.md            # AI context: engine, conventions, current phase, link to this spec
├── PROJECT_SPEC.md      # this file
├── ASSETS.md            # asset license ledger
├── IDEAS.md             # "not now" backlog
├── NEXT.md              # 3-line resume note
├── docs/                # short design docs per system
├── data/                # JSON/CSV/Resources (abilities, factions, npcs, dialogue, quests)
├── src/
│   ├── sim/             # pure logic (testable)
│   ├── view/            # scenes, UI, VFX, animation glue
│   └── net/             # (later) networking
├── assets/              # models, textures, audio (with license metadata)
└── tests/               # automated tests for sim/
```

---

## 8. Predictions, Risks & Forecasts

*Honest estimates, not promises. They assume the Section 1 constraints: part-time, school first, solo-art fallback, Claude-assisted coding.*

### 8.1 Effort Estimates (Rough)

Assumptions: ~7 h/week in school weeks (~38 weeks), ~25 h/week in ~8 break weeks/year → **≈ 450–500 hours per year** of game development, if consistently kept. Claude assistance speeds up code but not art, design decisions, testing or debugging-by-playing.

| Phase | Suggested duration (§3.E) | Hours needed (estimate) | **Realistic duration at ~450 h/yr** | Confidence |
|-------|---------------------------|-------------------------|--------------------------------------|------------|
| Phase 0: Setup & Foundations | 1–2 months | 40–80 h | 1–2 months | High |
| Phase 0.5: Tiny practice games (new, §6.1) | — | 60–120 h | 2–4 months | High |
| Phase 1: Vertical Slice | 4–6 months | 250–450 h | **8–12 months** | Medium |
| Phase 2: Simulation & Faction Loop | 6–9 months | 450–800 h | **12–20 months** | Low–Medium |
| Phase 3: Content & Story | 12+ months | 1,000–2,000 h | **2.5–4+ years** | Low |
| Phase 4: Polish & PC Launch | — | 400–800 h | **1–2 years** | Low |
| **Total to a v1.0 PC launch** | ~2.5–3 years (implied by §3.E) | **~2,200–4,300 h** | **≈ 5–9 years** | **Low** |

**Prediction:** the §3.E timelines are best-case. Expect them to stretch about **1.5–2×**. This is normal: even experienced solo developers commonly underestimate by 2–3×. Using "2× + buffer" as a planning rule is wise.

### 8.2 Calendar Forecast (Illustrative; Starting Early 2027, Age ≈ 14–15)

* **2027:** Engine learning, Phase 0 and 0.5, start of Phase 1 (school is a lighter load in 9th–10th grade).
* **2028:** Complete Phase 1 vertical slice; first small public demo/playtest.
* **2028–2029 (11th–12th grade):** *Expected slowdown* — national exams and university-access results matter most. Plan for **reduced hours (~3–5 h/week)** or near-pause in the final exam months.
* **2029–2031 (university or equivalent years):** Phase 2 and early Phase 3 with unpredictable but often more flexible schedule.
* **2031–2034:** Content expansion, polish, and a **realistic v1.0 launch window of roughly 2032–2035**.
* **Console/macOS ports:** post-launch, 6–18 months each, mostly a function of platform certification and QA, not of code.
* **Mobile:** matches your own "3–4 years post-launch, if at all" — I'd predict **"probably not"** unless the game is a clear success and the UI can be redesigned.

### 8.3 What Will Probably Be Cut or Reduced (Predicted "Cut List")

In rough order of what to drop first if time runs short:

1. Optional LLM dialogue (use template dialogue instead).
2. Online multiplayer (move to "post-launch only," as already planned).
3. Number of islands (quality > quantity; 6–10 handmade islands beat 40 empty ones).
4. Number of distinct power schools (3–4 deep ones beat 10 shallow ones).
5. Fully custom character models/animations (stay with VRoid/Mixamo/packs).
6. Authored main story length (lean on emergent systems).
7. Console ports (launch PC only, evaluate demand later).

### 8.4 Top Risks (and Mitigations)

| Risk | Likelihood | Impact | Mitigation |
|------|------------|--------|------------|
| **Scope creep / "massive open world" ambition outgrows part-time capacity** | Very high | Project never ships | Vertical slice gate, feature budget, cut list, "Not now" file |
| **Burnout / school conflict** | High | Project abandoned or grades suffer | Weekly cap, exam pauses, resumable notes, school always first |
| **Art inconsistency & asset overload** (zero-modeling constraint) | High | Game looks messy/amateur | Single art style rules, unifying shaders, limit asset sources |
| **Simulation complexity bugs** (NPCs behaving strangely, performance collapse) | High | Hard-to-debug, unfun | Deterministic sim, debug overlay, automated tests, LOD |
| **Combat feels floaty/cheap with limited animations** | Medium–High | Core loop disappoints | Prototype combat feel early; juice (hit-stop, VFX, sound) |
| **Premature architecture** (over-engineering for multiplayer before gameplay exists) | Medium | Slow progress, frustration | Use the "separation now, networking later" middle path (§6.7) |
| **Legal/IP issues** (too close to One Piece; asset licenses) | Medium | Takedown/cancelation | Original IP, asset ledger, consult guardian before selling |
| **Engine/AI-tool churn** (versions change, Claude behaviour changes) | Medium | Rework | Pin engine version per phase; keep code readable and documented |
| **Lost work** (disk failure, corrupted repo) | Low–Medium | Catastrophic | Git + GitHub + 3-2-1 backups from day one |
| **Platform/age/legal limits for a minor publisher** | Medium | Blocks release | Involve a guardian early; plan for guardian-owned accounts |
| **Console ports harder than expected** (Godot console support relies on third parties) | Medium | Delays/limits | Verify current console-porting options before committing; treat as optional |
| **No audience / marketing blind spot** | High (common) | Launches to silence | Build a small community early (devlogs, demo); wishlist campaign on Steam |

### 8.5 Engine Re-evaluation Triggers

Revisit the engine choice (Godot vs. Unreal) **only** at a defined checkpoint (end of Phase 0.5), or if:

* Godot's 3D performance clearly can't hit your target on your hardware, **or**
* Your hardware turns out to be strong and you gain stable art help that benefits from Unreal's pipeline, **or**
* A required feature (e.g., large-scale ocean rendering) can't be achieved with a reasonable effort.

Otherwise, **do not switch engines mid-project** — it's one of the most common ways solo projects die.

### 8.6 Technology Predictions (Next 3–6 Years)

*Speculative; verify before relying on any.*

* AI coding assistants will keep getting better — **likely** more of the coding burden shifts to Claude over time; your **design judgment, taste, and testing** become the scarce skills.
* AI-assisted art/animation tools will improve, but **legal clarity, store policies, and style consistency** may lag. Don't depend on them for the critical path.
* Small local language models will get better and smaller — making the optional offline LLM dialogue **more feasible later** than now. This supports postponing it.
* Godot's 3D and console support is likely to keep improving, but **verify the current state** before the console phase.

---

## 9. Decision Log (Fill In as Questions Are Answered)

| Date | Question # | Decision / Answer | Decided by | Notes |
|------|-----------|-------------------|------------|-------|
| 2026-12-29 | — | Hair and clothes remade close up: strands, locks, soft edges; wearing folds, cloth thickness, patterns at true size. | Developer (asked), Claude (how) | 0.23.0-alpha |
| 2026-12-28 | — | UI pass: bigger text in menus and chart, carved art rendered at 2x, 4K title backdrop, one loading bar with real progress. | Developer (asked), Claude (how) | 0.22.0-alpha |
| 2026-12-16 | — | Overhaul passes (AI talk, art, menus, trade, quests, animation, sea combat): AI replies stream; anti-aliasing SMAA by default; cargo trading + trade contracts + quest chains; shot types (round, chain, grape); no character-model download (current free CC0 packs are the best found). | Developer (asked), Claude (how) | docs/reports/2026-12-16_overhaul.md, docs/reports/2026-12-16_review_vs_games.md |
| 2026-12-13 | — | New work must not lower performance, the AI's above all. | Developer | AI prompt cache capped at 2 GB RAM; model, context and speed settings unchanged. |
| 2026-12-12 | — | Real water: a simulated surface near the player (~57 m each way at High), wave maths beyond; swimmers ride the swell in every sea; ship hull boxes stay level (the deck you walk on rides the waves). Water quality setting, "whatever it costs". | Developer (scope, range, cost); Claude (method) | The hull box staying level keeps docking and boarding safe; say if hulls should tilt physically. |
| 2026-12-12 | — | Physics engine: Jolt (Godot 4.6's built-in, was the older Godot physics by default). Same rules and numbers, ~8x cheaper collision moves; the biggest town went from 11 fps to ~90. Quality kept: nothing turned down. | Developer ("optimize without reducing quality"); Claude (engine choice) |
| 2026-12-08 | — | Marines attack for ANY bounty they know of (was 200,000 for ships); brave townsfolk attack a known killer. | Developer | |
| 2026-12-08 | — | The Marine HQ and fortresses are on the chart from the start (public knowledge); bases and shipyards still only once seen. | Claude, proposed | Say if they should be hidden until found. |
| 2026-12-07 | — | Performance pass 3: 3D drawn at normal size on Retina screens ("auto"), shorter shadows, small things drawn less far, far people frozen from 90 m. | Developer asked for drastically better performance; details Claude's | Looks slightly softer on the Mac; Settings > Graphics > 3D resolution 100% brings it back. |
| 2026-11-29 | — | Engine **not** yet chosen. Godot proposed (see §3.A); Unreal available as alternative. | — | Re-evaluate at end of Phase 0.5 (§8.5). |
| 2026-11-29 | — | Godot 4.6 (GDScript) is the working engine; developer installed it and proceeded. | Developer (implicit) | Re-evaluate at end of Phase 0.5. |
| 2026-11-29 | — | Workflow: Claude builds all scenes/code; developer only reviews. Memory lives in the .md files. Pushes via GitHub Desktop. | Developer | Recorded in CLAUDE.md. |
| 2026-11-29 | — | Milestone plan lives in `ROADMAP.md`; every milestone must pass tests incl. physics checks. "Always check the physics." | Developer | Recorded in CLAUDE.md + ROADMAP.md. |
| 2026-11-29 | Q22 | **Local LLM talk is in now (v0)**, optional (`data/llm/config.json` "enabled"). Developer asked for "something really light that has orders, an input window to really talk to NPCs, comes in the repo". | Developer | Model chosen by bake-off on the 2017 MacBook (see ROADMAP M0.5.7). Guardrail from §2 kept: the LLM only *picks* one of a character's allowed events; the game owns the numbers and the Utility AI still decides. |
| 2026-11-29 | — | **Performance targets:** the Mac is for development only. Good performance on the **median Steam PC**; must still run on a **low-end gaming PC** ("one that plays Fortnite must play ours"); AI must not lock anyone out. | Developer | AI scales by tier (2B on median+, 0.8B on low-end, off switch); AI only runs while the world is paused in a conversation. |
| 2026-11-30 | — | **The game is an open-world, seed-generated sandbox.** The hand-made islands become templates/pieces; a world seed places islands, towns, people (random names) and factions. Same seed = same world. | Developer | Plan: ROADMAP "Phase 1.5". Keep hand-made pieces stitched by the seed so worlds don't feel samey. |
| 2026-11-30 | — | **Death is real:** dying loads your last save. Needs autosave (sleep, docking, every few minutes) so a death never costs much. | Developer | Phase 1.5 S1. |
| 2026-11-30 | — | Currency, characters who start talking to you, rough characters who chase/grab/knock you down, friends, a friendly-fight (spar) mode. Game title: to choose (not "Sea of Thieves"-like copies). | Developer | Phase 1.5 S2–S6; title pending. |
| 2026-11-30 | — | **Island size updated: about HALF of One Piece's islands** (developer, later the same day), in many different sizes. Earlier note for reference: | Developer | M2.1 builds 0.5-2.4 km islands. |
| 2026-11-30 | — | **Island size: as big as One Piece's, or 3/4 of that** (kilometres across). Today's islands are tens of metres; reaching that needs terrain + streaming (ROADMAP M2.1), not bigger cylinders. | Developer | M2.1. |
| 2026-11-30 | — | **Translations later:** no Portuguese (or other language) text while building; all languages are done together later. | Developer | test_menu.gd lists missing texts instead of failing. |
| 2026-11-30 | — | **The storm wall is a CURSE.** The main goal ("oath") is simply to **uncover the mysteries of the world**. A few story pieces are FIXED (the curse and its core lore); about **99% of what is left to discover is seed-generated**. Many purposes, endless paths: no single required route. | Developer | **Mechanics + simulation come first**, story after (ROADMAP order unchanged: Phase 2 sim before Phase 3 story). |
| 2026-11-30 | — | **Open roles:** the player can become anything (pirate, navy, world government, king, rebel...). Every path is hard and earned by fighting + interacting, not chosen from a menu. Factions in the sim: pirates, navy, world government, many kingdoms, rebellions, merchants. | Developer | ROADMAP M2.2 / M2.4. |
| 2026-11-30 | — | **Bigger islands and houses you can enter** ("houses too small, can't enter them, the island too small"). Labels show only what you've really seen or been told. | Developer | Islands now 0.8–3.2 km, start island ~0.5 km. Review + rough plan: `REVIEW.md`. |
| 2026-11-30 | — | **The simulation moves to C#** (a pure C# library; 3D/UI stays GDScript). Developer: the simulation will grow toward Cities: Skylines 2 depth. Claude first advised waiting for a profile; the developer chose to plan for the scale now. | Developer | ROADMAP Phase 1.7. Needs the Godot .NET edition + .NET 8 SDK. Console C# support: verify before the console phase (§8.4). |
| 2026-12-01 | — | **Title: Dead Reckoning** (navigating without landmarks: speed, heading, time; and a "reckoning" for the curse). | Developer | Before publishing: check name clashes (a 2023 film; a 2022 pirate board game of the same name, as far as Claude knows), search Steam/itch/trademark registers, decide with the guardian; a subtitle is a fallback. |
| 2026-12-01 | — | **Only the first and the final island are hand-made; everything between is generated.** Developer, after the research report (reports/Dead Reckoning name and similar games.md), which suggested a hand-made island cluster. Also: make every consequence visible, and "notables". | Developer | The start island and the final island (the end of the curse story) get hand-made content; the rest stays seed-generated. |
| 2026-12-03 | — | **Jobs show only once a person tells you (talking), never by watching.** **Everything at 1:1 real scale, as realistic as possible** (bigger islands, plazas, streets, homes, boats, trees) and realistic people (Quaternius CC0) over chibi ones. | Developer | Numbers in CLAUDE.md "Real scale"; realistic people cost ~25% FPS on the dev Mac (watch the low-end target). |
| 2026-12-04 | — | **Towns are generated, not all the same:** street plans (radio-concentric, orthogonal/grid, street village, organic cluster) chosen by population and culture; houses from tiny huts to 3-storey townhouses and halls; named streets (signs) and districts; all random from the world seed. | Developer | `src/sim/town_plan.gd`, data/worldgen.json "towns"; changes every seed's world (old saves rebuild differently). |
| 2026-12-04 | — | **Islands of many sizes (islet to city island), settlements of many sizes (hamlet, village, town, city), street networks grown from the seed (no predefined grid), walled and hill towns, every storey of a house walkable.** | Developer | `island_sizes`, `templates` deserted/city, `settlement_classes`, `towns.plan_rules[*].grow`, `towns.variants`; changes every seed's world again. |
| 2026-12-06 | — | **Ships at real age-of-sail sizes** (developer: "revise the ship sizes and realisticness"): classes resized (sloop 20 m .. man-of-war 69 m / 100 guns / 800 crew), the 7 m starter is a "Sailing boat". Speeds stay game speeds. | Developer | data/order.json `_ships`. |
| 2026-12-06 | — | **Performance pass (CPU + RAM) with no feature removed, and a Graphics settings page** (developer: "optimize performance without removing or partially removing features and systems... mostly cpu and ram... and create more settings"). | Developer | Measured with `tests/probe_perf.gd` + `probe_perf_who.gd`; settings in `src/view/settings.gd` GRAPHICS. |
| 2026-12-06 | — | **Sea 2.5x wider (islands 2.5x apart), islands 1.5x bigger, biggest city up to 375 houses; map system planned (ADR-006).** | Developer | worldgen.json gap 375, world_radius 50000, island_sizes x1.5, city houses [60,375]; BUILDER 4. |
| 2026-12-04 | — | **Land like AC Odyssey (~250 km2), islands of every shape and terrain (mountain ranges, plains, plateaus, volcanoes).** | Developer | terrain.gd `_form` (6 shapes x 6 styles); world_radius 20000, 26-34 islands. |
| 2026-12-04 | — | **Loading screen; people to match the world (~556k, cap 1M); rivers, lakes, taller mountains; a real sea floor; swimming.** "My Mac is a potato": Mac speed is no longer a target. | Developer | autoload Loading; POPULATION_MAX 1,000,000; Terrain.plan_water/_seabed/water_at; player.swimming. |
| 2026-12-04 | — | **Swimming stamina/breath/drowning/diving, waterfalls, rivers through towns (bridges), the Ledger's births/deaths/migrations as real population rows; saves remember the world builder.** Developer: "build what isn't built yet and fix the risks". | Developer | Food stays the Ledger's (it already feeds the same head counts); an older save keeps only the player (its places and people no longer line up). |
| 2026-12-04 | — | **A 4B AI model for strong PCs** (developer: "Yes, add 4B"). Qwen3.5-4B Q4_K_M (2.7 GB, Apache-2.0) is the "best" tier (>= 15 GB RAM and >= 12 threads, e.g. the median Steam PC); over GitHub LFS's 2 GB file limit, so the game downloads it once on first run (Hugging Face, unsloth), keeps it only if size + SHA-256 match, and uses the 2B until then. | Developer | — |
| 2026-12-04 | — | **New in-game HUD from the developer's pencil sketch** (style "minimalist baroque pirate"): level circle + health (shines when low) + XP, place/day/year/hour banner, flag circle + bounty/coins + danger, mission tracker, aim dot + world markers, stamina rope, mode circles (combat/magic/sword/weapon), 8-slot attack list (key + name; predefined or player-made later), wide talk box. **Attacks cost stamina** (the sketch says "essential for attacks"). Crew position and magic/sword/weapon modes wait. | Developer's own sketch (confirmed). |
| 2026-12-05 | — | **Game menu separated from Settings** (developer: "like Ubisoft's open worlds"): Esc = a tabbed book (Journal, Map, Bag, Character, Fame, System); Settings = its own screen with categories. | Developer request. |
| | | | | |
| 2026-12-07 | — | Own pirate flag only as captain of your own crew or solo pirate, and easy to become one; flag built from parts in a pop-up; nickname from flag + deeds; player name capped at 10. | Developer | Details in ADR-007 (proposed). |
| 2026-12-07 | — | Build the rest of ADR-005: corsairs, corruption, salary, commanding a unit, formations, crew officers, ruler wars. | Developer | The rules and numbers are Claude's; listed at the end of ADR-005. |
| 2026-12-07 | — | Great-capture post jump applies to the player both ways. Honour for fights: alone (no unit around) counts way more than with the unit there; unit-only victories count way less. | Developer | x2 / x1 / x0.2 are Claude's numbers. |
| 2026-12-07 | — | Pop-ups for fame and important world news. Notice boards update only when new information reaches the island. | Developer | "Important" = wars, for now (Claude's call). |
| 2026-12-07 | — | Day and night, many kinds of light and ambience, very low quality clouds. | Developer | Weather kinds and numbers are Claude's (`data/sky.json`). |
| 2026-12-07 | — | Add many sounds and free-to-use soundtracks. | Developer | CC0 only; picks are Claude's, sources in assets/audio/cc0/LICENSE.txt. |
| 2026-12-07 | — | Knocked-out people stay down for hours; you can kill them; a body stays until someone finds or hears of it and removes it. | Developer | 4 h down, 6 h to be found out of your sight, the confirm menu and the reputation cost are Claude's numbers. |
| 2026-12-07 | — | Switch weapons with keys like Fortnite (bottom UI shows the selected one); swords, blades, pistols and shots. | Developer | The six weapons and their numbers are Claude's (`data/items.json`). |
| 2026-12-07 | — | Head and body shots differ; very strong people survive even a head shot. | Developer | x3 on the head, death under power 10, body shots never kill: Claude's numbers. |
| 2026-12-07 | — | Combat: a mastery with RPG points for each fighting style (fists, blades, guns); organised like AC Odyssey, with guns; parries limited for you and enemies; a better power scale. | Developer | Ranks, moves, abilities, numbers and the power curve are Claude's (ADR-008, `data/combat.json`). |
| 2026-12-07 | — | No adrenaline bar: stamina is the one resource. Abilities are to be created by the player later, in a system the developer designs. | Developer | Ability costs (25-60 stamina) are Claude's numbers; the six ready-made abilities are placeholders. |
| 2026-12-27 | Q16 | **The game is to be sold on Steam at 14.99 (release version).** Forecast and plan in docs/business/PLAN.md. | Developer | Currency taken as US dollars. Launch date in the plan (March 2028) is a proposal. |

| 2026-12-06 | Flags | Every faction, free pirate crew and unruled island has a seed-made flag; ships and harbours fly them; you can name only flags you learned (information rule). |
---
| 2026-12-05 | — | **World order** (developer brief, ADR-005): pirates in 4 tiers (small/medium/great/sea rulers: shares of people 15% / 7.5% / 2%, crew sizes, power ~20/100/500/1500, bounties 1M-6B, how widely known), the Marines' posts (lieutenant .. Great Marine Commander, crews, power, where they spend their time, whom they command), shipyards + boat upgrades, wind routes for every boat, battles, personalities, promotions by vacancy (great-pirate capture jumps a post), the player can join every faction. Developer's answers: tier shares are shares of people who are pirates (members), not of crews; power = "a mix, your crew counts, but it is possible to defeat them alone". Later: corsairs, corruption, salary. | Developer | `data/order.json`, `csharp/Sim/Order.cs`. |
| 2026-12-08 | — | Officers stand with their soldier teams; the simulation must follow ADR-005. Only base, fortress, HQ and shipyard buildings; ship classes visibly different. | Developer | Drawn team sizes are Claude's (`data/order.json` view); see the audit in ADR-005. |
| 2026-12-13 | — | NPCs may do anything the player can do if convinced; personality decides; some asks are near impossible (a timid man killing his neighbour) but a great prize can tip them. More traits and names. Natural water and steady wind (no jumps). | Developer | Rules `src/sim/persuasion.gd` (the AI only extracts WHAT was asked: spec §2 guardrail kept); 4 deeds for now (come along, beat up, rob, kill); 8 extra traits from name + job (`data/traits.json`). |
| 2026-12-13 | — | AI models benchmarked (docs/ai_benchmark_2026-12-13.md): Qwen3.5-4B stays as the "best" tier; the 2B is kept for weaker PCs. | Developer | Gemma 4 E4B and LFM2.5 were slower or worse in the game's real conversations. |
| 2026-12-14 | — | Art pass: realistic (PBR) lighting instead of toon; CC0 PBR texture sets downloaded into the repo (ambientCG). Buildings, props, grass, trees, rocks, terrain, light and surf all remade. | Developer | Rocks, trees and grass are generated in code (no hand modelling, spec §4); textures are CC0 photos baked by tools/art_bake.gd. |
| 2026-12-14 | — | Quests: people and notice boards first; you can almost always fail (the giver sets conditions); every quest a person gives is AI-made (AI picks conditions + words, the game sets motive and numbers); fun = rewards + a clear objective. No abilities for now; O2/O6/O7/O9 dropped, O4 One Piece-style bounties, O5 and O8 deeper, O10 much wider. | Developer | Plan Q1-Q8 in ROADMAP "Quests and mysteries". |
| 2026-12-25 | — | The game will be **sold**: no copyright issues with anything in it, and nothing to pay for assets. | Developer | Every asset is CC0, MIT, Apache, OFL or our own work (ASSETS.md, licence files beside them). "World Government" and the Marine ranks still sound like One Piece (Q18): to be renamed before selling. |
| 2026-12-25 | — | Look: **weathered realism, age of sail about 1700-1750**, one style guide (docs/STYLE.md). Low-poly packs are replaced by our own people (MakeHuman CC0 base), recorded motions (Rocketbox MIT, Mesh2Motion CC0), photo-scanned props and materials (Poly Haven CC0), code-built houses, ships and trees. | Developer asked for one realistic, coherent style; the choices in it are Claude's | He approved downloading from those four free sources. |
| 2026-12-26 | — | Every fight has a reason that is said out loud, and a way out of it. | Developer asked for the review, Claude chose the rules | ADR-011 |
| 2026-12-26 | — | Stealth: eyes in front, light and grass, ears; only wrong things matter; caught is a quarrel, not a game over. | Claude, developer asked to start | ADR-012; to be changed after playing |
| 2026-12-26 | — | Simulation depth: detail near the player and for those they had to do with, numbers elsewhere, data wears off; what the player cannot know yet may be created on arrival if it fits the books. | Developer | ADR-013, ADR-014 |

## 10. Suggested Next Steps (Concrete, Small, and Reversible)

1. **Answer the "Top 8" questions** (they shape everything): **Q1, Q5, Q6, Q9, Q11, Q12, Q16, Q18.** Record answers in §9.
2. **Check your computer specs** and install Godot 4.x (stable). Do the official "Your first 3D game" tutorial (≈ 1–2 weekends).
3. **Create the Git/GitHub repo** with the folder layout from §7.4, and add this file plus a short `CLAUDE.md`.
4. **Build Phase 0.5 toy #1** (2–4 weeks): a boat that sails between two islands, with basic camera and a stylized water plane.
5. **Write the one-sentence pitch and design pillars** (§7.1–7.2), then show them to someone you trust and see if they get excited.
6. **Write a 3-page world bible** (sea regions, 4–6 factions, 3–5 power schools) — original names only.
7. **Plan the first "Fun Test" gate** (end of Phase 1): decide *now* what "fun" means (e.g., "a friend plays for 20 minutes without being asked to stop").
8. **Set a recurring weekly review** (10 minutes): what did I do, what's next, am I still on-scope, is school fine?

- 2026-12-13 (developer): a ship sinks only when destroyed; a ship whose crew is dead or knocked out stays afloat and anyone may take her; whoever is aboard a sinking ship stays on until the water takes them.
- 2026-12-26 (developer): the UI is baroque art made for this game (gilt carving, damask), and the menus are reworked; the parchment look is dropped.
- 2026-12-26 (developer): nothing in the world appears out of nothing: ships are built in yards out of materials that can run short, the world can be emptied of people for good, and the ledger and the close-up simulation are one world (ADR-009). Combat: techniques the player puts together, weapons with a character, levels that mean strength (ADR-010).
- 2026-12-26 (developer, play-test of 1.5.0): people and ships must have personalities you can tell apart, people speak about what happens round them, the world answers quests and deeds, every town's fountains and props differ. Fixes must keep the performance.
- 2026-12-26 (developer): parry is Q, dodge is Ctrl. Water and light must answer to the world as much as the world answers to them ("there must be a balance"). Stealth is the next big step after this version.
- 2026-12-27 (developer): what people are like is for the player to find out, never a label over their head. The sailing lesson is part of the guided start. What is stolen is missed, and the law hears of it.
- 2026-12-27 (developer): the map is to be rebuilt: high resolution and fidelity, easy to use, more in it, and no performance lost in the game.
- 2026-12-30 (developer): quests must be long stories with many possible ways, grown only from what really happened in the world; a quest must not look like a side quest (ADR-022).
- 2026-12-31 (developer): the 13 laws of the world stand above every feature (ADR-023). No knockouts: health 0 is death. Tab is the game menu, Esc the settings. The baroque look is cut down to a quiet one.

---

*Document status: v0.2 — Sections 1–4 reproduced from user-provided specification; Sections 5–10 added by AI as proposals on 2026-11-29. Update version number and Decision Log whenever a confirmed fact changes.*

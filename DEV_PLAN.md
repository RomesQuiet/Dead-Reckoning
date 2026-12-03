# Dead Reckoning: next development plan

Written 2026-12-03. Plan of record stays `ROADMAP.md`; this is the short-term order of work. Each step ends with its tests passing, docs updated (CLAUDE.md, NEXT.md, IDEAS.md, ASSETS.md, PROJECT_SPEC Decision Log) and a local commit. The developer reviews; Claude builds.

## Where we are
- World at 1:1 real scale; realistic Quaternius people (CC0) with a "People detail" setting (low = KayKit).
- Start town: 485k triangles per frame (744k before the LOD fix; KayKit people = 349k). FPS on the hot dev Mac is unreliable (8-23).
- RPG R1 done (XP, levels, 5 stats). Notables done. Jobs are only learned by talking.
- Known issues: the full test suite wasn't rerun after the last fixes (Step 3). Step 1 fixed: hair colour, matte skin/cloth, names follow the body.

## Step 1: People look right (small) ✅ done 2026-12-03
- Close-up probe screenshots of each outfit in daylight.
- Fix skin and hair colour (materials made matte like the other models; check the eye and hair textures loaded).
- Male and female first-name lists in `data/worldgen.json`; the body (outfit) follows the name.
- Done when: close-ups look natural; a test checks name and body match.

## Step 2: More variety without downloads (small) ✅ cultures done 2026-12-03 (job-tied outfits skipped)
- Recolour outfit fabrics per island culture (the same `recolor` idea as houses), so each island dresses differently.
- Optional: tie the outfit to the job (peasant for fishers and farmers, ranger for navigators and thugs).
- Done when: two islands of different cultures look different in a screenshot.

## Step 3: Performance check (small) ✅ done 2026-12-03: full suite passes (test_ai_talk only exceeds its 120 s limit); start town, same moment: high people ~485-492k triangles / 650-690 draw calls; low (KayKit) ~359-394k triangles / 795-820 draw calls. Low saves ~22% triangles but costs ~20% more draw calls (KayKit models have many parts): merging their meshes would be the next win. `PEOPLE_DETAIL=low|high` env var works in any probe.
- Rerun the full suite (`tests/run_all.sh`) on a cool Mac.
- Compare "Frame cost" at the same moment for high and low people detail; record the numbers in CLAUDE.md.
- If still heavy: LODs for the cut-out heads, fewer bodies near you (crowds setting), simpler far plants.

## Step 4: RPG R2, techniques taught by NPCs (medium, ADR-004)
- Techniques as data (`data/techniques/*.json`): a move or skill (e.g. sweep kick, disarm, quick knots for faster sailing, haggling).
- Learned from people who know them: they must like you and you pay or do a favour; or by watching someone use it enough times (information rule: you only learn what you saw or were taught).
- Uses the R1 stats and points; the Character page lists what you know.
- Done when: a test learns one technique each way and its effect is measurable.

## Step 5: RPG R3, ships and upgrades (medium)
- Boat upgrades (hull, sails, cannons, hold) bought at docks; real-scale ships worth owning.
- More and livelier ships at sea (routes, fishing boats, patrols), still placed by the clock.

## Step 6: RPG R4, more combat (medium)
- New moves from techniques, weapons, enemy types, fights aboard ships at real scale.

## Step 7: RPG R5, original powers (needs the developer first)
- "Like fruits, but not fruits": an original system. Needs the developer's story decisions (where powers come from, the cost, how the curse ties in) before any code.

## Later / open decisions
- Currency name; check the "Dead Reckoning" name clash before any store page.
- CC0 PBR textures (ambientCG, Poly Haven) for ground, wood and stone.
- Kenney Fantasy Town modular walls for houses (houses must stay walk-in).
- Paid Quaternius bodies/outfits or more free packs for more people variety; KayKit Skeletons for cursed islands.
- Windows build test on a real PC (M4.2).

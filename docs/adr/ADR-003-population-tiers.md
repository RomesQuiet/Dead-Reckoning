# ADR-003: Population in three levels (strangers, known people, notables)

**Status:** Accepted (the developer's design, 2026-12-01). **Deciders:** the developer.

## Context
C3 simulated all ~20,000 islanders as full individuals (Cities: Skylines 2 style for everyone). The developer's design
(IDEAS.md 2026-11-29, M2.3b) is different: full, permanent detail only for people you've dealt with; everyone else is
numbers that become people only when you're near; the two stay in sync; and people who stop mattering are cleared
("cache clearing"). Full detail for everyone also won't scale to the bigger islands the developer wants.

## Decision
1. **Strangers = identity + crowd numbers.** Each islander keeps a fixed identity from the seed (name, face, home,
   workplace, traits, job). Their changing state (purse, meals) is not simulated per person: each island has a
   **crowd** (a shared purse, the day it last ate) stepped in bulk with the same rules as individuals: wages, making and
   selling goods, one meal a day bought from the island's traders, going hungry when the purse runs dry, switching to
   the job that pays. A stranger's state, when needed, is the crowd's average.
2. **Known people = full individuals, permanent.** Someone becomes known when their body leaves with a memory of you
   (talk, trade, fight, boarding, help), when loaded from a save, or because they're a trader (the economy's anchors).
   Their household comes too, so family gossip still works. Known people run the full Living rules (meals, debts,
   diary, gossip among themselves).
3. **In sync.** Job counts (the markets' shares) cover strangers and known people together; crowd meals pay the
   known traders and empty their stock; a stranger who gets a body takes their share out of the crowd purse and puts it
   back when they go unknown.
4. **Cache clearing.** Over `KnownCap` known people, the least important (memories of you, weighted by how recent)
   fold back into the crowd. Their identity stays, so they look the same if you meet them again, but the details are
   gone. Traders and people with a body are never cleared.
5. **Notables** (built 2026-12-01): once a game day, known people who matter most (Importance >= 40, at most 300)
   become notables with a goal from what they remember and who they are: **repay** (you were good to them),
   **revenge** (you hurt them and they're brave/aggressive/proud enough), **collect** (you robbed or cheated a greedy
   one), or none (the timid keep away). Once word of where you are reaches their island (ship speed, 4 km a day), notables with a goal set
   sail; the voyage takes as long again. It.s news on both islands and in their diary. Goals follow what they
   remember each day (make peace and revenge can turn to thanks). Sighting, voyages and the daily clock are saved. Meet them: repay = a gift; revenge/collect = they come for
   you (beat them and they give it up). The AI talk is told why they came. Notables are never cleared.

## Consequences
- Tick cost scales with known people, not the whole population: islands can grow.
- Strangers' diaries and debts are told from the crowd's last days (`Population.Story`): deterministic per person,
  real debts to a known neighbour, so a stranger reads like anyone until they become known.
- Saves keep every known person, each island's crowd (purse, meals) and every stranger whose job changed.
- Job switching speeds up with the pay gap (up to 3x), for individuals and the crowd alike: a famine moves people.

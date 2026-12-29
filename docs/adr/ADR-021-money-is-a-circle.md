# ADR-021: Money is a closed circle

**Status:** accepted (developer, 2026-12-29), built in 0.27.0-alpha, waits for the play-test. Finishes ADR-020 ("Still open against the law").

**Context.** Wages, island wealth (+0.3% a day), trader sales and new crews made coins; soldiers' costs, home-cooked meals and the dead unmade them. In a test year islands went from 1,800 to 7,700 coins a head. The developer: fix it with World Government taxes, the ledger and local trade; economies balanced, but able to fall and rise again by themselves.

**Decision.** A world begins with its coins; after that they only change hands.
- **Island purse** = wealth x people. `Region.Pay / Put / People` (C#), `Books.take / give / people` (GDScript) are the only ways in and out. A change of head count never changes the purse; the purse of an emptied island is its `estate`, which the Government collects.
- **Round and round.** The island pays wages and buys goods (at most 12% of its purse a day, all wants met alike); people pay for food, for what they use (30 coins a day) and spend a quarter of what they have over; so do traders.
- **Trade.** The buyer pays: food at a quarter of a meal's price, cargo at 0.6 of its worth, never more than it can afford. Ships go where the load earns most.
- **World Government.** 0.4% a day of what an island has over 600 coins a head, 3% of what lies over 6,000; a quarter of its chest a day to islands under 900 (double weight where there is hunger); what it has too much of goes to all. Kings look after their own. Pirate islands are not taxed and spend abroad.
- **Ruin and rise.** Poor islands pay low wages and buy little; relief buys food; births are fastest on empty land (`Room`); people sail to where coins are; an island empty for 30 days is settled again by 20 people with their own coins and food. Rebels who are fed and quiet lay down their arms.
- **Food** follows need: hungry islands work up to 1.5 times as hard, full ones 0.6. Crews eat out of an island's stores only while it has more than 8 days for its own. Each birth has eaten 20 food.

**Tuned in** data/factions.json (world_tax, tax_free, relief_share, reserve, rich, rich_tax) and constants in Ledger.cs, Market.cs, Living.cs, Population.cs (Payroll).

**Not matter, on purpose:** faction "strength" is a measure, not people. Food rots over 60 days' stock. Goods used up (cloth worn, wood burnt) are gone.

**Tests.** SimTests `Economy` (ONLY=economy, LOUD=1 prints it: a year, one island ruined, a third of the world ruined, one emptied), tests/test_law.gd (every coin of the real game).

**Review (0.27.1).** The first check only turned the books; with the game running more leaks showed: coins in the pockets of landing parties, squads and deckhands (now lent out of their crew's purse and handed back: `world_gen.lend / hand_back`), fines, fittings and a navigator's pay that went nowhere, stolen things out of thin air. A raid took 5% of a whole city's purse: now what its men can carry (2,000 coins each). People spend faster, so pockets don't swallow the purse.

# ADR-020: Nothing from nothing, close up (boards, counters, pay)

**Status:** accepted (developer, 2026-12-29), built in 0.26.0-alpha, waits for the play-test. Goes on from ADR-009.

**Context.** The developer's law: items, people and objects are only made or unmade when the ledger opens into the close simulation or closes again (or data is thrown out for good); everywhere else Lavoisier holds. Only prime materials are created. Also asked: boards that live by themselves, and traders with a bench and a store.

**Decision.**
1. **Pay has a source.** `src/sim/books.gd`: an island's purse (wealth x people), a person, the Marines' chest (`order.Spend / Bank`), or coins on the sea floor (`order.RaiseSunk`: 60% of a crew's coins go down with their ship; treasure maps and treasure-hunting crews bring them up). `Books.pay(npc, region, n)` returns what was REALLY paid: use that number.
2. **Boards** (`src/sim/notices.gd`, `src/view/notice_life.gd`, `world_gen.notices`, saved). About once a game hour each island's board is gone over, one island a frame. A notice grows out of something true and its pay is laid aside when it goes up. Kinds: wanted, trouble, mail, parcel, and new: goods needed (a short market, a yard at a standstill, ruins), hands wanted (the porters' own loads), lost purse (real coins lying in a street), passage (a real person who moves house). Others take them too: in the books far away, before your eyes near you (they walk to the board, take the sheet, carry the parcel). A dishonest finder keeps the purse.
3. **Counters** (`src/sim/shop.gd`, `src/view/trade_posts.gd`, `world_gen.shops`, saved). Every trader has a stall and a store of their own (`plan()` before the world is built; no new world needed). Stock is real for all traders all the time, so nothing pops in or out: sold is gone, sold back is there again, a thief takes a real thing, gaps are filled out of the island's stores (at most half of a good), ships swap arms between traders. Small things on them, most on the bench, long arms and loads in the store; cargo is traded at the store.
4. **Boats at a dock** are the island's own (`Havens`), your old one stays there.

**Still open against the law** (the big books, not touched here): island wealth grows and shrinks by a rule, wages are new coins, a buyer island does not pay for cargo or food it gets; births and deaths; market stalls that belong to no trader are still decoration.

**Tests.** test_notices (ten days of every board: not a coin or a unit more or less in the world), test_trade_posts, SimTests. Pictures: `tests/probe_market.gd`.

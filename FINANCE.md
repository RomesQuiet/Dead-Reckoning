# Dead Reckoning: money, market and legal (AI estimate, 2026-12-03)

> **Replaced 2026-12-27** by [docs/business/PLAN.md](docs/business/PLAN.md) (price now 14.99 USD). Kept for the legal notes.

Written by Claude at the developer's request. **Not legal, tax or financial advice.** A Portuguese accountant (contabilista certificado) and a parent/guardian must confirm everything marked "confirm". Base price asked for: **19,99 EUR on Steam**.

## 1. Market facts (sources at the bottom)
- Steam takes **30%** of gross (25% above 10M USD, 20% above 50M); a **100 USD fee per game**, refunded from sales once the game has earned 1,000 USD.
- Most games earn almost nothing. Third-party estimates: the 2025 median Steam release grossed about **250 USD**; roughly **40%** did not even earn back the 100 USD fee; the median game's whole life is about 1,000 USD. Valve says **5,863** releases earned over 100,000 USD in 2025 (the top slice of ~19,000 releases).
- The first month is 30-50% of first-year revenue (rule of thumb), so the **launch week decides**.
- Wishlists -> first-week sales (GameDiscoverCo): median **0.15x** (15,000 sales per 100,000 wishlists); for games priced above 10 USD, **0.10x**. Rule of thumb: you need ~7,000-10,000 wishlists before launch to be visible; 20,000+ to be comfortable.
- Indie games were about a quarter of Steam revenue in 2025: the money exists, but it goes to a few.

## 2. Where the game stands against that
Strong: a rare angle (a living, simulated pirate world: 20,000 people with memories, trade, factions, news that sails), solo-made, runs offline, no engine fees, almost zero costs.
Weak (honest): **no mysteries/story hook yet, almost no music, art still a patchwork of CC0 packs**, never played by a stranger, Windows untested, FPS on low-end hardware not yet proven. Deep simulation alone does not sell: a trailer and a screenshot sell, and the simulation is invisible in both. Closest comparable: **Kenshi** (solo dev, living sandbox, rough looks, sold very well, but over ~5 years of Early Access, from memory: check). Others: Windward (cheap, small), Port Royale / Sea Dogs (niche), Sea of Thieves / Skull and Bones (AAA, not comparable).

## 3. Price
19,99 EUR is reasonable for a deep sandbox (Early Access sandbox/sim games sit at 14,99-29,99). Notes:
- Above 10 USD the wishlist conversion drops (0.10x vs 0.15x), but a very cheap price signals "small game" and cuts revenue per sale by half. **Keep 19,99.**
- Better plan: **Early Access at 14,99-19,99**, raise to **24,99** at 1.0 (Kenshi-style). 10% launch discount for week 1 (Steam's visibility bonus), regional pricing on (Steam suggests it).
- Free demo (Steam Next Fest) before launch is the cheapest wishlist engine.

## 4. Money per sale (Portugal, 19,99 EUR shelf price)
| Step | EUR |
|---|---|
| Price paid (VAT included, Steam collects it) | 19.99 |
| minus Portuguese VAT 23% | 16.25 |
| minus Steam 30% | **11.38** you receive |
| After regional prices, discounts (-20%), refunds (~8%) | **~9.00 average** per copy sold |
Fixed costs: Steam fee ~95 EUR, accountant ~300-600 EUR/yr, a Windows test PC (borrow one), trademark check/registration (EU trademark ~850 EUR, optional), music/art packs (0 to a few hundred). Everything else is time.

## 5. Scenarios for the first 12 months after launch (net to you, before income tax)
| Scenario | Wishlists at launch | Copies | Net EUR | Chance (my guess) |
|---|---|---|---|---|
| Nobody notices | <1,000 | 100-400 | 1k-4k | 45% |
| Small but real | 3,000-8,000 | 1,000-3,000 | 9k-27k | 30% |
| Good launch | 15,000-30,000 | 6,000-12,000 | 55k-110k | 18% |
| Breakout | 60,000+ | 30,000+ | 270k+ | 5-7% |
Expected value is roughly **20-30k EUR**, but it is dominated by the rare top case; the **typical** outcome is a few thousand euros. Income is lumpy: ~half of year one arrives in the first 1-2 months. Plan **school, savings and motivation as if the game earns about 5k**, and treat anything more as a bonus. Early Access can spread the income over 2-3 years and brings paying testers (but also demands updates).
Do not put your own money beyond the 100 USD fee and a PC test into it. The cost of this project is mainly your time.

## 6. Is it legal to publish from Portugal? Yes, with these points
1. **Age/identity (the main one).** Steamworks wants an adult legal person; in Portugal a person under 18 can't normally sign contracts or run a business alone. Realistic route: **a parent/guardian opens the Steamworks account** (as an individual self-employed, "trabalhador independente") and receives the money; or a family company later. Confirm with them and Valve's tax/bank interview. Turning 18 changes this.
2. **Taxes (confirm with a contabilista).** Start activity at the Finanças (CAE for software/games), issue the right invoice/recibo to Valve; IRS **category B** (simplified regime is usual; royalties/IP income can have a different coefficient); **IVA**: Steam sells to the consumer and collects consumer VAT, you invoice Valve (outside Portuguese VAT, reverse charge): check how to declare; **Segurança Social** about 21.4% of 70% of income, **first year of activity exempt**. Valve's W-8BEN form: the Portugal-US treaty may reduce US withholding; claim it back/credit it in IRS. Income of a minor child living at home is normally added to the parents' IRS (confirm).
3. **Steam rules that touch this game:** you must **declare AI**: Steam asks about AI used to make content, and about **live-generated AI** (the NPC talk) with the guardrails you have (the model never sets numbers; keep the on/off toggle and a content filter; spec §2 already requires this). The talk can produce rude text: answer the age-rating questionnaire (IARC/PEGI) honestly; violence (fights, piracy) -> probably PEGI 12/16.
4. **Licences:** only CC0 assets so far (KayKit, Kenney, Quaternius): keep the asset ledger (`ASSETS.md`) and ship credits. AI models: Qwen weights (check the exact licence file, Apache-2.0 expected) and llama.cpp (MIT): include their licence texts in the build. Godot (MIT) needs its licence text in credits too. Don't use any asset marked "non-commercial".
5. **Name:** two other works are called *Dead Reckoning* (a 2023 film, a 2022 board game). Titles are not automatically protected, but check INPI/EUIPO/Steam for clashes before the store page; a subtitle ("Dead Reckoning: ...") or different name is cheap now and expensive later.
6. **Consumer/data law (EU):** refunds and the 2-year digital-content guarantee are handled by Steam's terms; you collect no personal data (no accounts, offline AI) so GDPR duties are minimal. Keep it that way: no analytics or online features without a privacy policy (needed for online co-op later).
7. **Export/open source:** the repo contains the game; if it stays public on GitHub, anyone can copy it. Make it private before the store page, or accept the risk.

8. **Code written by an AI assistant (confirm with a lawyer).** Anthropic's terms let you use the output commercially. In EU copyright only a human's "own intellectual creation" is protected, so purely machine-written code may be weakly protected on its own; the game as a whole (your design, world rules, data, story, choices, selection and review) is yours. Steam's AI disclosure is about AI-made content shipped in the game (art, audio, text, live-generated talk), not about coding assistance (confirm in the store form). Keep the repo history and the docs: they show your direction and decisions.

## 7. Recommendation
1. Keep 19,99 EUR; launch in **Early Access** only after a free demo and 7,000+ wishlists.
2. Spend the next effort on what sells: **a hook (the mystery), looks, music, a 60-second trailer**, then wishlists (page up as early as the name is safe).
3. Settle the guardian/accountant route and the name clash **before** opening the Steam page.
4. Expect a few thousand euros as the likely case; a lucky launch could pay a year of studies.

## Sources
- [Steam Statistics: the median Steam game 2026](https://www.steampageanalyzer.com/blog/median-steam-game-2026), [OpenCritic: only 8% of Steam games gross over 100k](https://opencritic.com/news/22399/only-8-of-steam-games-gross-over-100-thousand-40-make-less-than-steam-listing-fees), [Indie gaming statistics 2026](https://levvvel.com/statistics/indie-gaming/), [Game World Observer: indie share of Steam revenue 2025](https://gameworldobserver.com/2025/12/22/indie-projects-generated-a-quarter-of-the-total-game-revenue-on-steam-by-the-end-of-2025-analytics)
- [GameDiscoverCo: Steam wishlist conversions](https://newsletter.gamediscover.co/p/the-state-of-steam-wishlist-conversions), [Game World Observer: wishlist-to-sales benchmark](https://gameworldobserver.com/2024/12/06/wishlist-to-sales-ratio-steam-gamediscoverco-benchmark)
- [Steamworks: app fee](https://partner.steamgames.com/doc/gettingstarted/appfee), [Steam revenue share explained](https://fungies.io/steam-revenue-share-explained/)
- [gov.pt: self-employed tax and social security](https://www.gov.pt/guias/trabalhar-por-conta-propria-guia-para-trabalhadores-independentes/obrigacoes-fiscais-e-pagamentos-impostos-e-contribuicoes), [Portugal Resident: simplified regime](https://www.portugalresident.com/taxation-as-a-sole-trader/)
Figures from memory (not searched): Kenshi's sales history, EU trademark fee, Steam's minimum-age and AI-disclosure rules, IRS treatment of minors' income, US-Portugal royalty treaty rate: **confirm each**.

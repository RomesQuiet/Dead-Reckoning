# Dead Reckoning at 14.99 USD on Steam: money, marketing and community forecast

Written 2026-12-27 by Claude. Numbers: [Dead_Reckoning_financial_model.xlsx](Dead_Reckoning_financial_model.xlsx) (change the yellow cells; rebuild with `tools/business/build_model.ps1`). Assumes a finished release version, much better than 1.12.0-alpha, out in **March 2028**.

**This is a forecast built on guesses, not a promise, and not tax or legal advice.** The least certain guesses are the chance of each scenario and the wishlist rates.

## 1. The short answer

| | |
|---|---|
| You receive per copy sold | **about 4.98 EUR** (36% of the price) |
| Middle outcome, 3 years, money received | **about 4,300 EUR** |
| Average outcome (pulled up by rare hits) | about 23,000 EUR |
| Bad case (1 in 10 is worse) / good case (1 in 10 is better) | 500 EUR / 47,000 EUR |
| Chance the money covers the costs (about 3,500 EUR) | 54% |
| Chance of 20,000 EUR or more / 50,000 or more | 20% / 10% |
| Copies / wishlists needed to cover costs | about 700 / 1,300 |

Plan school and life as if it earns a few thousand euros. Anything more is a bonus.

## 2. Where one copy goes

14.99 USD → 11.99 (cheaper countries) → 9.95 (discounts) → 8.76 (VAT) → 7.93 (refunds) → 5.55 (Valve 30%) → **5.35 USD = 4.98 EUR** (US withholding).

The 2026-12-03 estimate said about 9 EUR a copy at 19.99 EUR. This one is lower because of the lower price and because discounts and VAT are counted one by one.

## 3. Five futures (3 years after launch)

| | Unseen | Small | Solid | Hit | Breakout |
|---|---|---|---|---|---|
| Chance (my judgement) | 40% | 32% | 18% | 8.5% | 1.5% |
| Wishlists at launch | 400 | 2,500 | 9,000 | 35,000 | 150,000 |
| Copies | 172 | 1,343 | 4,835 | 20,682 | 104,754 |
| You receive, EUR | 856 | 6,688 | 24,076 | 102,993 | 521,651 |
| After costs and rough tax, EUR | -2,770 | 1,982 | 14,585 | 66,106 | 317,709 |

About 60% of the money arrives in year one, and a large part of that in the first month. Steam pays about a month after each month of sales.

**Reality checks.** Typical estimates of the median paid Steam game are only a few thousand dollars or less ([GameDiscoverCo and others](https://www.steampageanalyzer.com/blog/indie-game-revenue-data)). Small pirate games: Pirate's Gambit (446 reviews), Rise of Piracy (589), Curse of Pirates (141), with rough third-party estimates of 3k to 75k copies ([example](https://markan.games/games/3532360-pirate-s-gambit/)). Sailwind has about 2,400 reviews after several years ([tracker](https://steamstatistics.com/games/sailwind)). [Windrose sold 2 million in a month](https://www.pcgamer.com/games/action/windrose-hits-2-million-sales-milestone-proving-yet-again-that-the-world-really-really-wanted-a-good-pirate-game/): people want pirate games, but that was a published studio game, not your comparison.

## 4. Costs and tax

| Cost | EUR | Note |
|---|---|---|
| AI coding subscription, 21 months at 90 | 1,890 | **A guess. Put your real number.** It is the biggest cost. |
| Accountant, 3 years | 1,200 | 300 to 600 a year |
| Name check | 300 | An EU trademark would add about 850 |
| Other (domain, small things) | 100 | |
| Steam fee | 100 USD | Paid back once the game grosses 1,000 USD |
| Paid ads and paid art | 0 | Your rule: no paid assets |

Tax in the model is a rough placeholder: 75% of income taxed at 13% to 43%, plus about 15% Social Security after the first year. A minor's income is usually added to the parents'. An accountant must confirm all of it, including the [15,000 EUR VAT exemption](https://academiafinancas.com/isencao-iva-artigo-53/) and how Valve's payments are classed. The US-Portugal treaty caps [withholding on royalties at 10%](https://home.treasury.gov/system/files/131/Treaty-Portugal-TE-9-6-1994.pdf).

## 5. Price

14.99 is a sensible price for a first game from an unknown developer. The model's guess is that 19.99 would earn about 13% more and 9.99 about 17% less, but that rests entirely on how many buyers you lose at a higher price, which nobody knows. Keep 14.99; give 10% off in launch week; turn on Steam's regional prices.

This model is for a full release, as you asked. Early Access is the other road: income spread over more time, players testing for you, but you must keep updating.

## 6. Things that block selling (settle these first)

1. **An adult must hold the Steam account.** I could not find Valve's written age rule, but a minor generally cannot sign the contract or run the business. A parent opens Steamworks, signs, does the tax and bank forms and receives the money. Talk to them before anything else.
2. **The name.** [Dead Reckoning: The Long Drift](https://store.steampowered.com/app/4557340) is already on Steam at 14.99, and there is a pirate board game of the same name. Choose "Dead Reckoning: something" or a new name **before** the store page; renaming later loses wishlists. See `reports/Dead Reckoning name and similar games.md`.
3. **Rename "World Government" and the Marine ranks** (too close to One Piece).
4. **AI disclosure.** Two kinds apply: *live-generated* (the NPC talk) and probably *pre-generated* (text, and pictures and sounds made by code an AI wrote). Declare both honestly and describe the guardrails. Coding help on its own is [mostly not what Valve asks about](https://www.strayspark.studio/blog/steam-ai-disclosure-rules-2026-indie-developer-guide).
5. **Licences.** `ASSETS.md` complete, licence files shipped (Rocketbox, fonts, Godot, llama.cpp, Qwen).
6. **The repository**, if it is public on GitHub, lets anyone copy the game: make it private before the page.

## 7. What "a lot better" should mean (in order of effect on sales)

1. **A hook you can say in one line and show in ten seconds.** Suggested: *"A pirate world that remembers you. Rob a merchant, and the news sails after you."*
2. **The first 30 minutes.** A stranger understands what to do and wants to continue. No stranger has played yet: this is the biggest unknown in the whole forecast.
3. **Fighting and sailing that feel good.** Players judge these in the first minutes; big pirate games failed here.
4. **The simulation made visible:** posters, rumours, people quoting what you did. It cannot be seen in a trailer unless the game shows it.
5. **A Windows build that runs on a low-end PC**, tested on machines that are not yours; the AI models delivered by Steam; a game that is good with AI talk switched off.
6. **Capsule art and a 60-second trailer.** The capsule decides whether anyone clicks. If you make it yourself, test three versions on people.
7. Controller and Steam Deck checks. More languages later, as you decided.

## 8. Marketing

**Audience:** players of sandboxes with living worlds (Kenshi, Mount & Blade), sailing games (Sailwind, Sea of Thieves), and people who like stories that happen by themselves.

**Message:** lead with what the player can *do* and what the world *does back*. Do not lead with "AI". A [study of 508,000 Steam reviews](https://happygamer.com/steam-reviews-generative-ai-study-508000-200704/) found most comments about generative AI negative, though players were more open to live NPC talk. Be open about it, say it runs on the player's own PC and can be switched off.

**Calendar**

| When | Do | Gate (if missed) |
|---|---|---|
| Jan 2027 | Parent, account plan, name, new Windows export | No adult: stop before spending money |
| Feb-Mar 2027 | 5-10 strangers play; devlog and shorts; Discord; capsule and first trailer | Strangers bored: fix the game before marketing |
| May 2027 | Store page live | |
| Jun 2027 | Exams. Nothing else | |
| Jul-Aug 2027 | Demo; write to small and mid-size creators | Under 1,000 wishlists by end of Aug: rework capsule and trailer |
| Oct 2027 | Steam Next Fest | Under 4,000 after the Fest: push the launch back, or accept "Small" |
| Jan-Feb 2028 | Date announced, review keys, launch trailer | |
| Mar 2028 | Launch | Target: 7,000 to 10,000 wishlists |

Why not sooner: Valve [cancelled the February 2027 Next Fest](https://www.videogameschronicle.com/news/valve-has-cancelled-its-february-2027-steam-next-fest-so-it-can-take-time-to-improve-how-it-works/), June 2027 falls in exam time, and a game can only join a Fest before release. The October 2027 date is not announced yet: check it.

**Forecast wishlists at launch**

| Effort | Hours a week | Wishlists | Discord | Closest future |
|---|---|---|---|---|
| Light | 2 | about 1,800 | about 35 | Unseen to Small |
| Steady | 5 | about 9,100 | about 270 | Solid |
| Strong | 9 | about 34,000 | about 1,400 | Hit |

These are not predictions of what hours alone buy. The same hours give ten times more or less depending on whether the game looks worth showing. From the day the page is live, put your real Steam numbers into the Marketing sheet every month.

**Channels, in order:** Steam itself (tags, demo, Fest); short videos of one surprising moment each (a rumour coming back to you, a ship sinking, a person remembering you); Reddit and devlog posts; creators who play sandbox and sailing games (send a personal message with a key, expect most not to answer); a press kit page; games festivals that are free.

## 9. Community

- **One place:** a small Discord (announcements, bugs, ideas, screenshots, playtest). Empty extra channels look dead.
- **Rhythm:** one devlog a fortnight, one playtest a month, answer bugs within a week. Fix what many report; thank people by nickname in the credits if they agree.
- **What to ask testers:** where they stopped, what they wanted to do and could not, what they told a friend.
- **After launch:** first two weeks only bugs and crashes, answer every review calmly, then an update every 6 to 8 weeks for three months, timed with Steam sales.
- **Your safety:** most platforms require age 13+ and you should not do this alone. A parent has the passwords for the business accounts and sees messages from strangers, companies and "publishers". Use the game's name, not your age, school or town. Never click key requests or files from unknown senders (many are scams). Have an adult moderator.
- **Time:** community work is 2 to 5 hours a week and doubles around launch. Do not launch during exams.

## 10. Main risks

| Risk | Effect | What to do |
|---|---|---|
| Nobody notices the page | The most likely outcome | Gates in section 8; better capsule and trailer |
| Bad first reviews (bugs, performance) | Kills the launch | Demo and strangers first |
| Anger about AI | Fewer sales, bad reviews | Honest disclosure, off switch, quality |
| Name clash or takedown | Lost wishlists | Settle before the page |
| School | Delays | Move the date, not the exams |
| Another pirate hit launches near your date | Hidden | Watch release lists, move two weeks |

## 11. Sources and what was not checked

Looked up on 2026-12-27: [wishlist conversion 2025](https://www.trapster.gg/blog/steam-wishlist-conversion-rate) and [launch benchmarks](https://www.steampageanalyzer.com/blog/steam-wishlist-conversion-rates) (GameDiscoverCo: median 0.10 above 10 USD, measured on games with over 25,000 wishlists, so it may not hold for small ones), [Next Fest cancellation](https://www.pcgamer.com/software/ai/valve-cancels-steam-next-fest-planned-for-february-because-of-substantial-increase-in-games-on-the-platform-makes-no-mention-of-where-theyre-all-coming-from/), [price and refund shares](https://jumbojelly.com/tools/steam-revenue-calculator/), [EUR/USD](https://tradingeconomics.com/euro-area/currency). Most sales figures come from third-party sites, not from Valve.

**Guesses, not data:** scenario chances, wishlist rates per channel, price effect, years 2 and 3, tax rates, subscription cost. **Not confirmed:** Valve's age rule, Portuguese tax treatment, trademark status in the EU.

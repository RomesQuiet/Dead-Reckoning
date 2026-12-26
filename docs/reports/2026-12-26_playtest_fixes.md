# 1.5.2-alpha: the play-test list of 1.5.0 (2026-12-26)

| You said | Cause | What changed |
|---|---|---|
| Menus with many options can't scroll | the box grew off the screen, its slide-in moved it further | it shows what fits and scrolls; keys 1-9 |
| Boarding creates another boat | a flat copy of the deck was put on the ship, and the beaten ship was sent out again | fights happen on her own decks; a lost ship stays lost 5 days |
| Boat hitboxes strange | hull only: no rails or decks, and they stayed level while she rolled | sides, decks, rails and ladders as drawn, rolling with her |
| Guide stops at the notice board | reading it did not count as a step, and boards could be empty | six goals that go on by what you do; every board has work |
| Low + 720p slower | not measured on a card yet. Found in code: a window bigger than asked, a heavier upscaler on Low, half frame rate with vsync | all three changed |
| Personalities the same | traits changed numbers, not words or acts | 10 temperaments for people, others for captains: words, stance, run or fight |
| More speech when things happen | only a few events were noticed | whoever sees it speaks, about what happened |
| Beards | hard edge, stray hairs, one length | thin at the edge, lie with the jaw, draw together under the chin |
| Clothes in the air, inside each other | wind lifted tails up to 46 degrees; sleeves stood 5 cm off the arm; hanging parts were never kept apart; each point was pushed alone | see the numbers below |
| Fountains and props alike | one of each | 8 fountains and wells, 5 benches, 4 stall roofs, 4 trades, 3 boards, 3 lamp posts |

## Clothes, measured on posed people (before -> after)

| | coat | skirt and apron |
|---|---|---|
| off plumb in a breeze | 12.4 -> 6.4 deg | 11.5 -> 4.6 deg |
| cloth inside other cloth, standing | about 18% -> 0.4%* | about 48% -> 0.2%* |

\* The first measure also counted boots and shoes and could not tell some pieces apart, so the "before" is only a rough guide.

## Speed
Scripts in the biggest town 6.2 -> 5.1 ms a frame (headless, side by side with 1.4.0). The graphics card's share is NOT measured yet.

## Not seen in a game window yet
All of 1.5.2: the card was in use by the developer's game. Shapes of clothes, beards, fountains and benches were drawn on the processor instead (Blender).

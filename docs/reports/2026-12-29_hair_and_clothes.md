# Hair and clothes, up close (0.23.0-alpha, 2026-12-29)

Developer: "fix hair and clothes... I want them realist, look for them in detail, what do they differ from AAA games?"

## What was different from AAA games, and what was done

| In AAA games | We had | Now |
|---|---|---|
| Strands you can follow, fading to nothing at their edges | every lock cut out hard: flat ribbons with blunt ends | the strand pictures are drawn anew (hairs run together in strands, strands in locks); near you hair is drawn twice, the solid middle and then the thin edge, which fades |
| Big locks first, then small ones, then a few stray hairs | every strip combed by itself: straw | neighbours follow the leading strand of their lock and draw together towards the tip |
| No scalp shows; a hairline that thins out | bald crown and partings, square roots | hair over the crown, roots that come out one by one, short fine hairs along the hairline |
| Shine that breaks from strand to strand, shadow inside the hair | a dull surface, and one brown that came out orange | two gleams shifted by strand, each strand rounded; how deep every point lies in the hair is baked in |
| Hair lies on collar and coat | combed over the naked body: a coat swallowed it | lifted clear of whatever is worn, lock by lock; and clear of the skull on heads of other shapes |
| Folds where a body bends | cloth draped once over a still dummy: coats like balloons | rings at elbow and knee, pulls from the armpit, gathers at the waist, long folds down sleeves and legs, baked from a mesh 4 times finer |
| Cloth has thickness | single sheets, as thin as paper | every open edge is turned in, 2.6 mm thick |
| Patterns at the size of real ones | stripes 6 cm apart, flowers of 4 cm, damask of 14 cm | stripes about 2 cm, sprigs under 1 cm, damask tone on tone; too fine to see = its mean colour, no flicker |
| Sewing you only see close by | white rope along every edge and round every button | relief and shadow; thread a third of a millimetre in the cloth's own dye, within 5 m |
| Colour that has lived | one flat dye | uneven dye, faded where the sky reaches, rubbed edges, darker in the folds |

## What AAA games still do that we don't
- Hair simulated strand by strand (only the newest PC games, only for a few heads). Ours stirs in the wind and swings as a tail.
- Folds that change while a joint bends ("wrinkle maps"). Ours are there all the time.
- Hand-sculpted heroes: weeks of an artist for one coat.

## How it was looked at while the developer's game was running
The graphics card stayed his: `vk_swiftshader` (it comes with Edge) is a graphics driver that runs on the processor alone.
With `VK_ICD_FILENAMES` / `VK_DRIVER_FILES` pointing at its `.json`, and the fallbacks of `rendering_device` off in an
`override.cfg`, Godot draws the real shaders with it: `tests/probe_wear.gd`, 3 frames, about a minute a picture. It says
nothing about speed.

## Cost
**Frame rate on a real graphics card: NOT measured** (the developer was playing). To do: `probe_smooth.gd` and `probe_base.gd` in
the biggest town, this version against 0.22.4.

Known: a person near you has 13 to 18% more points (cloth edges, more hair), and their hair is one more draw within about 11 m; a full
beard has a fifth fewer triangles. Further off people use the light copies as before. Making one person on a worker thread:
the same as before within the noise, except long loose hair over a coat, about 170 ms instead of 100 (both measured while other
programs ran). `people.bin` 41 -> 47 MB.

## Seen and left
- Coat sleeves are still a little full at the shoulder.
- The strips of a beard can be told apart on the cheeks very close up.

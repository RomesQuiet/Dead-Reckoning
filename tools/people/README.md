# How the people are made

Nothing in this folder ships with the game. It turns free source material into three things the game reads:
`assets/people/people.bin` (bodies, clothes, hair, beards: 112 pieces), `assets/people/motion.bin` (379 motions) and
`assets/textures/people/*`. The look of one person is put together in the game itself (`csharp/Sim/People.cs`,
`src/view/people/looks.gd`), and `csharp/Sim/Motion.cs` moves them.

**Rule: only sources that may be used in a game that is sold, with nothing to pay** (`assets/people/LICENSE.txt`).

## You need
- Blender 5.1 (free). Its own Python has numpy and OpenImageIO: use that one, nothing to install.
- MakeHuman's data (CC0): the `mpfb2` source and MakeHuman's `data` folder, side by side in one folder. Point
  `DR_PEOPLE_SRC` at it.
- Fabric photos from Poly Haven (CC0), Rocketbox `.fbx` animations (MIT), Mesh2Motion `.glb` (CC0).

## The steps (each writes into a work folder, `<bake>` below)
| Step | Command | Makes |
|---|---|---|
| Bodies | `blender -b --factory-startup --python bake_body.py -- <bake>` | bodies, faces, sliders, expressions, eyes |
| Clothes | `blender -b --factory-startup --python wardrobe.py -- <bake> m shirt,coat,...` (and `f`) | each garment sewn, draped by cloth physics, boiled down |
| Hair | `blender -b --factory-startup --python bake_hair.py -- <bake> <work>` | every hairstyle as cards of strands laid over the skull (`hair_cards.py` draws the strands) |
| Beards | `blender -b --factory-startup --python bake_beards.py -- <bake> <work>` | beards and moustaches as cards of strands, the ribbon |
| Motions 1 | `blender -b --factory-startup --python read_fbx.py -- <fbx folder> <npz folder> 0 1` | Rocketbox clips as plain numbers |
| Motions 2 | `python bake_motion.py <npz folder> <mesh2motion folder> assets/people` | `motion.bin` on our skeleton, feet planted (`clips.json` = which clips, under which names) |
| Pictures | `python bake_textures.py <bake> <fabrics> <out>` | skin, folds, weaves, hair, eyes -> `assets/textures/people` |
| Pack | `python pack.py raw <bake> <work>`, then Godot `--script lods.gd -- <work>`, then `python pack.py final <bake> <work> assets/people` | `people.bin` with its lighter copies for far away |

## Good to know
- Units are metres, Y up, a person faces +Z. Bones rest at no rotation, so any body can wear any motion.
- Every point of a garment remembers the three nearest points of the body: change the body and the clothes follow.
- What lies under another layer is left out or pressed flat (`People.cs`, `Covers` / `Press`), so nothing pokes through.
- OpenImageIO multiplies colour by alpha when it reads a picture: ask for `oiio:UnassociatedAlpha`, or colours come out
  dark and washed.
- See the result without a world: `tests/probe_look.gd` (crowd, faces, women, close0.., maker, `moves:clip+clip`) and `tests/probe_hair.gd` (every hairstyle and beard).

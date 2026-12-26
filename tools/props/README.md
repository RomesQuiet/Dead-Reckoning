# Props, plants, ground and walls from photographs (all Poly Haven, CC0)

| Tool | Makes | List |
|---|---|---|
| `sheet.py` | an overview picture of downloaded models, with sizes and triangles, to choose from | - |
| `convert.py` | `assets/models/props/*.glb` + `assets/textures/props/*` + `data/props.json`: slimmed, turned, one material each | `list.json` |
| `branches.py` | `assets/textures/baked/leaves_*.png`, `tufts.png`, `wildflowers.png`: real branches, grass clumps and flowers photographed on nothing | in the file |
| `../surfaces.py` | the ground and wall picture arrays in `assets/textures/baked/` | `../surfaces.json` |
| `../clouds.py` | `clouds.png`, the clouds' own noise (made by us) | - |

Run them with Blender's Python (`../people/README.md`). After a new picture check its `.import` file: `compress/mode=2`,
`compress/high_quality=true`, `mipmaps/generate=true`. Godot's default (no compression, no mipmaps) takes four times the
video memory and shimmers in the distance.

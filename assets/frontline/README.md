# Frontline asset pack

This is a procedural, original low-poly asset pack for the dense military
arena described in the project brief. It covers playable buildings, cover,
trenches, checkpoint pieces and environmental props. It contains no vehicle or
armour model.

## Generate the production files

The generator creates real PNGs (not base64 placeholders), OBJ geometry and
matching MTL files. It is deterministic and can be run again after source
changes.

```powershell
$blender = 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe'
& $blender --background --factory-startup --python assets/frontline/source/generate_frontline_assets.py
python tools/validate_frontline_assets.py
```

Output:

- `models/*.obj` — one importable mesh per asset;
- `models/*.mtl` — material assignment that references `frontline_atlas.png`;
- `models/frontline_atlas.png` — shared procedural texture atlas;
- `previews/frontline_showcase.png` — render for visual review;
- `frontline_assets.blend` — editable Blender source scene.

The source script is designed for headless Blender 5.x. It constructs both the
geometry and the atlas image through the Blender Python API; no third-party
models or image downloads are used.

Read [IMPORT_TO_ROBLOX.md](IMPORT_TO_ROBLOX.md) before importing the results.

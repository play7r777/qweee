# zxccz — Frontline assets

Rojo project with a reproducible Blender asset pipeline for a large military
forest arena. The asset pack is original, performance-oriented and contains no
tank, armour or similar vehicle model.

## Included generated assets

- Buildings: village house, ruined house, corner shop, garage, warehouse,
  rural shed and industrial silo.
- Combat space: wooden barricade, sandbag wall, concrete barrier, trench,
  watchtower and checkpoint.
- Props: crate stack, barrels, rubble, utility pole, dead tree, burned car,
  repeated fence segment and a forest pine.
- Inventory: 3D AK-74, M4A1, Glock 17, M24, RPK and RPG-7 models, plus 5.56,
  7.62, 9mm and RPG projectile models with shared atlas materials.

Each has an OBJ, an MTL and the common `frontline_atlas.png` material texture.
The exact inventory and gameplay tags live in
`src/shared/AssetCatalog.luau`.

The playable PvP systems, controls, authority boundaries and project layout
are documented in [GAMEPLAY.md](GAMEPLAY.md).

## Generate or update assets

```powershell
$blender = 'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe'
& $blender --background --factory-startup --python assets/frontline/source/generate_frontline_assets.py
python tools/validate_frontline_assets.py
```

This also writes a visual-review render to
`assets/frontline/previews/frontline_showcase.png` and the editable Blender
scene to `assets/frontline/frontline_assets.blend`.

## Roblox Studio handoff

Build the project, then import all OBJ files from `assets/frontline/models`
with their MTL and PNG alongside them. Move the imported results, with their
generated names untouched, to `ReplicatedStorage/AssetTemplates`.

`AssetLibrary` resolves the templates from that folder and applies a material
name-based colour fallback if a texture is absent or still processing. The full
procedure is in [assets/frontline/IMPORT_TO_ROBLOX.md](assets/frontline/IMPORT_TO_ROBLOX.md).

## Audio

The original source WAV effects live in `assets/audio/generated`. Upload them
once to Roblox and paste their ids into `src/shared/Config/AudioConfig.luau`.
Cue routing for guns, reloads, impacts, explosives, drone and footsteps is
already implemented; full details are in
[assets/audio/IMPORT_TO_ROBLOX.md](assets/audio/IMPORT_TO_ROBLOX.md).

## Rojo

```powershell
rojo build -o zxccz.rbxlx
rojo serve
```

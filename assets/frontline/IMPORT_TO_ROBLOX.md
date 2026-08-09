# Roblox Studio import contract

The generated OBJ, MTL and PNG must stay in `assets/frontline/models` together
while importing. Studio resolves `map_Kd frontline_atlas.png` during **Import
3D**; importing an OBJ alone will create an untextured MeshPart.

1. Build the Rojo project, then open it in Studio. It already creates
   `ReplicatedStorage/AssetTemplates`.
2. In Studio choose **Home → Import 3D** and import every OBJ from
   `assets/frontline/models`.
3. Keep the generated name exactly as-is (for example `village_house_01`,
   `weapon_ak74_01` or `bullet_556_01`).
   If Studio makes a Model wrapper, retain that wrapper name.
4. Move every imported object into `ReplicatedStorage/AssetTemplates`.
5. Play-test. `ServerScriptService/Server` reports any missing template.

`src/shared/AssetLibrary.luau` searches that folder case-insensitively and
clones only from it. `CloneOrFallback(assetId)` returns an obvious, correctly
sized coloured block if an asset was not imported yet. `ApplyFallbackColors`
also colours individual untextured MeshParts from their generated material
names (`M_Brick`, `M_Plaster`, `M_Roof`, and so on), so an in-flight/failed
texture upload is readable rather than black or white.

The authoritative map assembly stays server-side: clone assets with
`AssetLibrary.CloneOrFallback`, parent the clone to `Workspace.Map`, and set
collision groups/tags there. Do not put active map instances in
`ReplicatedStorage`; it is a template library only.

Weapon and projectile models are also looked up in `AssetTemplates` by
`WeaponModelFactory` and `VfxController`. They are deliberately templates,
not active gameplay instances.

## Meshes that carry their own texture

Most models share `frontline_atlas.png`. Two do not: `weapon_ak74_01` and
`bullet_556_01` are high-poly generated meshes with a baked texture each
(`weapon_ak74_01.png`, `bullet_556_01.png`), referenced from their own MTL.
Import them exactly like the rest — the file name is what Studio names the
MeshPart, and these are already named after their asset id.

They are also modelled on different axes from the low-poly set: the AK runs
along X with the muzzle at +X, the round along Y with the tip at +Y, while the
code expects the bore and the line of flight to run down -Z. That gap is what
made the AK render flat and side-on with the barrel pointing sideways.

Nothing is corrected by hand at the call site. `src/shared/Config/
AssetOrientation.luau` holds one measured rotation per asset id, and both the
weapon factory and the projectile spawners apply it. **If you re-export either
mesh on a different axis, update that file — not the code.** If a mesh comes out
back-to-front, add 180 to the axis it turns about: Y for a weapon lying
horizontally, X for a projectile.

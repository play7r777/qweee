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

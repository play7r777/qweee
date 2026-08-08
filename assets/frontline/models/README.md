# Generated meshes

Run `../source/generate_frontline_assets.py` through Blender to populate this
directory with the OBJ/MTL models and the shared `frontline_atlas.png` texture.
The generated files are intentionally not hand-edited. Alongside the map props,
the output includes `forest_pine_01`, six usable weapon meshes and the 5.56,
7.62, 9mm and RPG projectile meshes. Import weapon/projectile meshes into
`ReplicatedStorage/AssetTemplates` as well: gameplay automatically uses them
and retains a low-poly fallback until the import finishes.

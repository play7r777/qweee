# Frontline audio handoff

`generated/` contains original WAV effects for all weapon groups, reloads,
bullet impacts, explosions, C4/mines, the FPV drone and footsteps.

1. Run `python source/generate_frontline_audio.py` if the files are absent.
2. Upload each WAV in Roblox Creator Dashboard → Creations → Audio.
3. Paste its returned `rbxassetid://…` value into the matching entry in
   `src/shared/Config/AudioConfig.luau`.

The game already broadcasts the cues and creates spatial sounds. Uploading is
the only required Studio/account action because Roblox does not allow Rojo to
publish audio assets to an account.

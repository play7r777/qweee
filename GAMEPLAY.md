# Frontline Village — playable PvP vertical slice

This project now builds a team-deathmatch arena instead of a static baseplate.
The server constructs `Workspace/Map` at startup: two protected spawn backs,
three combat zones, central trenches/checkpoint, flanking buildings and
distributed hard cover. Generated Blender meshes are used when they have been
imported into `ReplicatedStorage/AssetTemplates`; otherwise the map remains
playable with correctly sized fallback structures.

## Controls

| Control | Action |
| --- | --- |
| Left mouse | Fire; hold for automatic weapons |
| Right mouse | ADS / reduced camera FOV |
| R | Reload |
| G / H | Place / detonate C4 |
| M | Place mine |
| W / S | FPV forward / reverse thrust |
| Mouse | FPV pitch / yaw direction |
| X | Detonate FPV drone |
| F | Launch / park FPV drone |

The initial loadout is AK-74, AR-15, Meshy Glock 17 and Long Range Rifle —
the four weapons backed by real imported meshes. Every one of them fires the
same 5.56 round. Each tool's ammo and reserve are server-controlled replicated
attributes.

## Authority model

The client sends only an action attempt via one `Network/Request` remote:
weapon id, camera origin/direction and a bounded timestamp. The server checks
that the tool is equipped, the character is alive, origin/direction are sane,
timestamps and rate/cooldowns are valid, and that its own ammo/reload/heat state
permits the action. It raycasts ballistic travel, applies the weapon's damage
and headshot multiplier, and broadcasts cosmetic tracers separately.

C4 and mines use the server-side explosion and damage services; both react to bullets and nearby
explosions, while C4 can damage its owner. Mines use reliable proximity checks
after arming. FPV movement remains server-authoritative, with bounded inputs, an armed impact fuse and radial damage: `F` parks the drone in place without detonating it, it can be re-entered after a five-second
cooldown, and its armed fuse detonates on any swept collision after the 0.65-second launch grace period. Bullets and `X` also detonate it; blast falloff can damage the owner.

## Project modules

- `src/server/Services` — arena, match/spawn, security, damage, ballistics,
  projectiles, weapons, explosives and drones.
- `src/client/Controllers` — input, patterned recoil recovery, FPV camera,
  HUD and visual effects.
- `src/shared/Config` — all gameplay balance and arena layout data.

For the Studio mesh import procedure see
[`assets/frontline/IMPORT_TO_ROBLOX.md`](assets/frontline/IMPORT_TO_ROBLOX.md).
`n`n## FPV drone final behavior`n- `F` instantly toggles control of the same live drone. A new drone is blocked for 5 seconds only after actual destruction.`n- `W` / `S` thrust follows the full 3D look vector, including climb/descent from pitch.`n- FPV camera position is locked to the rendered Core mount; only orientation is smoothed.`n

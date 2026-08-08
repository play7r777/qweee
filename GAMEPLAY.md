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
| Q | Launch FPV drone |
| W/S, A/D, E/C | FPV throttle, yaw and pitch |
| Left mouse or X during FPV | Server-validated detonation |

The initial loadout includes AK-74, M4A1, Glock 17, M24, RPK and RPG-7. Each
tool's ammo, reserve and LMG heat are server-controlled replicated attributes.

## Authority model

The client sends only an action attempt via one `Network/Request` remote:
weapon id, camera origin/direction and a bounded timestamp. The server checks
that the tool is equipped, the character is alive, origin/direction are sane,
timestamps and rate/cooldowns are valid, and that its own ammo/reload/heat state
permits the action. It raycasts ballistic travel, applies the weapon's damage
and headshot multiplier, and broadcasts cosmetic tracers separately.

RPGs use a server-owned physical projectile. C4, mines and FPV detonation call
the same server-side explosion and damage services. FPV movement is an
anchored, server-simulated session: the client sends bounded throttle/yaw/pitch
input at a capped rate, while the server enforces speed, collision, lifetime and
signal range.

## Project modules

- `src/server/Services` — arena, match/spawn, security, damage, ballistics,
  projectiles, weapons, explosives and drones.
- `src/client/Controllers` — input, patterned recoil recovery, FPV camera,
  HUD and visual effects.
- `src/shared/Config` — all gameplay balance and arena layout data.

For the Studio mesh import procedure see
[`assets/frontline/IMPORT_TO_ROBLOX.md`](assets/frontline/IMPORT_TO_ROBLOX.md).

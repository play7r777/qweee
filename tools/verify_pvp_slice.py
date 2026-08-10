#!/usr/bin/env python3
"""Fast, dependency-free structural checks for the Frontline PvP slice."""

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


def require(condition: bool, message: str) -> None:
    if not condition:
        print(f"ERROR: {message}", file=sys.stderr)
        raise SystemExit(1)


def main() -> None:
    weapons = read("src/shared/Config/Weapons.luau")
    expected_weapons = {"AK74", "M4A1", "GLOCK17", "M24", "AR15", "GLOCK17_MESHY", "LONGRANGE", "RPG7"}
    weapon_ids = re.findall(r'^\s*([A-Z][A-Z0-9_]*)\s*=\s*{', weapons, re.M)
    require(set(weapon_ids) == expected_weapons, "weapon inventory is incomplete")

    protocol = read("src/shared/NetworkProtocol.luau")
    server = "\n".join(path.read_text(encoding="utf-8") for path in (ROOT / "src/server/Services").glob("*.luau"))
    for action in re.findall(r'^\s*(WeaponFire|WeaponReload|C4Place|C4Detonate|MinePlace|DroneLaunch|DroneExit|DroneInput)\s*=', protocol, re.M):
        require(f"Protocol.{action}" in server, f"network action {action} is not bound server-side")

    required_services = {"ArenaService", "BallisticsService", "DamageService", "DroneService", "ExplosionService", "MatchService", "MineService", "SpawnService", "WeaponService"}
    actual = {path.stem.replace(".luau", "") for path in (ROOT / "src/server/Services").glob("*.luau")}
    require(required_services <= actual, f"missing services: {sorted(required_services - actual)}")

    catalog = read("src/shared/AssetCatalog.luau")
    map_config = read("src/shared/Config/MapConfig.luau")
    placed = set(re.findall(r'Id\s*=\s*"([a-z0-9_]+)"', map_config))
    for asset_id in placed:
        require(f'asset("{asset_id}"' in catalog, f"map refers to unknown asset {asset_id}")

    require("Bounds = Vector3.new(760, 16, 760)" in map_config, "map was not expanded to the forest bounds")
    require("forest_pine_01" in server and 'asset("forest_pine_01"' in catalog, "forest placement is missing")
    require("MuzzleOffset" in weapons and "ProjectileAssetId" in weapons, "weapons are missing 3D muzzle/projectile metadata")
    require("Muzzle" in read("src/server/Services/WeaponService.luau"), "weapon fire does not originate at a muzzle")
    require("BulletImpactMark" in read("src/client/Controllers/VfxController.luau"), "persistent bullet impact VFX is missing")
    drone_config = read("src/shared/Config/DroneConfig.luau")
    drone_service = read("src/server/Services/DroneService.luau")
    require(re.search(r"\s*SpawnCooldown\s*=\s*5\s*,?\s*$", drone_config, re.M) is not None, "drone spawn cooldown is not five seconds")
    require(re.search(r"\s*ToggleCooldown\s*=", drone_config, re.M) is None, "drone config still defines a general toggle cooldown")
    require("nextSpawnAt" in drone_service and "destroyedAt" in drone_service, "drone respawn cooldown is not server-authoritative")
    require("DroneConfig.SpawnCooldown" in drone_service, "drone service does not apply SpawnCooldown after destruction")
    require("ToggleCooldown" not in drone_service, "drone service still applies a general toggle cooldown")
    lifecycle = drone_service[drone_service.index("local function launchOrReenter"):drone_service.index("local function exitControl")]
    ordered = ["local existing = sessions[player]", "beginControl(existing)", "destroySession(existing, player, true)", "nextSpawnAt[player]", chr(34)+"drone.launch"+chr(34), "local session = createDrone(player)", "sessions[player] = session", "session.Core.Touched:Connect", "beginControl(session)"]
    positions = [lifecycle.find(token) for token in ordered]
    require(all(position >= 0 for position in positions) and positions == sorted(positions), "Drone.Toggle lifecycle ordering regressed")
    require("drone.launch" not in drone_service.replace(chr(34)+"drone.launch"+chr(34), ""), "drone launch limiter key is not quoted")
    require("DroneExit" in read("src/server/Services/DroneService.luau"), "drone park/re-entry is missing")
    require("LockFirstPerson" in read("src/client/Controllers/CameraController.luau"), "first-person-only camera is missing")

    print(f"OK: {len(weapon_ids)} weapons, {len(placed)} placed asset types, {len(required_services)} required services")


if __name__ == "__main__":
    main()

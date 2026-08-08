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
    weapon_ids = re.findall(r'^\s*(AK74|M4A1|GLOCK17|M24|RPK|RPG7)\s*=\s*{', weapons, re.M)
    require(set(weapon_ids) == {"AK74", "M4A1", "GLOCK17", "M24", "RPK", "RPG7"}, "weapon inventory is incomplete")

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
    require("ToggleCooldown = 5" in read("src/shared/Config/DroneConfig.luau"), "drone cooldown is not five seconds")
    require("DroneExit" in read("src/server/Services/DroneService.luau"), "drone park/re-entry is missing")
    require("LockFirstPerson" in read("src/client/Controllers/CameraController.luau"), "first-person-only camera is missing")

    print(f"OK: {len(weapon_ids)} weapons, {len(placed)} placed asset types, {len(required_services)} required services")


if __name__ == "__main__":
    main()

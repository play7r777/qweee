#!/usr/bin/env python3
"""Validate the Blender-generated OBJ/MTL/PNG handoff before Studio import."""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODELS = ROOT / "assets" / "frontline" / "models"
EXPECTED = {
    "village_house_01", "village_house_ruined", "corner_shop_01", "garage_01",
    "warehouse_01", "rural_shed_01", "industrial_silo_01", "barricade_wood_01",
    "sandbag_wall_01", "concrete_barrier_01", "trench_segment_01", "watchtower_01",
    "checkpoint_01", "crate_stack_01", "barrel_cluster_01", "rubble_pile_01",
    "utility_pole_01", "dead_tree_01", "burned_car_01", "fence_segment_01",
    "forest_pine_01",
    "weapon_ak74_01", "weapon_m4a1_01", "weapon_glock17_01", "weapon_m24_01",
    "weapon_ar15_meshy_01", "weapon_glock17_meshy_01", "weapon_longrange_meshy_01", "weapon_rpg7_01",
    "bullet_556_01", "bullet_762_01", "bullet_9mm_01", "rocket_rpg7_01",
}


def fail(message: str) -> None:
    print(f"ERROR: {message}", file=sys.stderr)
    raise SystemExit(1)


def main() -> None:
    if not MODELS.is_dir():
        fail(f"Missing generated directory: {MODELS}")
    atlas = MODELS / "frontline_atlas.png"
    if not atlas.is_file() or atlas.stat().st_size < 1024:
        fail("frontline_atlas.png is missing or unexpectedly small")

    actual = {path.stem for path in MODELS.glob("*.obj")}
    if actual != EXPECTED:
        fail(f"OBJ set differs. Missing={sorted(EXPECTED - actual)} extra={sorted(actual - EXPECTED)}")

    for asset_id in sorted(EXPECTED):
        obj_path = MODELS / f"{asset_id}.obj"
        mtl_path = MODELS / f"{asset_id}.mtl"
        if not mtl_path.is_file():
            fail(f"{asset_id}: MTL is missing")
        obj = obj_path.read_text(encoding="utf-8", errors="replace")
        mtl = mtl_path.read_text(encoding="utf-8", errors="replace")
        if f"mtllib {asset_id}.mtl" not in obj:
            fail(f"{asset_id}: OBJ does not point to its MTL")
        if not re.search(r"^vt\s+", obj, re.MULTILINE):
            fail(f"{asset_id}: OBJ has no UVs")
        if not re.search(r"^f\s+", obj, re.MULTILINE):
            fail(f"{asset_id}: OBJ has no faces")
        texture_match = re.search(r"^map_Kd\s+(.+)$", mtl, re.MULTILINE)
        if not texture_match:
            fail(f"{asset_id}: MTL does not reference a texture")
        texture_path = MODELS / texture_match.group(1).strip()
        if not texture_path.is_file():
            fail(f"{asset_id}: referenced texture is missing: {texture_path.name}")
        print(f"OK {asset_id}")
    print(f"Validated {len(EXPECTED)} OBJ/MTL assets and the shared atlas.")


if __name__ == "__main__":
    main()

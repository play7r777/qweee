"""Headless Blender generator for the original Frontline Roblox asset pack.

Run from the repository root with:
  blender --background --factory-startup --python assets/frontline/source/generate_frontline_assets.py

Every asset is constructed from low-poly primitives, uses one shared hand-made
texture atlas and is exported as OBJ + MTL.  Geometry is centred on X/Y and its
lowest vertex is exactly Z=0, so Studio imports have a predictable pivot.
"""

from __future__ import annotations

import math
import os
import random
from pathlib import Path
from typing import Callable

import bpy
from mathutils import Vector


SEED = 30241
random.seed(SEED)
THIS_FILE = Path(__file__).resolve()
PACK_ROOT = THIS_FILE.parents[1]
OUTPUT_ROOT = Path(os.environ.get("FRONTLINE_OUTPUT", str(PACK_ROOT))).resolve()
MODELS = OUTPUT_ROOT / "models"
PREVIEWS = OUTPUT_ROOT / "previews"
ATLAS_PATH = MODELS / "frontline_atlas.png"
BLEND_PATH = OUTPUT_ROOT / "frontline_assets.blend"

ATLAS_SIZE = 768
ATLAS_GRID = 4
TILES: dict[str, tuple[tuple[float, float, float], str]] = {
    "Plaster": ((0.50, 0.44, 0.31), "plaster"),
    "Brick": ((0.48, 0.20, 0.13), "brick"),
    "Roof": ((0.28, 0.10, 0.055), "roof"),
    "Wood": ((0.34, 0.19, 0.075), "wood"),
    "Metal": ((0.22, 0.27, 0.25), "metal"),
    "Concrete": ((0.43, 0.43, 0.39), "concrete"),
    "Window": ((0.035, 0.085, 0.105), "window"),
    "Sandbag": ((0.40, 0.33, 0.20), "sandbag"),
    "Asphalt": ((0.10, 0.10, 0.09), "asphalt"),
    "Dirt": ((0.25, 0.17, 0.095), "dirt"),
    "Foliage": ((0.18, 0.25, 0.10), "foliage"),
    "Char": ((0.055, 0.050, 0.042), "char"),
    "Brass": ((0.56, 0.37, 0.09), "brass"),
    "Camo": ((0.16, 0.24, 0.12), "camo"),
    "Rubber": ((0.07, 0.075, 0.06), "rubber"),
    "Warning": ((0.72, 0.26, 0.04), "warning"),
}
TILE_ORDER = list(TILES)
TILE_INDEX = {key: index for index, key in enumerate(TILE_ORDER)}
MATERIALS: dict[str, bpy.types.Material] = {}


def ensure_dirs() -> None:
    MODELS.mkdir(parents=True, exist_ok=True)
    PREVIEWS.mkdir(parents=True, exist_ok=True)


def clear_scene() -> None:
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for datablocks in (bpy.data.meshes, bpy.data.materials, bpy.data.images, bpy.data.curves):
        for block in list(datablocks):
            if block.users == 0:
                datablocks.remove(block)


def tile_pixel(base: tuple[float, float, float], kind: str, x: int, y: int, width: int) -> tuple[float, float, float]:
    """Small procedural patterns make the shared texture legible in Studio."""
    noise = (math.sin(x * 1.71 + y * 2.41) + math.sin(x * 0.27 - y * 0.63)) * 0.018
    line = 0.0
    if kind == "brick":
        row = y // 18
        mortar_y = y % 18 < 2
        mortar_x = (x + (row % 2) * 15) % 30 < 2
        line = -0.15 if mortar_y or mortar_x else 0.0
    elif kind == "roof":
        line = -0.10 if y % 14 < 2 else 0.02
    elif kind in {"wood", "metal"}:
        line = 0.06 * math.sin(x * 0.34) + (-0.09 if x % 28 < 2 else 0.0)
    elif kind == "concrete":
        line = 0.025 * math.sin((x + y) * 0.7)
    elif kind == "window":
        line = 0.05 * math.sin((x + y) * 0.11)
    elif kind == "asphalt":
        line = 0.02 * math.sin(x * 0.8) * math.sin(y * 0.5)
    elif kind == "foliage":
        line = 0.04 * math.sin(x * 0.9) * math.cos(y * 0.7)
    elif kind == "brass":
        line = 0.04 * math.sin(x * 0.22) + (-0.05 if x % 36 < 2 else 0.0)
    elif kind == "camo":
        blotch = math.sin(x * 0.14 + y * 0.07) + math.cos(x * 0.06 - y * 0.18)
        line = -0.10 if blotch > 0.72 else (0.06 if blotch < -0.72 else 0.0)
    elif kind == "rubber":
        line = 0.015 * math.sin(x * 0.7) * math.sin(y * 0.6)
    elif kind == "warning":
        line = -0.34 if (x + y) % 42 < 12 else 0.0
    elif kind == "char":
        line = 0.03 * math.sin(x * 0.5 + y * 0.8)
    shade = noise + line
    return tuple(max(0.0, min(1.0, channel + shade)) for channel in base)


def make_atlas() -> bpy.types.Image:
    image = bpy.data.images.new("frontline_atlas", width=ATLAS_SIZE, height=ATLAS_SIZE, alpha=False)
    image.colorspace_settings.name = "sRGB"
    pixels = [0.0] * (ATLAS_SIZE * ATLAS_SIZE * 4)
    cell = ATLAS_SIZE // ATLAS_GRID
    for index, name in enumerate(TILE_ORDER):
        base, kind = TILES[name]
        tx = (index % ATLAS_GRID) * cell
        ty = (index // ATLAS_GRID) * cell
        for local_y in range(cell):
            for local_x in range(cell):
                r, g, b = tile_pixel(base, kind, local_x, local_y, cell)
                pixel = ((ty + local_y) * ATLAS_SIZE + (tx + local_x)) * 4
                pixels[pixel : pixel + 4] = (r, g, b, 1.0)
    image.pixels.foreach_set(pixels)
    image.filepath_raw = str(ATLAS_PATH)
    image.file_format = "PNG"
    image.save()
    return image


def material_for(tile: str, image: bpy.types.Image) -> bpy.types.Material:
    material = bpy.data.materials.new(f"M_{tile}")
    material.use_nodes = True
    nodes = material.node_tree.nodes
    nodes.clear()
    output = nodes.new("ShaderNodeOutputMaterial")
    bsdf = nodes.new("ShaderNodeBsdfPrincipled")
    texture = nodes.new("ShaderNodeTexImage")
    texture.image = image
    bsdf.inputs["Roughness"].default_value = 0.84 if tile != "Window" else 0.28
    if tile == "Window":
        bsdf.inputs["Metallic"].default_value = 0.15
    material.node_tree.links.new(texture.outputs["Color"], bsdf.inputs["Base Color"])
    material.node_tree.links.new(bsdf.outputs["BSDF"], output.inputs["Surface"])
    MATERIALS[tile] = material
    return material


def remap_uvs(obj: bpy.types.Object, tile: str) -> None:
    mesh = obj.data
    if not isinstance(mesh, bpy.types.Mesh):
        return
    uv_layer = mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    index = TILE_INDEX[tile]
    tx = index % ATLAS_GRID
    ty = index // ATLAS_GRID
    for loop in mesh.loops:
        uv = uv_layer.data[loop.index].uv
        uv.x = (tx + uv.x) / ATLAS_GRID
        uv.y = (ty + uv.y) / ATLAS_GRID


class Builder:
    def __init__(self, asset_id: str):
        self.asset_id = asset_id
        self.objects: list[bpy.types.Object] = []

    def attach(self, obj: bpy.types.Object, tile: str) -> bpy.types.Object:
        obj.name = f"{self.asset_id}_{tile}_{len(self.objects):02d}"
        obj.data.materials.append(MATERIALS[tile])
        remap_uvs(obj, tile)
        self.objects.append(obj)
        return obj

    def cube(
        self,
        tile: str,
        location: tuple[float, float, float],
        size: tuple[float, float, float],
        rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> bpy.types.Object:
        bpy.ops.mesh.primitive_cube_add(location=location, rotation=rotation)
        obj = bpy.context.object
        obj.dimensions = size
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        return self.attach(obj, tile)

    def cylinder(
        self,
        tile: str,
        location: tuple[float, float, float],
        radius: float,
        depth: float,
        vertices: int = 10,
        rotation: tuple[float, float, float] = (0.0, 0.0, 0.0),
    ) -> bpy.types.Object:
        bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location, rotation=rotation)
        return self.attach(bpy.context.object, tile)

    def cone(
        self,
        tile: str,
        location: tuple[float, float, float],
        radius1: float,
        radius2: float,
        depth: float,
        vertices: int = 8,
    ) -> bpy.types.Object:
        bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius1, radius2=radius2, depth=depth, location=location)
        return self.attach(bpy.context.object, tile)

    def gable(self, tile: str, width: float, depth: float, base_z: float, ridge_height: float) -> bpy.types.Object:
        hw, hd = width / 2, depth / 2
        vertices = [(-hw, -hd, 0), (hw, -hd, 0), (0, -hd, ridge_height), (-hw, hd, 0), (hw, hd, 0), (0, hd, ridge_height)]
        faces = [(0, 1, 2), (3, 5, 4), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
        mesh = bpy.data.meshes.new(f"{self.asset_id}_gable_mesh")
        mesh.from_pydata(vertices, [], faces)
        mesh.update()
        obj = bpy.data.objects.new(f"{self.asset_id}_gable", mesh)
        bpy.context.collection.objects.link(obj)
        obj.location.z = base_z
        self.attach(obj, tile)
        # prism meshes do not have primitive UVs, so project a simple tile mapping.
        uv_layer = mesh.uv_layers.active
        for loop in mesh.loops:
            vertex = mesh.vertices[loop.vertex_index].co
            uv_layer.data[loop.index].uv = ((vertex.x / width) + 0.5, vertex.z / max(ridge_height, 0.01))
        remap_uvs(obj, tile)
        return obj

    def beam(self, tile: str, start: tuple[float, float, float], end: tuple[float, float, float], radius: float = 0.12) -> bpy.types.Object:
        start_vector = Vector(start)
        end_vector = Vector(end)
        direction = end_vector - start_vector
        obj = self.cylinder(tile, tuple((start_vector + end_vector) / 2), radius, direction.length, vertices=8)
        obj.rotation_euler = direction.to_track_quat("Z", "Y").to_euler()
        return obj

    def finish(self) -> bpy.types.Object:
        bpy.ops.object.select_all(action="DESELECT")
        for obj in self.objects:
            obj.select_set(True)
            bpy.context.view_layer.objects.active = obj
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        bpy.context.view_layer.objects.active = self.objects[0]
        bpy.ops.object.join()
        asset = bpy.context.object
        asset.name = self.asset_id
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        vertices = asset.data.vertices
        min_x, max_x = min(v.co.x for v in vertices), max(v.co.x for v in vertices)
        min_y, max_y = min(v.co.y for v in vertices), max(v.co.y for v in vertices)
        min_z = min(v.co.z for v in vertices)
        for vertex in vertices:
            vertex.co.x -= (min_x + max_x) / 2
            vertex.co.y -= (min_y + max_y) / 2
            vertex.co.z -= min_z
        asset.data.update()
        return asset


def add_window(builder: Builder, x: float, y: float, z: float, width: float = 1.35, height: float = 1.45, facing_y: bool = True) -> None:
    if facing_y:
        builder.cube("Window", (x, y, z), (width, 0.08, height))
        builder.cube("Wood", (x - width / 2 - 0.08, y, z), (0.12, 0.15, height + 0.22))
        builder.cube("Wood", (x + width / 2 + 0.08, y, z), (0.12, 0.15, height + 0.22))
        builder.cube("Wood", (x, y, z + height / 2 + 0.08), (width + 0.3, 0.15, 0.12))
    else:
        builder.cube("Window", (x, y, z), (0.08, width, height))
        builder.cube("Wood", (x, y - width / 2 - 0.08, z), (0.15, 0.12, height + 0.22))
        builder.cube("Wood", (x, y + width / 2 + 0.08, z), (0.15, 0.12, height + 0.22))
        builder.cube("Wood", (x, y, z + height / 2 + 0.08), (0.15, width + 0.3, 0.12))


def make_village_house() -> bpy.types.Object:
    b = Builder("village_house_01")
    b.cube("Concrete", (0, 0, 0.22), (10.8, 8.8, 0.44))
    b.cube("Wood", (0, 0, 0.50), (10.0, 8.0, 0.16))
    b.cube("Plaster", (-5.0, 0, 3.65), (0.36, 8.0, 6.3))
    b.cube("Plaster", (5.0, 0, 3.65), (0.36, 8.0, 6.3))
    b.cube("Plaster", (0, 3.82, 3.65), (10.0, 0.36, 6.3))
    b.cube("Plaster", (-3.6, -3.82, 2.0), (2.7, 0.36, 3.4))
    b.cube("Plaster", (3.6, -3.82, 2.0), (2.7, 0.36, 3.4))
    b.cube("Plaster", (0, -3.82, 5.45), (10.0, 0.36, 2.0))
    b.cube("Wood", (-1.1, -3.95, 1.6), (0.16, 0.28, 3.1))
    b.cube("Wood", (1.1, -3.95, 1.6), (0.16, 0.28, 3.1))
    b.cube("Wood", (0, -3.95, 3.1), (2.35, 0.28, 0.16))
    add_window(b, -3.35, -4.02, 2.25)
    add_window(b, 3.35, -4.02, 2.25)
    add_window(b, -3.2, -4.02, 5.45, 1.15, 1.2)
    add_window(b, 3.2, -4.02, 5.45, 1.15, 1.2)
    add_window(b, -5.08, -1.8, 3.0, 1.55, 1.4, False)
    add_window(b, 5.08, 1.5, 4.8, 1.55, 1.4, False)
    b.gable("Roof", 11.1, 9.0, 6.6, 2.6)
    b.cylinder("Concrete", (-3.4, 1.6, 8.4), 0.38, 3.1, 8)
    return b.finish()


def make_ruined_house() -> bpy.types.Object:
    b = Builder("village_house_ruined")
    b.cube("Concrete", (0, 0, 0.22), (10.8, 8.8, 0.44))
    b.cube("Plaster", (-4.8, 0.7, 2.55), (0.44, 6.8, 4.7))
    b.cube("Brick", (4.8, 1.1, 2.15), (0.44, 5.9, 3.9))
    b.cube("Brick", (-1.8, 3.8, 1.7), (5.7, 0.44, 2.9))
    b.cube("Plaster", (3.2, 3.8, 2.55), (3.0, 0.44, 4.6))
    b.cube("Brick", (-3.2, -3.8, 1.5), (2.7, 0.44, 2.6))
    b.cube("Plaster", (3.5, -3.8, 1.35), (2.5, 0.44, 2.3))
    b.cube("Roof", (-1.2, 0.1, 4.1), (6.4, 4.0, 0.32), (math.radians(15), math.radians(-8), math.radians(12)))
    b.cube("Roof", (2.7, -1.9, 2.1), (4.3, 1.0, 0.28), (math.radians(68), math.radians(8), math.radians(-18)))
    for index in range(11):
        b.cube(
            "Concrete" if index % 2 else "Brick",
            (random.uniform(-4.2, 4.2), random.uniform(-3.6, 3.6), random.uniform(0.22, 0.58)),
            (random.uniform(0.35, 1.05), random.uniform(0.3, 0.85), random.uniform(0.25, 0.55)),
            (random.random(), random.random(), random.random()),
        )
    return b.finish()


def make_corner_shop() -> bpy.types.Object:
    b = Builder("corner_shop_01")
    b.cube("Concrete", (0, 0, 0.2), (12.6, 8.6, 0.4))
    b.cube("Brick", (-5.7, 0, 3.0), (0.45, 8.0, 5.6))
    b.cube("Brick", (5.7, 0, 3.0), (0.45, 8.0, 5.6))
    b.cube("Brick", (0, 3.75, 3.0), (11.8, 0.45, 5.6))
    b.cube("Plaster", (0, -3.75, 5.0), (11.8, 0.45, 1.5))
    b.cube("Brick", (-5.0, -3.75, 2.45), (1.2, 0.45, 3.7))
    b.cube("Brick", (5.0, -3.75, 2.45), (1.2, 0.45, 3.7))
    b.cube("Window", (-2.8, -3.98, 2.55), (3.1, 0.08, 2.6))
    b.cube("Window", (2.8, -3.98, 2.55), (3.1, 0.08, 2.6))
    b.cube("Wood", (0, -3.98, 1.6), (0.15, 0.28, 3.1))
    b.cube("Wood", (-1.0, -3.98, 3.1), (2.1, 0.28, 0.16))
    b.cube("Wood", (1.0, -3.98, 3.1), (2.1, 0.28, 0.16))
    b.cube("Metal", (0, -4.65, 4.4), (11.0, 1.4, 0.22), (math.radians(8), 0, 0))
    b.cube("Roof", (0, 0, 5.85), (12.5, 8.7, 0.42))
    return b.finish()


def make_garage() -> bpy.types.Object:
    b = Builder("garage_01")
    b.cube("Concrete", (0, 0, 0.18), (10.4, 8.4, 0.36))
    b.cube("Concrete", (-4.8, 0, 2.4), (0.45, 7.8, 4.5))
    b.cube("Concrete", (4.8, 0, 2.4), (0.45, 7.8, 4.5))
    b.cube("Concrete", (0, 3.65, 2.4), (10.0, 0.45, 4.5))
    b.cube("Metal", (0, -3.85, 4.1), (10.0, 0.22, 0.6))
    for z in (0.8, 1.35, 1.9, 2.45, 3.0, 3.55):
        b.cube("Metal", (0, -3.88, z), (8.7, 0.10, 0.44))
    b.cube("Metal", (0, 0, 4.9), (10.6, 8.5, 0.28))
    return b.finish()


def make_warehouse() -> bpy.types.Object:
    b = Builder("warehouse_01")
    b.cube("Concrete", (0, 0, 0.22), (16.8, 12.8, 0.44))
    b.cube("Metal", (-7.8, 0, 4.0), (0.42, 12.0, 7.5))
    b.cube("Metal", (7.8, 0, 4.0), (0.42, 12.0, 7.5))
    b.cube("Metal", (0, 5.8, 4.0), (16.0, 0.42, 7.5))
    b.cube("Metal", (-6.0, -5.8, 3.4), (3.0, 0.42, 6.3))
    b.cube("Metal", (6.0, -5.8, 3.4), (3.0, 0.42, 6.3))
    b.cube("Concrete", (0, -5.8, 6.8), (16.0, 0.42, 1.9))
    b.gable("Roof", 17.0, 13.0, 7.65, 2.8)
    for x in (-5.0, 0.0, 5.0):
        add_window(b, x, 6.05, 4.3, 2.0, 1.2)
    return b.finish()


def make_rural_shed() -> bpy.types.Object:
    b = Builder("rural_shed_01")
    b.cube("Dirt", (0, 0, 0.12), (9.8, 7.8, 0.24))
    for x in (-4.1, -2.7, -1.3, 0, 1.3, 2.7, 4.1):
        b.cube("Wood", (x, 3.3, 2.1), (0.95, 0.20, 4.0))
    for y in (-2.6, -1.3, 0, 1.3, 2.6):
        b.cube("Wood", (-4.5, y, 2.1), (0.20, 0.95, 4.0))
        b.cube("Wood", (4.5, y, 2.1), (0.20, 0.95, 4.0))
    b.cube("Wood", (-3.2, -3.3, 2.0), (1.5, 0.2, 3.8))
    b.cube("Wood", (3.2, -3.3, 2.0), (1.5, 0.2, 3.8))
    b.gable("Roof", 10.0, 8.0, 4.0, 2.2)
    return b.finish()


def make_industrial_silo() -> bpy.types.Object:
    b = Builder("industrial_silo_01")
    b.cylinder("Concrete", (0, 0, 0.28), 3.7, 0.56, 12)
    b.cylinder("Metal", (0, 0, 5.0), 2.9, 9.0, 12)
    b.cone("Metal", (0, 0, 10.2), 2.9, 0.35, 2.2, 12)
    b.cylinder("Metal", (3.4, -1.2, 2.7), 0.34, 5.0, 8)
    b.beam("Metal", (2.0, -0.3, 5.0), (3.4, -1.2, 5.0), 0.28)
    b.cube("Metal", (-3.4, 0.0, 1.5), (1.2, 1.5, 0.25))
    return b.finish()


def make_barricade() -> bpy.types.Object:
    b = Builder("barricade_wood_01")
    for x in (-2.4, -0.8, 0.8, 2.4):
        b.cube("Wood", (x, 0, 1.65), (0.32, 0.30, 3.3), (0, math.radians(6 if x < 0 else -6), 0))
    for z, angle in ((0.9, 0.12), (1.65, -0.10), (2.4, 0.08)):
        b.cube("Wood", (0, -0.15, z), (6.1, 0.26, 0.45), (0, angle, 0))
    b.cube("Sandbag", (0, 0.45, 0.36), (5.8, 0.9, 0.55))
    return b.finish()


def make_sandbags() -> bpy.types.Object:
    b = Builder("sandbag_wall_01")
    for row, z in ((0, 0.36), (1, 0.95)):
        count = 5 if row == 0 else 4
        offset = 0.0 if row == 0 else 0.62
        for index in range(count):
            b.cube("Sandbag", (-2.5 + index * 1.25 + offset, 0, z), (1.16, 0.78, 0.62), (0, 0, math.radians((index % 2) * 5 - 2)))
    return b.finish()


def make_concrete_barrier() -> bpy.types.Object:
    b = Builder("concrete_barrier_01")
    b.cube("Concrete", (0, 0, 0.38), (6.4, 1.25, 0.75))
    b.cube("Concrete", (0, 0.18, 1.05), (5.6, 0.85, 0.7))
    for x in (-2.3, 2.3):
        b.cube("Concrete", (x, 0, 1.62), (0.45, 0.72, 0.45))
    return b.finish()


def make_trench() -> bpy.types.Object:
    b = Builder("trench_segment_01")
    b.cube("Dirt", (0, 0, 0.18), (12.0, 7.0, 0.36))
    b.cube("Dirt", (0, -2.55, 1.05), (12.0, 1.8, 1.75))
    b.cube("Dirt", (0, 2.55, 1.05), (12.0, 1.8, 1.75))
    b.cube("Wood", (0, -1.65, 1.1), (11.2, 0.22, 1.4))
    b.cube("Wood", (0, 1.65, 1.1), (11.2, 0.22, 1.4))
    for x in (-4.4, -2.2, 0, 2.2, 4.4):
        b.cube("Wood", (x, 0, 0.35), (0.22, 3.1, 0.22))
    return b.finish()


def make_watchtower() -> bpy.types.Object:
    b = Builder("watchtower_01")
    for x in (-2.1, 2.1):
        for y in (-2.1, 2.1):
            b.cube("Wood", (x, y, 4.2), (0.35, 0.35, 8.4), (math.radians(2 * (1 if y > 0 else -1)), 0, math.radians(2 * (1 if x > 0 else -1))))
    b.cube("Wood", (0, 0, 7.8), (5.2, 5.2, 0.32))
    b.cube("Wood", (0, 0, 8.7), (5.5, 5.5, 0.24))
    for x in (-2.4, 2.4):
        b.cube("Wood", (x, 0, 9.45), (0.18, 5.2, 1.5))
    for y in (-2.4, 2.4):
        b.cube("Wood", (0, y, 9.45), (5.2, 0.18, 1.5))
    for z in (1.2, 2.2, 3.2, 4.2, 5.2, 6.2):
        b.cube("Wood", (0, -2.35, z), (1.2, 0.18, 0.16))
    b.gable("Roof", 6.1, 6.1, 10.1, 1.6)
    return b.finish()


def make_checkpoint() -> bpy.types.Object:
    b = Builder("checkpoint_01")
    b.cube("Asphalt", (0, 0, 0.12), (12.2, 4.8, 0.24))
    for x in (-4.8, 4.8):
        b.cube("Concrete", (x, 0, 0.7), (0.75, 0.75, 1.3))
        b.cylinder("Metal", (x, 0, 2.25), 0.18, 2.0, 8)
    b.cube("Metal", (0, 0, 3.15), (10.3, 0.24, 0.24))
    b.cube("Metal", (0, -1.65, 1.4), (7.4, 0.18, 0.20), (0, math.radians(-8), 0))
    b.cube("Concrete", (-2.8, 1.55, 0.55), (3.5, 1.2, 1.0))
    b.cube("Concrete", (2.8, 1.55, 0.55), (3.5, 1.2, 1.0))
    return b.finish()


def make_crates() -> bpy.types.Object:
    b = Builder("crate_stack_01")
    b.cube("Wood", (-1.2, 0, 0.8), (2.2, 1.9, 1.6))
    b.cube("Wood", (1.05, 0.25, 0.65), (2.0, 1.7, 1.3))
    b.cube("Wood", (-0.2, 0.1, 2.1), (2.0, 1.7, 1.3))
    for x, y, z, sx, sy in ((-1.2, 0, 0.8, 2.2, 1.9), (1.05, 0.25, 0.65, 2.0, 1.7), (-0.2, 0.1, 2.1, 2.0, 1.7)):
        b.cube("Metal", (x, y - sy / 2 - 0.03, z), (sx * 0.8, 0.08, 0.12))
    return b.finish()


def make_barrels() -> bpy.types.Object:
    b = Builder("barrel_cluster_01")
    for x, y, z, rot in ((-1.0, 0.0, 0.9, 0), (0.8, 0.35, 0.9, 0), (0.0, -0.9, 0.9, 0), (0.0, 0.0, 2.55, 0)):
        b.cylinder("Metal", (x, y, z), 0.62, 1.7, 10, (0, 0, rot))
        b.cylinder("Char", (x, y, z - 0.45), 0.66, 0.08, 10)
        b.cylinder("Char", (x, y, z + 0.45), 0.66, 0.08, 10)
    return b.finish()


def make_rubble() -> bpy.types.Object:
    b = Builder("rubble_pile_01")
    for index in range(18):
        b.cube(
            "Brick" if index % 3 else "Concrete",
            (random.uniform(-2.8, 2.8), random.uniform(-1.8, 1.8), random.uniform(0.18, 1.1)),
            (random.uniform(0.35, 1.2), random.uniform(0.3, 0.8), random.uniform(0.22, 0.62)),
            (random.random(), random.random(), random.random()),
        )
    return b.finish()


def make_utility_pole() -> bpy.types.Object:
    b = Builder("utility_pole_01")
    b.cylinder("Wood", (0, 0, 5.2), 0.24, 10.4, 8)
    b.cube("Wood", (0, 0, 9.4), (5.4, 0.24, 0.24))
    for x in (-2.3, 0, 2.3):
        b.cylinder("Concrete", (x, 0, 9.2), 0.18, 0.35, 8)
    b.beam("Metal", (-2.3, 0, 9.35), (-4.5, -4.5, 7.1), 0.035)
    b.beam("Metal", (2.3, 0, 9.35), (4.5, -4.5, 7.1), 0.035)
    return b.finish()


def make_dead_tree() -> bpy.types.Object:
    b = Builder("dead_tree_01")
    b.cone("Wood", (0, 0, 4.5), 0.55, 0.25, 9.0, 8)
    b.beam("Wood", (0, 0, 5.7), (2.4, 0.8, 8.2), 0.18)
    b.beam("Wood", (0.2, 0, 6.6), (-2.3, -0.5, 8.8), 0.15)
    b.beam("Wood", (-0.1, 0, 4.5), (1.9, -1.2, 6.0), 0.17)
    b.beam("Wood", (1.8, 0.7, 7.6), (3.2, 1.1, 8.7), 0.09)
    b.beam("Wood", (-1.8, -0.4, 8.3), (-3.1, -0.5, 9.3), 0.08)
    return b.finish()


def make_burned_car() -> bpy.types.Object:
    b = Builder("burned_car_01")
    b.cube("Char", (0, 0, 0.7), (6.4, 3.2, 1.3))
    b.cube("Char", (-0.4, 0, 1.8), (3.2, 3.0, 1.15))
    b.cube("Window", (-0.35, -1.53, 1.95), (2.0, 0.08, 0.75))
    b.cube("Window", (-0.35, 1.53, 1.95), (2.0, 0.08, 0.75))
    for x in (-2.1, 2.1):
        for y in (-1.6, 1.6):
            b.cylinder("Char", (x, y, 0.65), 0.7, 0.35, 10, (math.radians(90), 0, 0))
            b.cylinder("Metal", (x, y * 1.02, 0.65), 0.34, 0.38, 10, (math.radians(90), 0, 0))
    b.cube("Char", (2.35, 0, 1.6), (1.25, 3.0, 0.9))
    return b.finish()


def make_fence() -> bpy.types.Object:
    b = Builder("fence_segment_01")
    for x in (-3.6, 0, 3.6):
        b.cube("Wood", (x, 0, 1.65), (0.24, 0.24, 3.3))
    for z in (0.8, 1.65, 2.5):
        b.cube("Wood", (0, 0, z), (8.0, 0.18, 0.16))
    for x in (-2.7, -0.9, 0.9, 2.7):
        b.beam("Metal", (x - 0.7, 0.03, 0.45), (x + 0.7, 0.03, 2.9), 0.025)
        b.beam("Metal", (x - 0.7, 0.03, 2.9), (x + 0.7, 0.03, 0.45), 0.025)
    return b.finish()


def make_forest_pine() -> bpy.types.Object:
    """Dense, low-poly pine used many times by the expanded battlefield."""
    b = Builder("forest_pine_01")
    b.cylinder("Wood", (0, 0, 6.5), 0.42, 13.0, 8)
    b.cylinder("Dirt", (0, 0, 0.16), 1.2, 0.32, 10)
    for z, radius, depth in ((4.1, 3.7, 4.4), (6.8, 3.0, 4.2), (9.4, 2.25, 3.9), (11.7, 1.45, 3.5)):
        b.cone("Foliage", (0, 0, z), radius, 0.12, depth, 10)
    return b.finish()


def weapon_barrel(b: Builder, length: float, y: float, z: float, radius: float = 0.10) -> None:
    # Cylinders are Z-aligned by default; rotating them lays the barrel along Y.
    b.cylinder("Metal", (0, y, z), radius, length, 10, (math.radians(90), 0, 0))
    b.cylinder("Char", (0, y - length / 2 - 0.08, z), radius * 1.12, 0.18, 10, (math.radians(90), 0, 0))


def make_weapon_ak74() -> bpy.types.Object:
    b = Builder("weapon_ak74_01")
    b.cube("Metal", (0, -0.1, 0.62), (0.55, 1.75, 0.48))
    b.cube("Wood", (0, 1.15, 0.54), (0.47, 1.20, 0.38))
    b.cube("Wood", (0, -1.18, 0.48), (0.42, 0.72, 0.22))
    weapon_barrel(b, 2.9, -2.28, 0.72, 0.105)
    b.cube("Char", (0, 0.24, 0.21), (0.40, 0.72, 0.62), (math.radians(-14), 0, 0))
    b.cube("Camo", (0, -0.92, 1.02), (0.32, 0.62, 0.15))
    return b.finish()


def make_weapon_m4a1() -> bpy.types.Object:
    b = Builder("weapon_m4a1_01")
    b.cube("Metal", (0, -0.15, 0.68), (0.50, 1.65, 0.52))
    b.cube("Rubber", (0, 1.12, 0.61), (0.44, 1.18, 0.36))
    b.cube("Camo", (0, -1.25, 0.62), (0.44, 0.82, 0.30))
    weapon_barrel(b, 3.25, -2.45, 0.74, 0.09)
    b.cube("Char", (0, 0.20, 0.22), (0.35, 0.62, 0.62), (math.radians(-11), 0, 0))
    b.cylinder("Metal", (0, -0.42, 1.08), 0.12, 0.46, 8)
    return b.finish()


def make_weapon_glock17() -> bpy.types.Object:
    b = Builder("weapon_glock17_01")
    b.cube("Metal", (0, -0.28, 0.48), (0.42, 1.48, 0.38))
    b.cube("Rubber", (0, 0.38, 0.16), (0.34, 0.62, 0.72), (math.radians(-13), 0, 0))
    weapon_barrel(b, 0.48, -1.12, 0.52, 0.09)
    b.cube("Metal", (0, -0.12, 0.82), (0.12, 0.66, 0.08))
    return b.finish()


def make_weapon_m24() -> bpy.types.Object:
    b = Builder("weapon_m24_01")
    b.cube("Camo", (0, 0.0, 0.58), (0.48, 2.25, 0.42))
    b.cube("Rubber", (0, 1.75, 0.55), (0.44, 1.32, 0.36))
    weapon_barrel(b, 5.3, -3.05, 0.78, 0.10)
    b.cylinder("Metal", (0, -0.35, 1.05), 0.20, 1.35, 10, (math.radians(90), 0, 0))
    b.cube("Char", (0, 0.18, 0.22), (0.35, 0.66, 0.62), (math.radians(-12), 0, 0))
    return b.finish()


def make_weapon_rpg7() -> bpy.types.Object:
    b = Builder("weapon_rpg7_01")
    b.cylinder("Camo", (0, -0.2, 0.72), 0.27, 4.6, 12, (math.radians(90), 0, 0))
    b.cone("Warning", (0, -2.73, 0.72), 0.34, 0.12, 1.08, 12)
    b.cone("Rubber", (0, 2.30, 0.72), 0.41, 0.30, 0.72, 12)
    b.cube("Rubber", (0, 0.34, 0.16), (0.38, 0.72, 0.78), (math.radians(-12), 0, 0))
    b.cube("Metal", (0, -0.42, 1.12), (0.25, 0.72, 0.14))
    return b.finish()


def make_bullet(asset_id: str, length: float, radius: float, tip: float) -> bpy.types.Object:
    b = Builder(asset_id)
    b.cylinder("Brass", (0, 0.10, radius), radius, length, 12, (math.radians(90), 0, 0))
    b.cone("Metal", (0, -length / 2 - tip / 2 + 0.10, radius), radius * 0.92, 0.02, tip, 12)
    b.cylinder("Char", (0, length / 2 + 0.14, radius), radius * 0.74, 0.08, 12, (math.radians(90), 0, 0))
    return b.finish()


def make_bullet_556() -> bpy.types.Object:
    return make_bullet("bullet_556_01", 1.25, 0.13, 0.46)


def make_bullet_762() -> bpy.types.Object:
    return make_bullet("bullet_762_01", 1.54, 0.16, 0.57)


def make_bullet_9mm() -> bpy.types.Object:
    return make_bullet("bullet_9mm_01", 0.78, 0.14, 0.26)


def make_rocket_rpg7() -> bpy.types.Object:
    b = Builder("rocket_rpg7_01")
    b.cylinder("Camo", (0, 0.36, 0.29), 0.29, 2.55, 12, (math.radians(90), 0, 0))
    b.cone("Warning", (0, -1.23, 0.29), 0.41, 0.06, 1.05, 12)
    b.cube("Metal", (0, 1.72, 0.29), (0.72, 0.68, 0.06))
    return b.finish()


ASSET_BUILDERS: list[tuple[str, Callable[[], bpy.types.Object]]] = [
    ("village_house_01", make_village_house),
    ("village_house_ruined", make_ruined_house),
    ("corner_shop_01", make_corner_shop),
    ("garage_01", make_garage),
    ("warehouse_01", make_warehouse),
    ("rural_shed_01", make_rural_shed),
    ("industrial_silo_01", make_industrial_silo),
    ("barricade_wood_01", make_barricade),
    ("sandbag_wall_01", make_sandbags),
    ("concrete_barrier_01", make_concrete_barrier),
    ("trench_segment_01", make_trench),
    ("watchtower_01", make_watchtower),
    ("checkpoint_01", make_checkpoint),
    ("crate_stack_01", make_crates),
    ("barrel_cluster_01", make_barrels),
    ("rubble_pile_01", make_rubble),
    ("utility_pole_01", make_utility_pole),
    ("dead_tree_01", make_dead_tree),
    ("burned_car_01", make_burned_car),
    ("fence_segment_01", make_fence),
    ("forest_pine_01", make_forest_pine),
    ("weapon_ak74_01", make_weapon_ak74),
    ("weapon_m4a1_01", make_weapon_m4a1),
    ("weapon_glock17_01", make_weapon_glock17),
    ("weapon_m24_01", make_weapon_m24),
    ("weapon_rpg7_01", make_weapon_rpg7),
    ("bullet_556_01", make_bullet_556),
    ("bullet_762_01", make_bullet_762),
    ("bullet_9mm_01", make_bullet_9mm),
    ("rocket_rpg7_01", make_rocket_rpg7),
]


def export_obj(asset: bpy.types.Object) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    asset.select_set(True)
    bpy.context.view_layer.objects.active = asset
    path = MODELS / f"{asset.name}.obj"
    bpy.ops.wm.obj_export(
        filepath=str(path),
        export_selected_objects=True,
        export_uv=True,
        export_normals=True,
        export_materials=True,
        export_triangulated_mesh=True,
    )
    # The native exporter uses the atlas image, but keep a hard guarantee for
    # Roblox's relative MTL resolver if a Blender point release omits map_Kd.
    mtl_path = path.with_suffix(".mtl")
    text = mtl_path.read_text(encoding="utf-8")
    if "frontline_atlas.png" not in text:
        blocks = text.split("newmtl ")
        repaired = [blocks[0]]
        for block in blocks[1:]:
            repaired.append("newmtl " + block.rstrip() + "\nmap_Kd frontline_atlas.png\n")
        mtl_path.write_text("".join(repaired), encoding="utf-8")


def showcase(assets: dict[str, bpy.types.Object]) -> None:
    placements = {
        "village_house_01": (-13, 6, 0), "village_house_ruined": (0, 7, 0), "corner_shop_01": (13, 6, 0),
        "warehouse_01": (-14, -10, 0), "garage_01": (0, -10, 0), "rural_shed_01": (13, -10, 0),
        "watchtower_01": (20, 0, 0), "industrial_silo_01": (-22, 1, 0), "trench_segment_01": (0, 17, 0),
        "checkpoint_01": (0, -20, 0), "barricade_wood_01": (-8, -1, 0), "sandbag_wall_01": (-4, -1, 0),
        "concrete_barrier_01": (4, -1, 0), "burned_car_01": (9, -1, 0), "dead_tree_01": (18, 14, 0),
        "utility_pole_01": (-18, 15, 0), "crate_stack_01": (6, 14, 0), "barrel_cluster_01": (10, 14, 0),
        "rubble_pile_01": (-8, 15, 0), "fence_segment_01": (13, 17, 0),
    }
    for asset_id, position in placements.items():
        source = assets[asset_id]
        copy = source.copy()
        copy.data = source.data.copy()
        bpy.context.collection.objects.link(copy)
        copy.hide_render = False
        copy.location = position
    for source in assets.values():
        source.hide_render = True
        source.hide_viewport = True

    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, -0.01))
    ground = bpy.context.object
    ground.data.materials.append(MATERIALS["Dirt"])
    remap_uvs(ground, "Dirt")

    bpy.ops.object.light_add(type="SUN", location=(10, -10, 28))
    sun = bpy.context.object
    sun.rotation_euler = (Vector((0, 0, 0)) - sun.location).to_track_quat("-Z", "Y").to_euler()
    sun.data.energy = 4.5
    sun.data.angle = math.radians(12)
    bpy.ops.object.light_add(type="AREA", location=(31, -38, 24))
    key = bpy.context.object
    key.rotation_euler = (Vector((0, 0, 3.5)) - key.location).to_track_quat("-Z", "Y").to_euler()
    key.data.energy = 2900
    key.data.shape = "DISK"
    key.data.size = 20
    bpy.ops.object.light_add(type="AREA", location=(18, 8, 14))
    fill = bpy.context.object
    fill.rotation_euler = (Vector((0, 0, 3.0)) - fill.location).to_track_quat("-Z", "Y").to_euler()
    fill.data.energy = 1300
    fill.data.shape = "DISK"
    fill.data.size = 16

    bpy.ops.object.camera_add(location=(39, -53, 31))
    camera = bpy.context.object
    camera.rotation_euler = (Vector((0, 1.5, 3.4)) - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.lens = 49
    bpy.context.scene.camera = camera

    world = bpy.data.worlds.new("FrontlineWorld")
    bpy.context.scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.20, 0.28, 0.32, 1)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.55
    scene = bpy.context.scene
    # Blender 5.2 exposes Eevee as BLENDER_EEVEE (the *_NEXT enum was used by
    # earlier releases), which keeps this headless script compatible with both.
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 900
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(PREVIEWS / "frontline_showcase.png")
    scene.render.film_transparent = False
    scene.view_settings.look = "AgX - Medium Low Contrast"
    bpy.ops.render.render(write_still=True)


def main() -> None:
    ensure_dirs()
    clear_scene()
    atlas = make_atlas()
    for tile in TILE_ORDER:
        material_for(tile, atlas)

    assets: dict[str, bpy.types.Object] = {}
    for asset_id, builder in ASSET_BUILDERS:
        asset = builder()
        assets[asset_id] = asset
        export_obj(asset)
        print(f"exported {asset_id}: {len(asset.data.polygons)} triangles")

    showcase(assets)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    print(f"Generated {len(assets)} Frontline assets in {MODELS}")


if __name__ == "__main__":
    main()

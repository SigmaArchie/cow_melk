"""
make_machine.py - baut die Mutations-Maschine für Cow Farm 2.0 in Blender.

Aufruf (im Projektordner):
    blender -b -P tools/make_machine.py

Ergebnis:
    assets_src/machine/Maschine.blend      zum Weiterbearbeiten
    assets_src/machine/MachineParts.fbx    für den Roblox-3D-Importer -> assets/MachineParts.rbxmx
                                           (in Studio importieren, Strg+S, dann tools/extract_model.py)
    assets_src/previews/maschine.png       Vorschau
    src/shared/MachineMeshData.lua         Größe + Mittelpunkt jedes Teils

Teile (einzeln eingefärbt, siehe MutationMachineBuilder.lua):
    Maschine_Gehaeuse  Schrank auf Füßen mit Nieten        Maschine_Glas       Glasröhre oben
    Maschine_Fluessigkeit  leuchtende Flüssigkeit mit Blasen (Farbe wechselt beim Drehen)
    Maschine_Spule     Kupfer-Ringe und Stangen            Maschine_Antenne    Antenne mit Kugel
    Maschine_Hebel     Hebel an der Seite                  Maschine_Knauf      roter Knauf am Hebel
    Maschine_Lampen    drei Lämpchen vorne                 Maschine_Schild     Schild vorne
    Maschine_Rohr      Rohr, das in den Boden führt (zur Biogasanlage)
Ursprung: Boden-Mitte. Vorderseite = Roblox -Z (in Blender -Y).
"""

import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_props as mp  # noqa: E402
import make_tools as mt  # noqa: E402

ROOT = mp.ROOT
OUT_DIR = os.path.join(ROOT, "assets_src", "machine")
PREVIEW = os.path.join(ROOT, "assets_src", "previews", "maschine.png")
LUA_OUT = os.path.join(ROOT, "src", "shared", "MachineMeshData.lua")

PARTS = ["Maschine_Gehaeuse", "Maschine_Glas", "Maschine_Fluessigkeit", "Maschine_Spule", "Maschine_Antenne",
         "Maschine_Hebel", "Maschine_Knauf", "Maschine_Lampen", "Maschine_Schild", "Maschine_Rohr"]

box, cyl, lathe = mt.box, mt.cyl, mt.lathe

W, D, H = 4.0, 3.0, 2.4  # Schrank: Breite (X), Tiefe (Y), Höhe
FEET = 0.35
TOP = FEET + H  # Oberkante des Schranks
TUBE_R, TUBE_H = 1.0, 3.2


def make_parts():
    # Schrank auf vier Füßen, vorne eine eingelassene Platte, Nieten an den Ecken
    case = [box("Schrank", (W, D, H), (0, 0, FEET + H / 2), 0.08)]
    for sx in (-1, 1):
        for sy in (-1, 1):
            case.append(cyl("Fuss", 0.22, FEET, (sx * (W / 2 - 0.4), sy * (D / 2 - 0.4), FEET / 2), 10, r2=0.16))
            for sz in (0.25, H - 0.25):
                case.append(mp.primitive("uv_sphere", "Niete", segments=8, ring_count=6, radius=0.07,
                                         location=(sx * (W / 2 - 0.2), -D / 2 - 0.02, FEET + sz)))
    case.append(box("Platte", (W - 0.8, 0.1, H - 0.7), (0, -D / 2 - 0.03, FEET + H / 2 - 0.1), 0.04))
    case.append(cyl("Deckel", TUBE_R + 0.35, 0.25, (0, 0.2, TOP + 0.12), 32))
    gehaeuse = mp.join(case, "Maschine_Gehaeuse")
    mp.smooth(gehaeuse, 40)

    tube_z0 = TOP + 0.25
    glas = lathe("Maschine_Glas", [(0, tube_z0), (TUBE_R, tube_z0), (TUBE_R, tube_z0 + TUBE_H - 0.5),
                                   (TUBE_R * 0.7, tube_z0 + TUBE_H - 0.1), (0.3, tube_z0 + TUBE_H), (0, tube_z0 + TUBE_H)], 32)
    glas.location.y = 0.2
    mp.apply_transform(glas)
    mp.smooth(glas, 60)

    liquid = [cyl("Saft", TUBE_R - 0.15, 2.3, (0, 0.2, tube_z0 + 0.05 + 1.15), 32)]
    for k, (x, z, r) in enumerate(((0.3, 1.0, 0.18), (-0.35, 1.7, 0.14), (0.1, 2.3, 0.2), (-0.2, 2.75, 0.12))):
        liquid.append(mp.primitive("uv_sphere", "Blase", segments=12, ring_count=8, radius=r,
                                   location=(x, 0.2 + (0.2 if k % 2 else -0.2), tube_z0 + z)))
    fluessig = mp.join(liquid, "Maschine_Fluessigkeit")
    mp.smooth(fluessig, 60)

    coil = []
    for z in (tube_z0 + 0.5, tube_z0 + 1.4, tube_z0 + 2.3):
        bpy.ops.mesh.primitive_torus_add(major_radius=TUBE_R + 0.08, minor_radius=0.07, major_segments=32,
                                         minor_segments=8, location=(0, 0.2, z))
        coil.append(bpy.context.active_object)
    for sx in (-1, 1):
        coil.append(cyl("Stange", 0.07, TUBE_H - 0.3, (sx * (TUBE_R + 0.15), 0.2, tube_z0 + (TUBE_H - 0.3) / 2), 10))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.45, minor_radius=0.1, major_segments=24, minor_segments=8,
                                     location=(0, 0.2, tube_z0 + TUBE_H - 0.05))
    coil.append(bpy.context.active_object)
    spule = mp.join(coil, "Maschine_Spule")
    mp.smooth(spule, 60)

    top = tube_z0 + TUBE_H
    antenne = mp.join([
        cyl("Mast", 0.06, 1.3, (0, 0.2, top + 0.65), 10),
        mp.primitive("uv_sphere", "Kugel", segments=16, ring_count=10, radius=0.22, location=(0, 0.2, top + 1.4)),
        cyl("Ring", 0.2, 0.06, (0, 0.2, top + 0.6), 16),
    ], "Maschine_Antenne")
    mp.smooth(antenne, 60)

    # Hebel an der rechten Seite (Blender +X), steht schräg nach oben
    hx = W / 2 + 0.15
    hebel = mp.join([
        box("Lager", (0.3, 0.5, 0.5), (hx, -0.3, FEET + 1.4), 0.05),
        cyl("Arm", 0.07, 1.3, (hx + 0.12, -0.3, FEET + 1.95), 10, rot=(0, math.radians(15), 0)),
    ], "Maschine_Hebel")
    mp.smooth(hebel, 50)
    knauf = mp.primitive("uv_sphere", "Maschine_Knauf", segments=16, ring_count=10, radius=0.2,
                         location=(hx + 0.29, -0.3, FEET + 2.6))
    mp.smooth(knauf, 60)

    lampen = mp.join([mp.primitive("uv_sphere", "Lampe", segments=12, ring_count=8, radius=0.16,
                                   location=(x, -D / 2 - 0.12, FEET + 0.7)) for x in (-0.9, 0, 0.9)], "Maschine_Lampen")
    mp.smooth(lampen, 60)

    schild = box("Maschine_Schild", (2.8, 0.12, 0.7), (0, -D / 2 - 0.12, FEET + 1.6), 0.04)

    # Rohr: aus der linken Seite heraus, nach unten in den Boden
    rx = -W / 2 - 0.4
    rohr = mp.join([
        cyl("Quer", 0.2, 0.8, (-W / 2 - 0.2, 0.4, FEET + 1.2), 12, rot=(0, math.radians(90), 0)),
        mp.primitive("uv_sphere", "Bogen", segments=12, ring_count=8, radius=0.22, location=(rx, 0.4, FEET + 1.2)),
        cyl("Runter", 0.2, FEET + 1.2, (rx, 0.4, (FEET + 1.2) / 2), 12),
        cyl("Flansch", 0.28, 0.12, (-W / 2 - 0.05, 0.4, FEET + 1.2), 12, rot=(0, math.radians(90), 0)),
    ], "Maschine_Rohr")
    mp.smooth(rohr, 40)
    return [gehaeuse, glas, fluessig, spule, antenne, hebel, knauf, lampen, schild, rohr]


def write_lua(info):
    lines = [
        "-- AUTOMATISCH ERZEUGT von tools/make_machine.py – nicht von Hand ändern.",
        "-- Größe (Size) und Mittelpunkt (Center, relativ zur Boden-Mitte der Maschine) jedes Teils",
        "-- aus assets/MachineParts.rbxmx.",
        "return {",
        "\tParts = {",
    ]
    for name in PARTS:
        c, s = info[name]
        lines.append("\t\t%s = { Size = %s, Center = %s }," % (name, mp.fmt((s.x, s.z, s.y)), mp.fmt(mp.rbx(c))))
    lines += ["\t},", "\tOrder = { %s }," % ", ".join('"%s"' % n for n in PARTS),
              "\tInteract = %s, -- vor dem Schild: dort steht der ProximityPrompt" % mp.fmt(mp.rbx(Vector((0, -D / 2 - 1.2, 1.5)))),
              "}", ""]
    with open(LUA_OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))


def main():
    mp.reset()
    parts = {}
    for o in make_parts():
        o.data.name = o.name
        mp.apply_transform(o)
        parts[o.name] = o
    assert sorted(parts) == sorted(PARTS), sorted(parts)

    M = mp.mat
    materials = {
        "Maschine_Gehaeuse": M("Gehaeuse", (64, 150, 150), 0.45, 0.6),
        "Maschine_Glas": M("Glas", (200, 236, 255), 0.05),
        "Maschine_Fluessigkeit": M("Saft", (130, 255, 120), 0.2),
        "Maschine_Spule": M("Kupfer", (205, 120, 60), 0.3, 1.0),
        "Maschine_Antenne": M("Antenne", (150, 156, 166), 0.35, 1.0),
        "Maschine_Hebel": M("Hebel", (90, 96, 106), 0.4, 1.0),
        "Maschine_Knauf": M("Knauf", (226, 58, 58), 0.3),
        "Maschine_Lampen": M("Lampen", (255, 220, 90), 0.2),
        "Maschine_Schild": M("Schild", (196, 140, 80), 0.7),
        "Maschine_Rohr": M("Rohr", (150, 156, 166), 0.4, 1.0),
        "_grass": M("Wiese", (110, 160, 90), 0.9),
    }
    for o in parts.values():
        o.hide_render = True
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    mt.render(parts, [(n, (0, 0, 0)) for n in PARTS], materials, (7, -15, 6.5), (0, 0, 3.6), 36, PREVIEW)
    for o in parts.values():
        o.hide_render = False

    info = {name: mp.bounds(o) for name, o in parts.items()}
    os.makedirs(OUT_DIR, exist_ok=True)
    for i, name in enumerate(PARTS):
        o = parts[name]
        center, _ = info[name]
        o.data.transform(Matrix.Translation(-center))
        o.location = (i * 8.0, 0, 0)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "Maschine.blend"))
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts.values():
        o.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT_DIR, "MachineParts.fbx"),
        use_selection=True,
        object_types={"MESH"},
        mesh_smooth_type="FACE",
        apply_scale_options="FBX_SCALE_ALL",
        bake_space_transform=True,
        axis_forward="-Z",
        axis_up="Y",
    )
    write_lua(info)
    for name in PARTS:
        c, s = info[name]
        tris = sum(len(p.vertices) - 2 for p in parts[name].data.polygons)
        print("%-22s size %s  center %s  tris %d" % (name, tuple(round(x, 2) for x in s), tuple(round(x, 2) for x in c), tris))


if __name__ == "__main__":
    main()

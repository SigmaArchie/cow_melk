"""
make_biogas.py - baut Biogasanlage, Kuhfladen und Schubkarre für Cow Farm 2.0 in Blender.

Aufruf (im Projektordner):
    blender -b -P tools/make_biogas.py

Ergebnis:
    assets_src/biogas/Biogas.blend        zum Weiterbearbeiten
    assets_src/biogas/BiogasParts.fbx     für den Roblox-3D-Importer -> assets/BiogasParts.rbxmx
                                          (in Studio importieren, Strg+S, dann tools/extract_model.py)
    assets_src/previews/biogas.png        Vorschau
    src/shared/BiogasMeshData.lua         Größe + Mittelpunkt jedes Teils, welche Teile zu welchem Modell gehören

Modelle (Teile werden einzeln eingefärbt, siehe BiogasModelBuilder.lua):
    Anlage      Biogas_Tank, Biogas_Kuppel, Biogas_Haus, Biogas_Dach, Biogas_Rohre, Biogas_Trichter, Biogas_Schild
    Fladen      Fladen_Mist                    (golden = gleiches Mesh, gold eingefärbt)
    Schubkarre  Karre_Wanne, Karre_Gestell, Karre_Rad, Karre_Mist   (Karre_Mist wird je nach Füllung gestreckt)
Ursprung: Boden-Mitte. Vorderseite = Roblox -Z (in Blender -Y).
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_props as mp  # noqa: E402
import make_tools as mt  # noqa: E402

ROOT = mp.ROOT
OUT_DIR = os.path.join(ROOT, "assets_src", "biogas")
PREVIEW = os.path.join(ROOT, "assets_src", "previews", "biogas.png")
LUA_OUT = os.path.join(ROOT, "src", "shared", "BiogasMeshData.lua")

MODELS = {
    "Anlage": ["Biogas_Tank", "Biogas_Kuppel", "Biogas_Haus", "Biogas_Dach", "Biogas_Rohre", "Biogas_Trichter",
               "Biogas_Schild"],
    "Fladen": ["Fladen_Mist"],
    "Schubkarre": ["Karre_Wanne", "Karre_Gestell", "Karre_Rad", "Karre_Mist"],
}

box, cyl, lathe = mt.box, mt.cyl, mt.lathe

# Lage der Teile der Anlage (Blender: -Y = vorne)
TANK = Vector((2.6, 1.6, 0))
TANK_R, TANK_H = 4.4, 3.6
HOUSE = Vector((-5.2, 2.2, 0))
HOPPER = Vector((-1.2, -4.6, 0))


# ----------------------------------------------------------------------------- Biogasanlage
def make_plant():
    # Betonbehälter mit zwei Ringen und Leiter
    tank = [lathe("Wand", [(0, 0), (TANK_R, 0), (TANK_R, TANK_H), (TANK_R - 0.35, TANK_H), (TANK_R - 0.35, 0.3),
                           (0, 0.3)], 48)]
    for z in (0.9, 2.5):
        bpy.ops.mesh.primitive_torus_add(major_radius=TANK_R + 0.04, minor_radius=0.09, major_segments=48,
                                         minor_segments=6, location=(0, 0, z))
        tank.append(bpy.context.active_object)
    for side in (-1, 1):  # Leiter an der Vorderseite
        tank.append(box("Holm", (0.08, 0.08, TANK_H + 0.6), (side * 0.3, -TANK_R - 0.15, (TANK_H + 0.6) / 2)))
    for k in range(7):
        tank.append(box("Sprosse", (0.6, 0.06, 0.06), (0, -TANK_R - 0.15, 0.4 + k * 0.55)))
    tank_obj = mp.join(tank, "Biogas_Tank")
    tank_obj.location = TANK
    mp.apply_transform(tank_obj)
    mp.smooth(tank_obj, 40)

    # grüne Gas-Kuppel (Folie) auf dem Behälter, leicht gewölbt
    dome = mp.primitive("uv_sphere", "Kuppel", segments=48, ring_count=24, radius=1, location=(0, 0, 0))
    bm = bmesh.new()
    bm.from_mesh(dome.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.001], context="VERTS")
    bm.to_mesh(dome.data)
    bm.free()
    dome.scale = (TANK_R - 0.05, TANK_R - 0.05, 2.6)
    dome.location = (TANK.x, TANK.y, TANK_H - 0.05)
    mp.apply_transform(dome)
    mp.solidify(dome, 0.08)
    kuppel = dome
    kuppel.name = "Biogas_Kuppel"
    mp.smooth(kuppel, 60)

    # Technik-Häuschen aus Brettern mit Tür und Fenster
    hx, hy = HOUSE.x, HOUSE.y
    haus = [box("Wand", (4.0, 3.2, 3.2), (hx, hy, 1.6), 0.05)]
    for z in [0.5 + 0.6 * k for k in range(5)]:
        haus.append(box("Brett", (4.06, 3.26, 0.05), (hx, hy, z)))
    haus.append(box("Tuer", (1.1, 0.1, 2.2), (hx - 0.8, hy - 1.62, 1.1), 0.03))
    haus.append(box("Fenster", (0.9, 0.1, 0.7), (hx + 0.9, hy - 1.62, 2.1), 0.03))
    haus_obj = mp.join(haus, "Biogas_Haus")

    dach = []
    length = math.hypot(2.3, 1.2)
    angle = math.atan2(1.2, 2.3)
    for side in (-1, 1):
        dach.append(box("Platte", (length, 3.8, 0.18), (hx + side * 1.15, hy, 3.2 + 0.6), 0.03,
                        rot=(0, side * angle, 0)))
    dach.append(mt.prism("Giebel", [(hx - 2.0, 3.2), (hx + 2.0, 3.2), (hx, 4.4)], hy - 1.6, hy + 1.6))
    dach_obj = mp.join(dach, "Biogas_Dach")

    # Rohre: vom Behälter zum Haus, Fackel-Kamin, Rohr vom Trichter zum Behälter
    rohre = []
    p1 = Vector((TANK.x - TANK_R, TANK.y + 0.6, 1.5))
    p2 = Vector((hx + 2.0, hy + 0.6, 1.5))
    rohre.append(cyl("Rohr", 0.18, (p1 - p2).length, (p1 + p2) / 2, 12, rot=(0, math.radians(90), 0)))
    rohre.append(cyl("Kamin", 0.22, 5.4, (hx + 1.4, hy + 1.2, 2.7), 12))
    rohre.append(cyl("Kaminkopf", 0.34, 0.3, (hx + 1.4, hy + 1.2, 5.45), 12))
    q1 = Vector((HOPPER.x + 0.9, HOPPER.y + 0.5, 0.9))
    q2 = Vector((TANK.x - 2.2, TANK.y - TANK_R + 0.6, 0.9))
    d = q2 - q1
    rot = tuple(Vector((0, 0, 1)).rotation_difference(d).to_euler())
    rohre.append(cyl("Zulauf", 0.22, d.length, (q1 + q2) / 2, 12, rot=rot))
    for x in (TANK.x - TANK_R - 0.3, hx + 2.3):
        rohre.append(cyl("Flansch", 0.28, 0.12, (x, p1.y, 1.5), 12, rot=(0, math.radians(90), 0)))
    rohre_obj = mp.join(rohre, "Biogas_Rohre")
    mp.smooth(rohre_obj, 40)

    # Einfüll-Trichter vorne: hier lädt man die Schubkarre ab
    trichter = [lathe("Trichter", [(0.25, 0.9), (1.5, 2.2), (1.5, 2.35), (1.38, 2.35), (0.15, 1.0), (0.15, 0.9)], 4)]
    trichter[0].rotation_euler = (0, 0, math.radians(45))
    trichter[0].location = HOPPER
    mp.apply_transform(trichter[0])
    for sx in (-1, 1):
        for sy in (-1, 1):
            trichter.append(box("Bein", (0.16, 0.16, 1.9), (HOPPER.x + sx * 0.75, HOPPER.y + sy * 0.75, 0.95)))
    trichter_obj = mp.join(trichter, "Biogas_Trichter")
    mp.smooth(trichter_obj, 30)

    schild = box("Biogas_Schild", (3.0, 0.15, 0.8), (hx, hy - 1.7, 3.0), 0.05)
    return [tank_obj, kuppel, haus_obj, dach_obj, rohre_obj, trichter_obj, schild]


# ----------------------------------------------------------------------------- Kuhfladen
def make_manure():
    """Kuhfladen: drei weiche, nach oben kleiner werdende Ringe mit Spitze (cartoonig)."""
    parts = []
    for k, (r, z) in enumerate(((0.8, 0.12), (0.6, 0.33), (0.38, 0.52))):
        s = mp.primitive("uv_sphere", "Ring", segments=20, ring_count=10, radius=1, location=(0.04 * k, 0, z))
        s.scale = (r, r * 0.95, 0.2)
        parts.append(s)
    tip = mp.primitive("uv_sphere", "Spitze", segments=12, ring_count=8, radius=1, location=(0.1, 0, 0.68))
    tip.scale = (0.16, 0.16, 0.14)
    parts.append(tip)
    obj = mp.join(parts, "Fladen_Mist")
    # unten flach abschneiden (liegt auf dem Boden)
    for v in obj.data.vertices:
        if v.co.z < 0:
            v.co.z = 0
    mp.smooth(obj, 80)
    return [obj]


# ----------------------------------------------------------------------------- Schubkarre
def make_cart():
    # Wanne: unten schmaler, vorne schräg (lathe mit 4 Ecken = eckige Wanne)
    wanne = lathe("Karre_Wanne", [(0, 0.55), (0.75, 0.55), (1.2, 1.35), (1.25, 1.45), (1.12, 1.45), (0.66, 0.65),
                                  (0, 0.65)], 4)
    wanne.rotation_euler = (0, 0, math.radians(45))
    mp.apply_transform(wanne)  # erst drehen, dann strecken: Wanne länger (Y) als breit (X)
    wanne.scale = (0.75, 1.15, 1)
    mp.apply_transform(wanne)
    mp.smooth(wanne, 30)

    gestell = []
    for side in (-1, 1):  # zwei Holme von vorne (Rad) bis hinten (Griffe)
        a = Vector((side * 0.55, -1.55, 0.45))
        b = Vector((side * 0.62, 2.1, 0.95))
        d = b - a
        rot = tuple(Vector((0, 0, 1)).rotation_difference(d).to_euler())
        gestell.append(cyl("Holm", 0.07, d.length, (a + b) / 2, 10, rot=rot))
        gestell.append(cyl("Griff", 0.09, 0.45, (side * 0.63, 2.25, 0.98), 10, rot=(math.radians(90 - 8), 0, 0)))
        gestell.append(box("Stuetze", (0.1, 0.1, 0.65), (side * 0.58, 0.9, 0.33)))
    gestell.append(cyl("Achse", 0.05, 1.25, (0, -1.55, 0.45), 10, rot=(0, math.radians(90), 0)))
    gestell_obj = mp.join(gestell, "Karre_Gestell")
    mp.smooth(gestell_obj, 40)

    bpy.ops.mesh.primitive_torus_add(major_radius=0.33, minor_radius=0.12, major_segments=24, minor_segments=10,
                                     location=(0, -1.55, 0.45), rotation=(0, math.radians(90), 0))
    reifen = bpy.context.active_object
    nabe = cyl("Nabe", 0.14, 0.16, (0, -1.55, 0.45), 12, rot=(0, math.radians(90), 0))
    rad = mp.join([reifen, nabe], "Karre_Rad")
    mp.smooth(rad, 60)

    # Mist in der Wanne: flacher Hügel, oben unruhig; das Spiel streckt ihn nach Füllstand in der Höhe
    mist = mp.primitive("uv_sphere", "Karre_Mist", segments=24, ring_count=12, radius=1, location=(0, 0, 0.7))
    mist.scale = (0.6, 0.95, 0.55)
    mp.apply_transform(mist)
    for i, v in enumerate(mist.data.vertices):
        if v.co.z < 0.7:
            v.co.z = 0.7
        else:
            v.co.z += 0.05 * math.sin(i * 1.7)
    mp.smooth(mist, 70)
    return [wanne, gestell_obj, rad, mist]


# ----------------------------------------------------------------------------- Ausgabe
def write_lua(info):
    lines = [
        "-- AUTOMATISCH ERZEUGT von tools/make_biogas.py – nicht von Hand ändern.",
        "-- Größe (Size) und Mittelpunkt (Center, relativ zur Boden-Mitte des Modells) jedes Teils",
        "-- aus assets/BiogasParts.rbxmx. Models = welche Teile zu welchem Modell gehören.",
        "return {",
        "\tParts = {",
    ]
    for name in sorted(info):
        c, s = info[name]
        lines.append("\t\t%s = { Size = %s, Center = %s }," % (name, mp.fmt((s.x, s.z, s.y)), mp.fmt(mp.rbx(c))))
    lines.append("\t},")
    lines.append("\tModels = {")
    for model, names in MODELS.items():
        lines.append("\t\t%s = { %s }," % (model, ", ".join('"%s"' % n for n in names)))
    lines += ["\t},", "\tHopper = %s, -- Mitte des Einfüll-Trichters (DepositPoint)" % mp.fmt(mp.rbx(HOPPER + Vector((0, 0, 2.3)))),
              "}", ""]
    with open(LUA_OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))


def main():
    mp.reset()
    parts = {}
    for o in make_plant() + make_manure() + make_cart():
        o.data.name = o.name
        mp.apply_transform(o)
        parts[o.name] = o
    missing = [n for names in MODELS.values() for n in names if n not in parts]
    assert not missing, missing

    M = mp.mat
    materials = {
        "Biogas_Tank": M("Beton", (186, 182, 172), 0.85),
        "Biogas_Kuppel": M("Folie", (96, 176, 80), 0.45),
        "Biogas_Haus": M("Bretter", (150, 100, 60), 0.85),
        "Biogas_Dach": M("Dach", (170, 60, 48), 0.7),
        "Biogas_Rohre": M("Rohr", (150, 156, 166), 0.4, 1.0),
        "Biogas_Trichter": M("Trichter", (90, 96, 106), 0.5, 1.0),
        "Biogas_Schild": M("Schild", (196, 140, 80), 0.7),
        "Fladen_Mist": M("Mist", (92, 64, 40), 0.7),
        "Karre_Wanne": M("Wanne", (70, 140, 80), 0.5, 0.6),
        "Karre_Gestell": M("Holz", (130, 86, 52), 0.8),
        "Karre_Rad": M("Gummi", (40, 40, 44), 0.9),
        "Karre_Mist": M("Mist2", (92, 64, 40), 0.8),
        "_grass": M("Wiese", (110, 160, 90), 0.9),
    }
    gold = M("Gold", (240, 190, 60), 0.25, 1.0)
    for o in parts.values():
        o.hide_render = True
    layout = [(n, (0, 0, 0)) for n in MODELS["Anlage"]]
    layout += [(n, (4.5, -8.5, 0)) for n in MODELS["Schubkarre"]]
    layout += [("Fladen_Mist", (0.5, -8.0, 0)), ("Fladen_Mist", (1.8, -9.0, 0))]
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    # zweiter Fladen golden: eigenes Material über eine Kopie
    mt.render(parts, layout, materials, (-6, -24, 10), (0, -1, 2.5), 34, PREVIEW)
    del gold
    for o in parts.values():
        o.hide_render = False

    info = {name: mp.bounds(o) for name, o in parts.items()}
    os.makedirs(OUT_DIR, exist_ok=True)
    for i, (name, o) in enumerate(sorted(parts.items())):
        center, _ = info[name]
        o.data.transform(Matrix.Translation(-center))
        o.location = (i * 12.0, 0, 0)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "Biogas.blend"))
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts.values():
        o.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT_DIR, "BiogasParts.fbx"),
        use_selection=True,
        object_types={"MESH"},
        mesh_smooth_type="FACE",
        apply_scale_options="FBX_SCALE_ALL",
        bake_space_transform=True,
        axis_forward="-Z",
        axis_up="Y",
    )
    write_lua(info)
    for name in sorted(info):
        c, s = info[name]
        tris = sum(len(p.vertices) - 2 for p in parts[name].data.polygons)
        print("%-16s size %s  center %s  tris %d" % (name, tuple(round(x, 2) for x in s), tuple(round(x, 2) for x in c), tris))


if __name__ == "__main__":
    main()

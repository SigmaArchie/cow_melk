"""
make_deco.py - baut die Deko für Farmen und Marktplatz in Blender (gleiche Maße wie FarmProps.lua).

Aufruf (im Projektordner):
    blender -b -P tools/make_deco.py

Ergebnis:
    assets_src/deco/Deko.blend          zum Weiterbearbeiten
    assets_src/deco/DecoParts.fbx       für den Roblox-3D-Importer -> assets/DecoParts.rbxmx (siehe tools/extract_model.py)
    assets_src/previews/deko.png        Vorschau
    src/shared/DecoMeshData.lua         Größe + Mittelpunkt jedes Teils, welche Teile zu welcher Deko gehören

Jede Deko besteht aus Teilen, die das Spiel einzeln einfärbt (DecoModelBuilder.lua):
    Baum        Baum_Stamm, Baum_Krone            (+ Baum_Aepfel beim Apfelbaum)
    Tanne       Tanne_Stamm, Tanne_Nadeln
    Laterne     Laterne_Pfosten, Laterne_Gehaeuse, Laterne_Glas
    Bank        Bank_Holz, Bank_Gestell
    Heuballen   Heuballen, Heuballen_Schnur
    Rundballen  Rundballen
    Fass        Fass_Holz, Fass_Reifen
    Trog        Trog_Holz, Trog_Wasser             (Länge 6 wie FarmProps, wird gestreckt)
    Zaun        Zaun_Pfosten, Zaun_Latte           (Latte 1 Stud lang, wird gestreckt)
Ursprung jeder Deko: Boden-Mitte. Vorderseite = Roblox -Z (in Blender -Y), wie in FarmProps.
"""

import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_props as mp  # noqa: E402
import make_tools as mt  # noqa: E402

ROOT = mp.ROOT
OUT_DIR = os.path.join(ROOT, "assets_src", "deco")
PREVIEW = os.path.join(ROOT, "assets_src", "previews", "deko.png")
LUA_OUT = os.path.join(ROOT, "src", "shared", "DecoMeshData.lua")

DECO = {
    "Baum": ["Baum_Stamm", "Baum_Krone"],
    "Apfelbaum": ["Baum_Stamm", "Baum_Krone", "Baum_Aepfel"],
    "Tanne": ["Tanne_Stamm", "Tanne_Nadeln"],
    "Laterne": ["Laterne_Pfosten", "Laterne_Gehaeuse", "Laterne_Glas"],
    "Bank": ["Bank_Holz", "Bank_Gestell"],
    "Heuballen": ["Heuballen", "Heuballen_Schnur"],
    "Rundballen": ["Rundballen"],
    "Fass": ["Fass_Holz", "Fass_Reifen"],
    "Trog": ["Trog_Holz", "Trog_Wasser"],
    "Zaun": ["Zaun_Pfosten", "Zaun_Latte"],
}

box, cyl, lathe = mt.box, mt.cyl, mt.lathe
RNG = random.Random(11)


def lumpy(obj, amount, seed):
    """Oberfläche leicht verbeulen (cartoonig, nicht glatt wie eine Kugel)."""
    rng = random.Random(seed)
    mp.apply_transform(obj)
    for v in obj.data.vertices:
        n = v.co.normalized() if v.co.length > 0 else Vector((0, 0, 1))
        v.co += v.normal * rng.uniform(-amount, amount) if v.normal.length > 0 else n * 0
    return obj


def ico(name, radius, loc, subdiv=2, scale=(1, 1, 1)):
    o = mp.primitive("ico_sphere", name, subdivisions=subdiv, radius=radius, location=loc)
    o.scale = scale
    mp.apply_transform(o)
    return o


# ----------------------------------------------------------------------------- Bäume
def make_tree():
    trunk = [cyl("Stamm", 0.75, 7.4, (0, 0, 3.7), 12, r2=0.45)]
    for k in range(3):  # Wurzeln
        a = k / 3 * math.tau + 0.4
        rot = (math.radians(70) * math.sin(a), -math.radians(70) * math.cos(a), 0)
        trunk.append(cyl("Wurzel", 0.4, 1.6, (math.cos(a) * 0.65, math.sin(a) * 0.65, 0.35), 8, rot=rot, r2=0.1))
    for a, tilt in ((0.5, 40), (2.6, 45), (4.4, 38)):  # Äste in die Krone
        rot = (math.radians(tilt) * math.sin(a), -math.radians(tilt) * math.cos(a), 0)
        trunk.append(cyl("Ast", 0.28, 2.6, (math.cos(a) * 0.8, math.sin(a) * 0.8, 6.3), 8, rot=rot, r2=0.12))
    stamm = mp.join(trunk, "Baum_Stamm")
    mp.smooth(stamm, 50)

    blobs = [((0, 0, 8.2), 3.2), ((-1.9, -0.9, 7.1), 2.4), ((1.7, 1.1, 7.3), 2.5), ((-0.4, 2.1, 6.8), 2.1),
             ((1.2, -1.8, 6.6), 1.9), ((0.2, 0.3, 9.6), 2.0)]
    parts = [lumpy(ico("Blob", r, c, 3), 0.12, i) for i, (c, r) in enumerate(blobs)]
    krone = mp.join(parts, "Baum_Krone")
    mp.smooth(krone, 80)

    apples = []
    rng = random.Random(5)
    for _ in range(8):
        a = rng.uniform(0, math.tau)
        z = rng.uniform(6.4, 9.2)
        r = 3.2 - abs(z - 8) * 0.35
        apples.append(ico("Apfel", 0.33, (math.cos(a) * r, math.sin(a) * r, z), 2, (1, 1, 0.92)))
    aepfel = mp.join(apples, "Baum_Aepfel")
    mp.smooth(aepfel, 80)
    return [stamm, krone, aepfel]


def make_pine():
    stamm = cyl("Tanne_Stamm", 0.5, 3.0, (0, 0, 1.5), 10, r2=0.4)
    tiers = []
    for z, r, h in ((2.0, 3.5, 3.0), (4.1, 2.8, 2.7), (6.0, 2.0, 2.4), (7.7, 1.2, 2.0)):
        cone = cyl("Stufe", r, h, (0, 0, z + h / 2), 12, r2=0.15)
        # Zacken am unteren Rand: jede zweite Ecke etwas tiefer
        for i, v in enumerate(cone.data.vertices):
            if v.co.z < z + 0.01 and (math.atan2(v.co.y, v.co.x) * 12 / math.tau) % 2 < 1:
                v.co.z -= 0.35
        tiers.append(cone)
    nadeln = mp.join(tiers, "Tanne_Nadeln")
    mp.smooth(nadeln, 35)
    return [stamm, nadeln]


# ----------------------------------------------------------------------------- Laterne, Bank
def make_lantern():
    post = mp.join([
        box("Pfosten", (0.5, 0.5, 7.4), (0, 0, 3.7), 0.06),
        box("Sockel", (0.9, 0.9, 0.4), (0, 0, 0.2), 0.08),
        box("Kappe", (0.65, 0.65, 0.18), (0, 0, 7.45), 0.05),
        box("Arm", (0.28, 1.9, 0.28), (0, -0.85, 7.1), 0.04),
        box("Stuetze", (0.18, 1.1, 0.18), (0, -0.45, 6.65), 0.03, rot=(math.radians(-40), 0, 0)),
    ], "Laterne_Pfosten")
    mp.smooth(post, 40)

    lx, ly, lz = 0, -1.45, 6.0
    roof = cyl("Dach", 0.62, 0.42, (lx, ly, lz + 0.66), 4, rot=(0, 0, math.radians(45)), r2=0.08)
    housing = [roof, box("Boden", (0.75, 0.75, 0.12), (lx, ly, lz - 0.48), 0.03),
               box("Deckel", (0.7, 0.7, 0.1), (lx, ly, lz + 0.46), 0.02),
               cyl("Haken", 0.06, 0.5, (lx, ly, lz + 0.95), 8)]
    for sx in (-1, 1):
        for sy in (-1, 1):
            housing.append(box("Stab", (0.07, 0.07, 0.9), (lx + sx * 0.33, ly + sy * 0.33, lz), 0.01))
    gehaeuse = mp.join(housing, "Laterne_Gehaeuse")
    mp.smooth(gehaeuse, 40)
    glas = box("Laterne_Glas", (0.58, 0.58, 0.84), (lx, ly, lz), 0.04)
    return [post, gehaeuse, glas]


def make_bench():
    wood = []
    for i, y in enumerate((-0.48, 0.0, 0.48)):  # Sitz aus drei Brettern
        wood.append(box("Sitz", (4.4, 0.42, 0.14), (0, y, 1.55), 0.04))
    for z in (2.2, 2.7):  # Lehne, leicht nach hinten geneigt
        wood.append(box("Lehne", (4.4, 0.12, 0.38), (0, 0.72 + (z - 2.2) * 0.12, z), 0.03,
                        rot=(math.radians(-8), 0, 0)))
    holz = mp.join(wood, "Bank_Holz")
    frame = []
    for sx in (-1.85, 1.85):
        frame += [
            box("Bein", (0.22, 0.22, 1.5), (sx, -0.55, 0.75), 0.03),
            box("Bein", (0.22, 0.22, 2.9), (sx, 0.7, 1.45), 0.03, rot=(math.radians(-8), 0, 0)),
            box("Traeger", (0.22, 1.45, 0.16), (sx, 0.05, 1.42), 0.03),
            box("Lehne", (0.2, 1.45, 0.14), (sx, 0.0, 2.15), 0.04),
            box("Fuss", (0.26, 1.5, 0.14), (sx, 0.08, 0.07), 0.03),
        ]
    gestell = mp.join(frame, "Bank_Gestell")
    mp.smooth(gestell, 40)
    return [holz, gestell]


# ----------------------------------------------------------------------------- Heu, Fass, Trog
def make_hay():
    bale = box("Heuballen", (3.4, 2.4, 1.8), (0, 0, 0.9))
    bm = bmesh.new()
    bm.from_mesh(bale.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges, cuts=7, use_grid_fill=True)
    bm.to_mesh(bale.data)
    bm.free()
    rng = random.Random(3)
    for v in bale.data.vertices:  # Stroh: Kanten etwas runder, Oberfläche unruhig
        corner = (abs(v.co.x) / 1.7) ** 6 + (abs(v.co.y) / 1.2) ** 6 + (abs(v.co.z - 0.9) / 0.9) ** 6
        v.co.x *= 1 - 0.04 * min(1, corner)
        v.co.y *= 1 - 0.05 * min(1, corner)
        v.co += Vector((rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03), rng.uniform(-0.03, 0.03)))
    mp.smooth(bale, 60)
    strings = []
    for x in (-0.8, 0.8):
        strings += [box("S", (0.08, 2.46, 0.06), (x, 0, 1.83)), box("S", (0.08, 2.46, 0.06), (x, 0, -0.03 + 0.03)),
                    box("S", (0.08, 0.06, 1.86), (x, 1.23, 0.9)), box("S", (0.08, 0.06, 1.86), (x, -1.23, 0.9))]
    schnur = mp.join(strings, "Heuballen_Schnur")
    return [bale, schnur]


def make_round_bale():
    seg, rows, radius, length = 40, 10, 1.8, 3.0
    bm = bmesh.new()
    rings = []
    for j in range(rows + 1):
        x = -length / 2 + length * j / rows
        ring = []
        for i in range(seg):
            a = i / seg * math.tau
            edge = 1 - 0.06 * (abs(x) / (length / 2)) ** 4  # Kanten abgerundet
            r = radius * edge + 0.03 * math.sin(a * 7 + j * 1.3)  # Wickel-Spuren
            ring.append(bm.verts.new((x, r * math.cos(a), radius + r * math.sin(a))))
        rings.append(ring)
    for j in range(rows):
        for i in range(seg):
            bm.faces.new((rings[j][i], rings[j][(i + 1) % seg], rings[j + 1][(i + 1) % seg], rings[j + 1][i]))
    for ring, sign in ((rings[0], -1), (rings[-1], 1)):  # Stirnseiten mit Spirale (leicht eingedellt)
        center = bm.verts.new((sign * (length / 2 - 0.12), 0, radius))
        for i in range(seg):
            bm.faces.new((ring[i], ring[(i + 1) % seg], center))
    mt.finish(bm)
    obj = mp.from_bmesh("Rundballen", bm)
    mp.smooth(obj, 50)
    return [obj]


def make_barrel():
    h, rm, re = 2.2, 0.92, 0.76
    profile = [(0, h - 0.06), (re - 0.08, h - 0.06), (re - 0.08, h - 0.12), (re, h)]
    for k in range(1, 8):
        z = h - h * k / 8
        t = z / h
        profile.append((re + (rm - re) * math.sin(math.pi * t), z))
    profile += [(re, 0), (0, 0)]
    holz = lathe("Fass_Holz", profile, 36)
    # Dauben: jede dritte Kante leicht nach innen
    for v in holz.data.vertices:
        a = math.atan2(v.co.y, v.co.x)
        if round(a / math.tau * 36) % 3 == 0 and 0.05 < v.co.z < h - 0.05:
            f = 0.985
            v.co.x *= f
            v.co.y *= f
    mp.smooth(holz, 40)
    hoops = []
    for z in (0.25, h / 2 - 0.35, h / 2 + 0.35, h - 0.25):
        t = z / h
        r = re + (rm - re) * math.sin(math.pi * t) + 0.02
        bpy.ops.mesh.primitive_torus_add(major_radius=r, minor_radius=0.045, major_segments=36, minor_segments=6,
                                         location=(0, 0, z))
        ring = bpy.context.active_object
        ring.scale = (1, 1, 1.6)
        hoops.append(ring)
    reifen = mp.join(hoops, "Fass_Reifen")
    mp.smooth(reifen, 50)
    return [holz, reifen]


def make_trough():
    length, depth, top = 6.0, 1.9, 1.6
    planks = [box("Boden", (length - 0.3, depth - 0.3, 0.2), (0, 0, 0.5), 0.03)]
    for sy in (-1, 1):
        for z in (0.75, 1.3):
            planks.append(box("Seite", (length, 0.18, 0.5), (0, sy * (depth / 2 - 0.09), z), 0.04))
    for sx in (-1, 1):
        planks.append(box("Ende", (0.22, depth, 1.2), (sx * (length / 2 - 0.11), 0, 1.0), 0.04))
        planks.append(box("Bein", (0.5, depth + 0.3, 0.4), (sx * (length / 2 - 0.6), 0, 0.2), 0.05))
    holz = mp.join(planks, "Trog_Holz")
    wasser = box("Trog_Wasser", (length - 0.5, depth - 0.45, 0.08), (0, 0, top - 0.02))
    return [holz, wasser]


def make_fence():
    post = box("Pfosten", (0.7, 0.7, 3.4), (0, 0, 1.7), 0.06)
    tip = cyl("Spitze", 0.5, 0.45, (0, 0, 3.62), 4, rot=(0, 0, math.radians(45)), r2=0.05)
    pfosten = mp.join([post, tip], "Zaun_Pfosten")
    latte = box("Zaun_Latte", (1.0, 0.3, 0.45), (0, 0, 1.0), 0.06)
    return [pfosten, latte]


# ----------------------------------------------------------------------------- Ausgabe
def write_lua(info):
    lines = [
        "-- AUTOMATISCH ERZEUGT von tools/make_deco.py – nicht von Hand ändern.",
        "-- Größe (Size) und Mittelpunkt (Center, relativ zur Boden-Mitte der Deko) jedes Teils",
        "-- aus assets/DecoParts.rbxm. Deco = welche Teile zu welcher Deko gehören.",
        "return {",
        "\tParts = {",
    ]
    for name in sorted(info):
        c, s = info[name]
        lines.append("\t\t%s = { Size = %s, Center = %s }," % (name, mp.fmt((s.x, s.z, s.y)), mp.fmt(mp.rbx(c))))
    lines.append("\t},")
    lines.append("\tDeco = {")
    for deco, names in DECO.items():
        lines.append("\t\t%s = { %s }," % (deco, ", ".join('"%s"' % n for n in names)))
    lines += ["\t},", "}", ""]
    with open(LUA_OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))


def main():
    mp.reset()
    parts = {}
    for o in (make_tree() + make_pine() + make_lantern() + make_bench() + make_hay() + make_round_bale()
              + make_barrel() + make_trough() + make_fence()):
        o.data.name = o.name
        mp.apply_transform(o)
        parts[o.name] = o
    missing = [n for names in DECO.values() for n in names if n not in parts]
    assert not missing, missing

    M = mp.mat
    leaf = M("Laub", (90, 156, 74), 0.8)
    materials = {
        "Baum_Stamm": M("Rinde", (98, 66, 42), 0.9),
        "Baum_Krone": leaf,
        "Baum_Aepfel": M("Apfel", (216, 54, 50), 0.4),
        "Tanne_Stamm": M("Rinde2", (98, 66, 42), 0.9),
        "Tanne_Nadeln": M("Nadeln", (46, 104, 70), 0.85),
        "Laterne_Pfosten": M("Holz", (120, 80, 50), 0.8),
        "Laterne_Gehaeuse": M("Eisen", (60, 62, 68), 0.5, 1.0),
        "Laterne_Glas": M("Licht", (255, 226, 150), 0.2),
        "Bank_Holz": M("Brett", (176, 120, 70), 0.75),
        "Bank_Gestell": M("Gestell", (70, 52, 40), 0.6),
        "Heuballen": M("Heu", (226, 196, 104), 0.95),
        "Heuballen_Schnur": M("Schnur", (190, 60, 40), 0.7),
        "Rundballen": M("Heu2", (222, 190, 100), 0.95),
        "Fass_Holz": M("Fassholz", (150, 98, 56), 0.75),
        "Fass_Reifen": M("Reifen", (80, 84, 92), 0.45, 1.0),
        "Trog_Holz": M("Trogholz", (140, 98, 62), 0.8),
        "Trog_Wasser": M("Wasser", (96, 170, 220), 0.1),
        "Zaun_Pfosten": M("Pfosten", (96, 66, 44), 0.85),
        "Zaun_Latte": M("Latte", (150, 106, 66), 0.8),
        "_grass": M("Wiese", (110, 160, 90), 0.9),
    }
    for o in parts.values():
        o.hide_render = True
    layout = []
    place = {"Baum": (-11, 6), "Apfelbaum": (-2.5, 9), "Tanne": (8, 9), "Laterne": (-6.5, -1), "Bank": (-2.5, -2),
             "Heuballen": (2.5, -2.5), "Rundballen": (6.5, -1.5), "Fass": (10, -2.5), "Trog": (2, 3)}
    for deco, (x, y) in place.items():
        for n in DECO[deco]:
            layout.append((n, (x, y, 0)))
    # Zaun: drei Pfosten + Latten
    for i in range(3):
        layout.append(("Zaun_Pfosten", (-14 + i * 4, -5, 0)))
    os.makedirs(os.path.dirname(PREVIEW), exist_ok=True)
    mt.render(parts, layout, materials, (0, -30, 12), (0, 1, 3.5), 38, PREVIEW)
    for o in parts.values():
        o.hide_render = False

    info = {name: mp.bounds(o) for name, o in parts.items()}
    os.makedirs(OUT_DIR, exist_ok=True)
    for i, (name, o) in enumerate(sorted(parts.items())):
        center, _ = info[name]
        o.data.transform(Matrix.Translation(-center))
        o.location = (i * 14.0, 0, 0)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT_DIR, "Deko.blend"))
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts.values():
        o.select_set(True)
    bpy.ops.export_scene.fbx(
        filepath=os.path.join(OUT_DIR, "DecoParts.fbx"),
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
        print("%-18s size %s  center %s  tris %d" % (name, tuple(round(x, 2) for x in s), tuple(round(x, 2) for x in c), tris))


if __name__ == "__main__":
    main()

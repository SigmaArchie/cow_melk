"""
extract_model.py - zieht ein Modell (direkt unter Workspace) samt Mesh-Daten aus einer gespeicherten
.rbxlx in eine .rbxmx, die Rojo nach ReplicatedStorage.Assets lädt.

Wofür: Nach dem 3D-Import in Studio liegt das Modell im Workspace. Wenn "Speichern / Exportieren ->
In Datei speichern" im Explorer nicht geht, die Spieldatei mit Strg+S speichern und dann:

    python tools/extract_model.py cow_melk.rbxlx DecoParts assets/DecoParts.rbxmx
"""
import sys
import xml.etree.ElementTree as ET

src, name, dst = sys.argv[1], sys.argv[2], sys.argv[3]
tree = ET.parse(src)
root = tree.getroot()


def item_name(item):
    props = item.find("Properties")
    if props is None:
        return None
    for p in props:
        if p.get("name") == "Name":
            return p.text
    return None


workspace = next(i for i in root.findall("Item") if i.get("class") == "Workspace")
model = next(i for i in workspace.findall("Item") if item_name(i) == name)

used = set()
for el in model.iter("SharedString"):
    if el.text:
        used.add(el.text.strip())

out = ET.Element("roblox", root.attrib)
for k, v in root.attrib.items():
    out.set(k, v)
ET.SubElement(out, "External").text = "null"
ET.SubElement(out, "External").text = "nil"
out.append(model)
shared = root.find("SharedStrings")
if shared is not None and used:
    new_shared = ET.SubElement(out, "SharedStrings")
    for s in shared.findall("SharedString"):
        if s.get("md5") in used:
            new_shared.append(s)

meshparts = sum(1 for i in model.iter("Item") if i.get("class") == "MeshPart")
ET.ElementTree(out).write(dst, encoding="utf-8", xml_declaration=False)
print("MeshParts:", meshparts, "SharedStrings:", len(used))

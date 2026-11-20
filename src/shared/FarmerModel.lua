-- FarmerModel.lua
-- Der Auto-Melker-Bauer (CowData.Farmer): Modell aus Parts + Hilfen für seine Wege.
-- Server UND Client benutzen es:
--   * Server (FarmerManager): baut den Bauern auf der Farm, schreibt seine Wege als Attribute
--   * Client (FarmerClient): bewegt Beine/Arme/Kopf, lässt ihn laufen, sitzen und melken
--   * Client (MenuUI): Bild im Auto-Melker-Shop (ViewportFrame)
--
-- FarmerModel.Build(cf) baut ihn stehend, Füße auf dem Boden-CFrame cf, Blick nach -Z.
-- Aufbau: Model "Farmer" mit PrimaryPart "Root" (unsichtbar, Boden-Mitte) und den Gruppen
-- Body, Head, ArmL, ArmR, LegL, LegR (Models). Jede Gruppe hat das Attribut "Joint" = Gelenk
-- relativ zu Root (Hüfte, Hals, Schulter). Der Eimer in der rechten Hand heißt "Pail".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Palette"))
local World = Palette.World

local FarmerModel = {}

-- Gelenke (Studs über dem Boden, stehend)
FarmerModel.Rig = {
	Hip = 2.4, -- Hüfte (Beine hängen darunter)
	Neck = 4.45,
	Shoulder = 4.25,
	ShoulderX = 1.38,
	LegX = 0.5,
}

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- Zylinder aufrecht stellen

local SKIN = Color3.fromRGB(236, 188, 148)
local SKIN_DARK = Color3.fromRGB(214, 158, 118)
local SHIRT = Color3.fromRGB(186, 52, 44)
local SHIRT_LIGHT = Color3.fromRGB(214, 92, 76)
local DENIM = Color3.fromRGB(58, 92, 152)
local DENIM_DARK = Color3.fromRGB(42, 68, 116)
local BOOTS = Color3.fromRGB(86, 56, 34)
local STRAW = World.Hay
local HAT_BAND = Color3.fromRGB(176, 44, 40)
local HAIR = Color3.fromRGB(110, 72, 40)
local BRASS = Color3.fromRGB(214, 166, 62)
local KERCHIEF = Color3.fromRGB(232, 192, 60)

local function newPart(parent, name, size, cframe, color, material, shape)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Parent = parent
	return part
end

local function group(model, name, joint)
	local g = Instance.new("Model")
	g.Name = name
	g:SetAttribute("Joint", joint)
	g.Parent = model
	return g
end

function FarmerModel.Build(cf)
	local rig = FarmerModel.Rig
	local model = Instance.new("Model")
	model.Name = "Farmer"

	local root = newPart(model, "Root", Vector3.new(0.4, 0.2, 0.4), cf, SKIN)
	root.Transparency = 1
	root.CanQuery = false

	local function box(parent, name, size, x, y, z, color, material)
		return newPart(parent, name, size, cf * CFrame.new(x, y, z), color, material)
	end
	local function column(parent, name, height, diameter, x, y, z, color, material)
		return newPart(
			parent,
			name,
			Vector3.new(height, diameter, diameter),
			cf * CFrame.new(x, y, z) * UPRIGHT,
			color,
			material,
			Enum.PartType.Cylinder
		)
	end

	-- Beine: Latzhose und Stiefel
	for _, side in ipairs({ { "LegL", -1 }, { "LegR", 1 } }) do
		local x = side[2] * rig.LegX
		local leg = group(model, side[1], Vector3.new(x, rig.Hip, 0))
		box(leg, "Pants", Vector3.new(0.82, 1.95, 0.82), x, 1.475, 0, DENIM, Enum.Material.Fabric)
		box(leg, "Cuff", Vector3.new(0.88, 0.2, 0.88), x, 0.62, 0, DENIM_DARK, Enum.Material.Fabric)
		box(leg, "Boot", Vector3.new(0.86, 0.5, 1.16), x, 0.25, -0.12, BOOTS)
	end

	-- Körper: kariertes Hemd, Latzhose mit Trägern, Halstuch
	local body = group(model, "Body", Vector3.new(0, rig.Hip, 0))
	box(body, "Shirt", Vector3.new(2, 1.9, 1), 0, 3.35, 0, SHIRT, Enum.Material.Fabric)
	box(body, "Waist", Vector3.new(2.04, 0.75, 1.04), 0, 2.75, 0, DENIM, Enum.Material.Fabric)
	box(body, "Bib", Vector3.new(1.3, 1, 0.08), 0, 3.6, -0.53, DENIM, Enum.Material.Fabric)
	box(body, "BibPocket", Vector3.new(0.6, 0.35, 0.05), 0, 3.55, -0.585, DENIM_DARK, Enum.Material.Fabric)
	for _, x in ipairs({ -0.55, 0.55 }) do
		box(body, "StrapFront", Vector3.new(0.22, 0.28, 0.06), x, 4.18, -0.53, DENIM, Enum.Material.Fabric)
		box(body, "StrapTop", Vector3.new(0.22, 0.06, 1.06), x, 4.33, 0, DENIM, Enum.Material.Fabric)
		box(body, "StrapBack", Vector3.new(0.22, 1.5, 0.06), x, 3.58, 0.53, DENIM, Enum.Material.Fabric)
		box(body, "Button", Vector3.new(0.16, 0.16, 0.06), x, 4.08, -0.59, BRASS, Enum.Material.Metal)
	end
	box(body, "Kerchief", Vector3.new(0.9, 0.22, 0.12), 0, 4.36, -0.47, KERCHIEF, Enum.Material.Fabric)
	box(body, "Neck", Vector3.new(0.6, 0.2, 0.6), 0, 4.4, 0, SKIN)

	-- Kopf mit Schnurrbart und Strohhut
	local head = group(model, "Head", Vector3.new(0, rig.Neck, 0))
	box(head, "Head", Vector3.new(1.2, 1.2, 1.15), 0, 5.05, 0, SKIN)
	for _, x in ipairs({ -0.25, 0.25 }) do
		box(head, "Eye", Vector3.new(0.16, 0.2, 0.05), x, 5.15, -0.585, Color3.fromRGB(30, 26, 24))
	end
	box(head, "Nose", Vector3.new(0.24, 0.26, 0.2), 0, 4.98, -0.65, SKIN_DARK)
	box(head, "Mustache", Vector3.new(0.75, 0.16, 0.08), 0, 4.8, -0.6, HAIR)
	box(head, "Hair", Vector3.new(1.24, 0.55, 0.3), 0, 5.2, 0.45, HAIR)
	column(head, "HatBrim", 0.12, 2.5, 0, 5.66, 0, STRAW, Enum.Material.Fabric)
	column(head, "HatCrown", 0.6, 1.35, 0, 5.98, 0, STRAW, Enum.Material.Fabric)
	column(head, "HatBand", 0.16, 1.4, 0, 5.8, 0, HAT_BAND, Enum.Material.Fabric)

	-- Arme: hochgekrempelte Ärmel; rechts der leere Melk-Eimer
	for _, side in ipairs({ { "ArmL", -1 }, { "ArmR", 1 } }) do
		local x = side[2] * rig.ShoulderX
		local arm = group(model, side[1], Vector3.new(x, rig.Shoulder, 0))
		box(arm, "Sleeve", Vector3.new(0.72, 1.05, 0.72), x, 3.75, 0, SHIRT, Enum.Material.Fabric)
		box(arm, "SleeveRoll", Vector3.new(0.78, 0.18, 0.78), x, 3.2, 0, SHIRT_LIGHT, Enum.Material.Fabric)
		box(arm, "Forearm", Vector3.new(0.62, 0.95, 0.62), x, 2.65, 0, SKIN)
		box(arm, "Hand", Vector3.new(0.66, 0.4, 0.66), x, 2.0, 0, SKIN)
		if side[2] > 0 then
			local pail = column(arm, "Pail", 0.95, 1, x, 1.07, 0, World.Metal, Enum.Material.Metal)
			pail:SetAttribute("Carried", true)
			local handle = box(arm, "PailHandle", Vector3.new(0.08, 0.5, 0.08), x, 1.68, 0, Color3.fromRGB(90, 94, 102))
			handle:SetAttribute("Carried", true)
		end
	end

	model.PrimaryPart = root
	model.WorldPivot = cf
	return model
end

------------------------------------------------------------------------
-- Wege (der Server schreibt sie als Text-Attribut, der Client läuft sie ab)
------------------------------------------------------------------------
-- Liste von Punkten -> "x,z;x,z;..." (Höhe kommt extra)
function FarmerModel.EncodePath(points)
	local list = {}
	for _, p in ipairs(points) do
		table.insert(list, ("%.2f,%.2f"):format(p.X, p.Z))
	end
	return table.concat(list, ";")
end

function FarmerModel.DecodePath(text, y)
	local points = {}
	for x, z in string.gmatch(text or "", "([%-%d%.]+),([%-%d%.]+)") do
		local px, pz = tonumber(x), tonumber(z)
		if px and pz then
			table.insert(points, Vector3.new(px, y or 0, pz))
		end
	end
	return points
end

-- Wo ist man nach "distance" Studs auf dem Weg? Gibt Punkt, Richtung (Länge 1) und "angekommen" zurück.
function FarmerModel.SamplePath(points, distance)
	local direction = Vector3.new(0, 0, -1)
	if #points == 0 then
		return Vector3.new(), direction, true
	end
	local left = math.max(0, distance)
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		local segment = b - a
		local length = segment.Magnitude
		if length > 1e-6 then
			direction = segment * (1 / length)
			if left <= length then
				return a + direction * left, direction, false
			end
			left -= length
		end
	end
	return points[#points], direction, true
end

return FarmerModel

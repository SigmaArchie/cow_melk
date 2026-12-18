-- FarmBuilder.lua
-- Baut den Bauernhof eines Spielers (nur Deko, ohne Spiel-Logik). Benutzt von CowManager.getFarm.
--
-- Lokale Plot-Koordinaten (siehe CowData.Map und CowData.GetPlotOrigin, Ursprung NICHT in der Mitte):
--   x = -70 .. 70, rundherum ein Holzzaun
--   z = 110       Hof-Tor mit Schild "Farm von ..." – zeigt zum Marktplatz
--   z = 32 .. 110 Hof: Rasen, in der Mitte der Hauptweg (x -5 .. 5)
--                 links:  Mutations-Maschine (z 42), Obstwiese, Biogasanlage (z 66), Scheune + Silo (z 96)
--                 rechts: Milch-Stand (z 49), Brunnen, Hühner, Bauernhaus mit Garten (z 72),
--                         Kürbisse, Weizen und Windmühle (z 98)
--   z = 32        Holzzaun mit offenem Gatter zur Weide
--   z = -70 .. 32 Weide mit den Kühen (6 x 6 Felder, x -48 .. 48, siehe CowData.GetGridCellLocal);
--                 in den Streifen daneben (|x| > 50) Teich, Unterstand, Bäume
-- Der Part "Sign" (Torschild) muss so heißen: das Tutorial zeigt darauf.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CowData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CowData"))
local Palette = require(ReplicatedStorage.Shared:WaitForChild("Palette"))
local FarmProps = require(script.Parent:WaitForChild("FarmProps"))
local DecoModelBuilder = require(ReplicatedStorage.Shared:WaitForChild("DecoModelBuilder"))
local BiogasModelBuilder = require(ReplicatedStorage.Shared:WaitForChild("BiogasModelBuilder"))
local MutationMachineBuilder = require(ReplicatedStorage.Shared:WaitForChild("MutationMachineBuilder"))

local Map = CowData.Map
local World = Palette.World
local Colors = FarmProps.Colors
local part, soft = FarmProps.Part, FarmProps.Soft

local GROUND = Map.GroundTop
local HALF_W = Map.PlotWidth / 2 -- 70
local BACK_Z = Map.PlotBackZ -- -70 (hintere Kante, Weide)
local GATE_Z = Map.PlotFrontZ -- 110 (vordere Kante, Hof-Tor)
local FRONT_Z = Map.PastureFrontZ -- 32 (Zaun zwischen Weide und Hof)
local PATH = 5 -- halbe Breite des Hauptwegs
local ENTRANCE = 7.5 -- halbe Breite des Hof-Tors
local GATE = 5 -- halbe Breite des Weide-Gatters
local FENCE = HALF_W - 1 -- Zaun 1 Stud innerhalb der Plot-Kante

-- Blender-Deko, wenn die Modelle da sind; was es dort nicht gibt, kommt aus FarmProps
local Props = setmetatable({}, {
	__index = function(_, name)
		return DecoModelBuilder.HasModels() and DecoModelBuilder[name] or FarmProps[name]
	end,
})

local FarmBuilder = {}

-- Schild über dem Hof-Tor (beide Seiten beschriftet)
local function buildSign(parent, cframe, ownerName)
	local sign = part(parent, "Sign", Vector3.new(13, 2.6, 0.4), cframe, World.WoodDark, Enum.Material.Wood)
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local surface = Instance.new("SurfaceGui")
		surface.Face = face
		surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		surface.PixelsPerStud = 50
		surface.LightInfluence = 0.2
		surface.Parent = sign
		local text = Instance.new("TextLabel")
		text.Size = UDim2.fromScale(1, 0.86)
		text.BackgroundTransparency = 1
		text.Font = Palette.Fonts.Heading
		text.TextScaled = true
		text.TextColor3 = Palette.Colors.Cream
		text.Text = "🐄 Farm von " .. ownerName
		text.Parent = surface
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 80
		limit.Parent = text
		local padding = Instance.new("UIPadding")
		padding.PaddingLeft = UDim.new(0.05, 0)
		padding.PaddingRight = UDim.new(0.05, 0)
		padding.PaddingTop = UDim.new(0.1, 0)
		padding.Parent = text
		local stripe = Instance.new("Frame")
		stripe.AnchorPoint = Vector2.new(0.5, 1)
		stripe.Position = UDim2.fromScale(0.5, 0.94)
		stripe.Size = UDim2.fromScale(0.8, 0.06)
		stripe.BackgroundColor3 = Palette.Colors.Green
		stripe.BorderSizePixel = 0
		stripe.Parent = surface
	end
	return sign
end

-- flache Fläche auf dem Boden von (x1, z1) bis (x2, z2); top = Höhe über dem Rasen.
-- Flächen, die sich berühren, haben verschiedene Höhen, sonst flackern sie.
local function pave(parent, origin, name, x1, z1, x2, z2, top, color, material)
	local cf = origin * CFrame.new((x1 + x2) / 2, GROUND + top / 2, (z1 + z2) / 2)
	return FarmProps.Strip(parent, name, cf, x2 - x1, z2 - z1, color, material, top)
end

-- runder Platz: Steinrand und Pflaster
local function buildPlaza(parent, origin, x, z, radius)
	local flat = { CanCollide = false, CanQuery = false, CastShadow = false }
	local center = origin * CFrame.new(x, GROUND, z)
	FarmProps.Column(
		parent,
		"PlazaEdge",
		0.14,
		radius * 2,
		center * CFrame.new(0, 0.07, 0),
		World.StoneDark,
		Enum.Material.Cobblestone,
		flat
	)
	FarmProps.Column(
		parent,
		"Plaza",
		0.18,
		radius * 2 - 1.2,
		center * CFrame.new(0, 0.09, 0),
		World.StonePath,
		Enum.Material.Cobblestone,
		flat
	)
end

-- Rasenflecken (flache Scheiben) zwischen z1 und z2, damit die Wiese nicht wie ein Teppich aussieht
local function buildPatches(decor, origin, rng, count, z1, z2)
	for i = 1, count do
		local diameter = rng:NextNumber(14, 26)
		local radius = diameter / 2
		FarmProps.Column(
			decor,
			"MeadowPatch",
			0.04,
			diameter,
			origin
				* CFrame.new(
					rng:NextNumber(-HALF_W + radius, HALF_W - radius),
					GROUND + i * 0.005,
					rng:NextNumber(z1 + radius, z2 - radius)
				),
			i % 2 == 0 and Colors.MeadowDark or Colors.Meadow:Lerp(Colors.MeadowLight, 0.5),
			Enum.Material.Grass,
			{ CanCollide = false, CanQuery = false, CastShadow = false }
		)
	end
end

-- Boden: Weide (sattes Wiesengrün), Hof (gemähter Rasen)
local function buildGround(decor, origin, rng)
	for _, area in ipairs({ { BACK_Z, FRONT_Z, Colors.Meadow }, { FRONT_Z, GATE_Z, Colors.MeadowLight } }) do
		part(
			decor,
			"Ground",
			Vector3.new(Map.PlotWidth, GROUND, area[2] - area[1]),
			origin * CFrame.new(0, GROUND / 2, (area[1] + area[2]) / 2),
			area[3],
			Enum.Material.Grass
		)
	end
	buildPatches(decor, origin, rng, 7, BACK_Z, FRONT_Z)
	buildPatches(decor, origin, rng, 5, FRONT_Z, GATE_Z)
end

-- Wege: gepflasterter Hauptweg mit Randsteinen, Abzweige zu allen Stationen, Erde nur vor der Scheune
local function buildPaths(decor, origin)
	local cobble, dirt = Enum.Material.Cobblestone, Enum.Material.Ground
	local edge = PATH + 0.5
	local function path(name, x1, z1, x2, z2, top, color, material)
		pave(decor, origin, name, x1, z1, x2, z2, top, color or World.StonePath, material or cobble)
	end
	path("Path", -PATH, FRONT_Z, PATH, GATE_Z, 0.12)
	-- links: Mutations-Maschine, Vorplatz der Biogasanlage, Hof vor der Scheune
	path("PathMachine", -11, 40, -PATH, 44, 0.1)
	path("PlantYard", -20, 52, -PATH, 80, 0.1, World.Stone, Enum.Material.Concrete)
	path("BarnYard", -39.9, 86, -PATH, 103.5, 0.1, Colors.Dirt, dirt)
	-- rechts: Platz am Milch-Stand mit Weg zum Brunnen, Weg zum Haus, Feldweg zur Windmühle
	path("StandYard", PATH, 43, 18, 58, 0.1)
	path("PathWell", 18, 45.5, 23, 48.5, 0.1)
	path("PathHouse", PATH, 73, 36.4, 77, 0.1)
	path("FieldTrack", PATH, 88, 48.5, 91, 0.1, Colors.Dirt, dirt)
	path("FieldTrack", 45.5, 91, 48.5, 99.5, 0.1, Colors.Dirt, dirt)
	path("FieldTrack", 48.5, 96.5, 52.5, 99.5, 0.1, Colors.Dirt, dirt)
	-- Randsteine (Lücken bei den Abzweigen)
	local kerbs = {
		[-1] = { { 33, 40 }, { 44, 52 }, { 80, 86 }, { 103.5, 107.4 } },
		[1] = { { 33, 43 }, { 58, 73 }, { 77, 88 }, { 91, 107.4 } },
	}
	for side, pieces in pairs(kerbs) do
		for _, piece in ipairs(pieces) do
			local x1, x2 = math.min(side * PATH, side * edge), math.max(side * PATH, side * edge)
			path("Kerb", x1, piece[1], x2, piece[2], 0.28, World.StoneDark, Enum.Material.Concrete)
		end
	end
end

-- Holzzaun rundherum, Zaun zwischen Hof und Weide mit offenem Gatter
local function buildFences(decor, origin)
	local y = GROUND
	local function fence(x1, z1, x2, z2, options)
		Props.Fence(decor, origin, Vector3.new(x1, y, z1), Vector3.new(x2, y, z2), options)
	end
	local back, front = BACK_Z + 1, GATE_Z - 1
	fence(-FENCE, back, FENCE, back, { Rails = 3 })
	fence(-FENCE, back, -FENCE, front, { Rails = 3 })
	fence(FENCE, back, FENCE, front, { Rails = 3 })
	fence(-FENCE, front, -ENTRANCE - 1.2, front)
	fence(ENTRANCE + 1.2, front, FENCE, front)
	-- Weide-Zaun mit Gatter in der Mitte
	fence(-FENCE, FRONT_Z, -GATE, FRONT_Z, { Rails = 3 })
	fence(GATE, FRONT_Z, FENCE, FRONT_Z, { Rails = 3 })
	for _, x in ipairs({ -GATE, GATE }) do
		part(
			decor,
			"GatePost",
			Vector3.new(0.9, 5, 0.9),
			origin * CFrame.new(x, y + 2.5, FRONT_Z),
			World.WoodDark,
			Enum.Material.Wood
		)
	end
	-- offener Gatterflügel (an x = +GATE angeschlagen, in die Weide geschwenkt)
	local hinge = origin * CFrame.new(GATE, y, FRONT_Z) * CFrame.Angles(0, math.rad(-70), 0)
	local leaf = GATE * 2 - 0.6
	for _, height in ipairs({ 1.2, 2.4, 3.6 }) do
		soft(
			decor,
			"GateRail",
			Vector3.new(leaf, 0.35, 0.25),
			hinge * CFrame.new(-leaf / 2, height, 0),
			World.WoodLight,
			Enum.Material.Wood
		)
	end
	soft(
		decor,
		"GateBrace",
		Vector3.new(math.sqrt(leaf * leaf + 2.4 * 2.4), 0.3, 0.2),
		hinge * CFrame.new(-leaf / 2, 2.4, 0) * CFrame.Angles(0, 0, math.atan2(2.4, leaf)),
		World.WoodLight,
		Enum.Material.Wood
	)
end

-- Hof-Tor: zwei Steinpfeiler mit Laternen, Holzbalken und Namensschild
local function buildEntrance(decor, origin, ownerName)
	local z = GATE_Z - 1
	for _, x in ipairs({ -ENTRANCE, ENTRANCE }) do
		part(
			decor,
			"GatePillar",
			Vector3.new(2.2, 6, 2.2),
			origin * CFrame.new(x, GROUND + 3, z),
			World.StoneDark,
			Enum.Material.Cobblestone
		)
		soft(
			decor,
			"GatePillarCap",
			Vector3.new(2.7, 0.4, 2.7),
			origin * CFrame.new(x, GROUND + 6.2, z),
			World.Stone,
			Enum.Material.Concrete
		)
		local lamp = soft(
			decor,
			"GateLamp",
			Vector3.new(1, 1.3, 1),
			origin * CFrame.new(x, GROUND + 7.05, z),
			World.Lantern,
			Enum.Material.Neon
		)
		if x > 0 then
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 222, 165)
			light.Brightness = 1
			light.Range = 18
			light.Shadows = false
			light.Parent = lamp
		end
		part(
			decor,
			"GatePost",
			Vector3.new(0.9, 4, 0.9),
			origin * CFrame.new(x, GROUND + 8.6, z),
			World.WoodDark,
			Enum.Material.Wood
		)
	end
	part(
		decor,
		"GateBeam",
		Vector3.new(ENTRANCE * 2 + 2.4, 0.9, 1),
		origin * CFrame.new(0, GROUND + 10.9, z),
		World.Wood,
		Enum.Material.Wood
	)
	buildSign(decor, origin * CFrame.new(0, GROUND + 12.8, z), ownerName)
end

-- Weide: die Felder der Kühe (|x| < 48) bleiben frei, in den Streifen daneben stehen Teich, Unterstand,
-- Bäume, Büsche und Steine. Nur Wildblumen wachsen überall (nichts kollidiert).
local function buildPastureDecor(decor, origin, rng)
	local function at(x, z, yaw)
		return origin * CFrame.new(x, GROUND, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	end
	for _ = 1, 5 do
		Props.Wildflowers(decor, at(rng:NextNumber(-44, 44), rng:NextNumber(BACK_Z + 6, FRONT_Z - 6)), 2.2, 4, rng)
	end

	-- links: Teich mit Enten (Steg zeigt nach vorne), Bäume
	Props.Pond(decor, at(-59, -18), 6, rng)
	for _, spot in ipairs({ { -60, 20, 1.1 }, { -61, 3, 0.95 }, { -60, -40, 1.15 }, { -61, -59, 1 } }) do
		Props.Tree(decor, at(spot[1], spot[2]), { Scale = spot[3], Rng = rng })
	end
	-- rechts: Unterstand mit Heuraufe, Wassertrog, Bäume
	Props.Shelter(decor, at(61.5, -10, 90))
	Props.HayRack(decor, at(63.9, -10, 90), 6)
	Props.Trough(decor, at(57, 2.5, 90), 6)
	for _, spot in ipairs({ { 60, 20, 1 }, { 60, -32, 1.1 }, { 61, -60, 1.15 } }) do
		Props.Tree(decor, at(spot[1], spot[2]), { Scale = spot[3], Rng = rng })
	end
	Props.Pine(decor, at(61, -46), 1.1)

	for _, spot in ipairs({ { -53, 9.5 }, { -55, -50 }, { 55, 10.5 }, { 53, -50.5 } }) do
		Props.Bush(decor, at(spot[1], spot[2], rng:NextInteger(0, 359)), rng:NextNumber(0.8, 1.1))
	end
	for _, spot in ipairs({ { -65, -29.5 }, { -66.5, 11.5 }, { 66, -22.5 }, { 66, 11 } }) do
		Props.Rock(decor, at(spot[1], spot[2], rng:NextInteger(0, 359)), rng:NextNumber(0.7, 1))
	end
	for _, spot in ipairs({ { -53, 27 }, { -53, -33 }, { 53, 27 }, { 53, -41 } }) do
		Props.Wildflowers(decor, at(spot[1], spot[2]), 2.4, 5, rng)
	end
end

-- linke Hofseite: Mutations-Maschine, Obstwiese, Biogasanlage, Scheune mit Silo und Traktor
local function buildLeftYard(decor, origin, at, rng)
	-- Mutations-Maschine auf eigenem runden Platz, Schild zeigt zum Hauptweg
	-- (den Prompt "Mutation" setzt MutationManager)
	local machine = CowData.MutationMachine
	buildPlaza(decor, origin, machine.X, machine.Z, 6.5)
	MutationMachineBuilder.Build(at(machine.X, machine.Z, machine.Yaw)).Parent = decor
	Props.Lantern(decor, at(machine.X - 5.5, machine.Z - 5.5, -135), true)
	Props.Lantern(decor, at(machine.X - 5.5, machine.Z + 5.5, -45), false)

	-- Biogasanlage (bringt ihre eigene Bodenplatte mit, 28 x 34): Trichter zeigt zum Vorplatz,
	-- den Prompt "Abladen" setzt ManureManager. Dieses Gelände und der Vorplatz bleiben frei.
	local manure = CowData.Manure
	BiogasModelBuilder.BuildPlant(at(manure.PlantX, manure.PlantZ, manure.PlantYaw)).Parent = decor
	Props.Hedge(decor, at(-34, 84.4), 27)

	-- Obstwiese mit Bienenstöcken hinter der Anlage, Wassertrog am Weide-Zaun
	local orchard = { { -32, 41.5 }, { -43, 41.5 }, { -62, 41 }, { -61, 51 }, { -61, 61.5 }, { -62, 72.5 } }
	for i, spot in ipairs(orchard) do
		Props.Tree(decor, at(spot[1], spot[2]), { Scale = 0.9 + (i % 3) * 0.08, Fruit = i % 2 == 1, Rng = rng })
	end
	Props.Beehive(decor, at(-53, 38, 160))
	Props.Beehive(decor, at(-53, 42, 180))
	Props.Wildflowers(decor, at(-53, 46.5), 2, 6, rng)
	Props.Wildflowers(decor, at(-53, 68), 2, 6, rng)
	Props.Trough(decor, at(-37.5, 34.6), 6)

	-- Scheune (Tor zeigt zum Hauptweg) und Silo daneben
	Props.Barn(decor, at(-53, 96, -90))
	Props.Silo(decor, at(-63, 81.8, -90), 18, 7)
	Props.Tractor(decor, at(-20, 100.2, -90))
	Props.Cart(decor, at(-33.5, 101.2, -90))
	Props.HayBale(decor, at(-29, 87.8))
	Props.HayBale(decor, at(-25.4, 87.8))
	Props.HayBale(decor, at(-27.2, 87.8, 6) * CFrame.new(0, 1.8, 0))
	Props.RoundBale(decor, at(-20, 88.2))
	Props.RoundBale(decor, at(-16, 88.2))
	Props.Crate(decor, at(-37.5, 88, 12), 1.8)
	Props.Crate(decor, at(-34.8, 87.8, -8), 1.5)
end

-- rechte Hofseite: Milch-Stand (baut CowManager), Brunnen, Hühner, Bauernhaus mit Garten, Felder, Windmühle
local function buildRightYard(decor, origin, at, rng)
	Props.FlowerBed(decor, at(14, 36.5), 10, 2.4, rng)
	Props.HayRack(decor, at(30, 34.9), 6)
	Props.MilkCans(decor, at(11.5, 56), 3)
	Props.Crate(decor, at(16, 56, 10), 1.6)

	-- Brunnenplatz mit Bank
	buildPlaza(decor, origin, 28, 47, 6)
	Props.Well(decor, at(28, 47))
	Props.Bench(decor, at(28, 54.8))

	-- Hühnerauslauf mit niedrigem Zaun, dahinter zwei Bäume
	local y = GROUND
	local corners = {
		Vector3.new(39, y, 37.5),
		Vector3.new(57, y, 37.5),
		Vector3.new(57, y, 53.5),
		Vector3.new(39, y, 53.5),
	}
	for i, corner in ipairs(corners) do
		Props.Fence(decor, origin, corner, corners[i % 4 + 1], { Height = 2.4, Spacing = 9, Color = World.WoodLight })
	end
	Props.ChickenCoop(decor, at(52.5, 45.5, 90))
	for _, spot in ipairs({ { 42, 41, 70 }, { 44.5, 49.5, 140 }, { 42, 46, -30 }, { 51, 50.8, 200 } }) do
		Props.Chicken(decor, at(spot[1], spot[2], spot[3]))
	end
	Props.Tree(decor, at(63.5, 39.5), { Scale = 0.95, Rng = rng })
	Props.Tree(decor, at(63.5, 51), { Scale = 1.05, Rng = rng })

	-- Bauernhaus (Tür bei z = 75) mit Garten hinter Hecken
	Props.Farmhouse(decor, at(44, 72, 90))
	Props.Hedge(decor, at(28, 66.3, 90), 11)
	Props.Hedge(decor, at(28, 81.9, 90), 7)
	Props.Hedge(decor, at(44, 60), 33.2)
	Props.Hedge(decor, at(44, 86.2), 33.2)
	Props.FlowerBed(decor, at(32.5, 67), 3, 8, rng)
	Props.FlowerBed(decor, at(32.5, 81.2), 3, 5, rng)
	Props.Tree(decor, at(56.5, 66), { Scale = 0.9, Fruit = true, Rng = rng })
	Props.Tree(decor, at(56.5, 79), { Scale = 0.9, Fruit = true, Rng = rng })
	Props.Sunflowers(decor, at(64.5, 73, 90), 8, rng)

	-- Rasen zwischen Hauptweg und Garten: Schattenbaum mit Bank, Blumenbeet
	Props.Tree(decor, at(18, 64), { Scale = 1, Rng = rng })
	Props.Bench(decor, at(18, 70.7, 180))
	Props.FlowerBed(decor, at(17, 82.5), 12, 3.4, rng)

	-- Felder und Windmühle (Flügel zeigen zum Hauptweg)
	Props.PumpkinPatch(decor, at(16.5, 98), 13, 10, rng)
	Props.WheatField(decor, at(34.5, 99.5), 18, 13.5)
	Props.Windmill(decor, at(57.5, 98, 90))
end

-- Hof: beide Seiten, Laternen am Hauptweg, Blumen und Briefkasten am Tor
local function buildYard(decor, origin, rng)
	local function at(x, z, yaw)
		return origin * CFrame.new(x, GROUND, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
	end
	buildPaths(decor, origin)
	buildLeftYard(decor, origin, at, rng)
	buildRightYard(decor, origin, at, rng)

	-- Laternen abwechselnd links und rechts, nur zwei mit echtem Licht
	Props.Lantern(decor, at(-6.8, 49.5, -90), false)
	Props.Lantern(decor, at(-6.8, 83, -90), true)
	Props.Lantern(decor, at(6.8, 39.8, 90), false)
	Props.Lantern(decor, at(6.8, 65, 90), true)
	Props.Lantern(decor, at(6.8, 93, 90), false)

	Props.FlowerBed(decor, at(-17, 106.4), 14, 2.4, rng)
	Props.FlowerBed(decor, at(17, 106.4), 14, 2.4, rng)
	Props.Mailbox(decor, at(-7.6, 105.4, 180))
	Props.Bush(decor, at(-29, 106), 0.9)
	Props.Bush(decor, at(-36, 106), 0.8)
end

-- Baut alles in einen neuen Folder "Decor" im Farm-Model.
-- Rückgabe: decor, { StandCFrame = Milch-Stand (Kundenseite -Z), SpawnCFrame = Spawn auf dem Hof }
function FarmBuilder.Build(model, origin, slot, ownerName)
	local rng = Random.new(1000 + slot * 37)
	local decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = model

	buildGround(decor, origin, rng)
	buildFences(decor, origin)
	buildEntrance(decor, origin, ownerName)
	buildPastureDecor(decor, origin, rng)
	buildYard(decor, origin, rng)

	return decor,
		{
			-- Milch-Stand rechts vom Weg, Kunden stehen auf dem Weg (-Z des Stands zeigt nach -X)
			StandCFrame = origin * CFrame.new(13, GROUND, 49) * CFrame.Angles(0, math.rad(90), 0),
			-- auf dem Hof vor dem Weide-Gatter, Blick zu den Kühen (-Z)
			SpawnCFrame = origin * CFrame.new(0, GROUND + 4, 44),
		}
end

return FarmBuilder

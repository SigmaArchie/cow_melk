-- DecoModelBuilder.lua (ModuleScript, Server UND Client)
-- Deko aus den Blender-Teilen in ReplicatedStorage.Assets.DecoParts (erzeugt von tools/make_deco.py,
-- Maße in DecoMeshData.lua). Gleiche Funktionen und Parameter wie FarmProps.lua, damit man umschalten kann:
--
--   local Props = DecoModelBuilder.HasModels() and DecoModelBuilder or FarmProps
--   Props.Tree(parent, cf, { Fruit = true })
--
-- Funktionen: Tree(parent, cf, options{Scale, Fruit, Shade, Rng}), Pine(parent, cf, scale),
--   Lantern(parent, cf, withLight), Bench(parent, cf), HayBale(parent, cf), RoundBale(parent, cf),
--   Barrel(parent, cf, scale), Trough(parent, cf, length), Fence(parent, cf, from, to, options)
-- cf = Boden-Mitte, Vorderseite = -Z (wie FarmProps). Fehlt das Modell, kommen einfache Ersatz-Blöcke.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(script.Parent:WaitForChild("Palette"))
local DecoMeshData = require(script.Parent:WaitForChild("DecoMeshData"))

local Builder = {}

local World = Palette.World
local M = Enum.Material

local LEAF_DARK = Color3.fromRGB(58, 122, 60)
local LEAF_LIGHT = Color3.fromRGB(104, 170, 82)

-- Farbe, Material, Kollision je Teil (Soft = man läuft hindurch, wie in FarmProps)
local STYLE = {
	Baum_Stamm = { Color = World.WoodDark, Material = M.Wood, Collide = true },
	Baum_Krone = { Color = LEAF_LIGHT, Material = M.Grass },
	Baum_Aepfel = { Color = Color3.fromRGB(216, 54, 50), Material = M.SmoothPlastic, NoShadow = true },
	Tanne_Stamm = { Color = World.WoodDark, Material = M.Wood, Collide = true },
	Tanne_Nadeln = { Color = Color3.fromRGB(46, 104, 70), Material = M.Grass },
	Laterne_Pfosten = { Color = World.WoodDark, Material = M.Wood, Collide = true },
	Laterne_Gehaeuse = { Color = Color3.fromRGB(60, 62, 68), Material = M.Metal },
	Laterne_Glas = { Color = World.Lantern, Material = M.Neon, NoShadow = true },
	Bank_Holz = { Color = World.WoodLight, Material = M.Wood, Collide = true },
	Bank_Gestell = { Color = World.WoodDark, Material = M.Wood, Collide = true },
	Heuballen = { Color = World.Hay, Material = M.Fabric, Collide = true },
	Heuballen_Schnur = { Color = Color3.fromRGB(196, 150, 70), Material = M.Fabric, NoShadow = true },
	Rundballen = { Color = World.Hay, Material = M.Fabric, Collide = true },
	Fass_Holz = { Color = Color3.fromRGB(150, 98, 56), Material = M.Wood, Collide = true },
	Fass_Reifen = { Color = Color3.fromRGB(80, 84, 92), Material = M.Metal },
	Trog_Holz = { Color = World.Wood, Material = M.WoodPlanks, Collide = true },
	Trog_Wasser = { Color = Color3.fromRGB(86, 168, 222), Material = M.Glass, Transparency = 0.2, NoShadow = true },
	Zaun_Pfosten = { Color = World.WoodDark, Material = M.Wood, Collide = true },
	Zaun_Latte = { Color = World.Wood, Material = M.Wood, Collide = true },
}

------------------------------------------------------------------------
-- Vorlage prüfen (einmal)
------------------------------------------------------------------------
local template = nil -- nil = noch nicht geprüft, false = nicht benutzbar

local function getTemplate()
	if template ~= nil then
		return template or nil
	end
	template = false
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("DecoParts")
	if not folder then
		return nil
	end
	for name, data in pairs(DecoMeshData.Parts) do
		local part = folder:FindFirstChild(name, true)
		if not (part and part:IsA("MeshPart")) then
			warn(
				"[DecoModelBuilder] DecoParts: Teil fehlt oder ist kein MeshPart: "
					.. name
					.. " – nehme Ersatz-Blöcke"
			)
			return nil
		end
		local a = part.Size / part.Size.Magnitude
		local b = data.Size / data.Size.Magnitude
		if (a - b).Magnitude > 0.05 then
			warn("[DecoModelBuilder] DecoParts: " .. name .. " hat falsche Maße/Drehung – nehme Ersatz-Blöcke")
			return nil
		end
	end
	template = folder
	return folder
end

-- true, wenn die Blender-Modelle benutzt werden (sonst Ersatz-Blöcke)
function Builder.HasModels()
	return getTemplate() ~= nil
end

------------------------------------------------------------------------
-- Bauen
------------------------------------------------------------------------
-- Ein Teil an seinen Platz: cf = Boden-Mitte der Deko, scale = Vector3 (Streckung)
local function placePart(model, name, cf, scale, color)
	local data = DecoMeshData.Parts[name]
	local style = STYLE[name] or {}
	local source = getTemplate()
	local part
	if source then
		part = source:FindFirstChild(name, true):Clone()
		part.TextureID = ""
	else
		part = Instance.new("Part") -- Ersatz: Block in der Größe des Teils
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
	end
	part.Name = name
	part.Size = data.Size * scale
	part.CFrame = cf * CFrame.new(data.Center * scale)
	part.Color = color or style.Color or World.Wood
	part.Material = style.Material or M.SmoothPlastic
	part.Transparency = style.Transparency or 0
	part.Anchored = true
	part.CanCollide = style.Collide == true
	part.CanQuery = style.Collide == true
	part.CastShadow = not style.NoShadow
	part.Parent = model
	return part
end

local function newModel(parent, name, cf)
	local model = Instance.new("Model")
	model.Name = name
	model.WorldPivot = cf
	model.Parent = parent
	return model
end

local function build(parent, kind, name, cf, scale, colors)
	local model = newModel(parent, name, cf)
	for _, partName in ipairs(DecoMeshData.Deco[kind]) do
		placePart(model, partName, cf, scale, colors and colors[partName])
	end
	return model
end

-- Laubbaum (options: Scale, Fruit = Äpfel, Shade 0..1 Laubfarbe, Rng)
function Builder.Tree(parent, cf, options)
	options = options or {}
	local s = options.Scale or 1
	local rng = options.Rng or Random.new(7)
	local shade = options.Shade or rng:NextNumber()
	-- jeder Baum etwas anders gedreht, damit ein Wald nicht gleich aussieht
	local turned = cf * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	return build(
		parent,
		options.Fruit and "Apfelbaum" or "Baum",
		options.Fruit and "AppleTree" or "Tree",
		turned,
		Vector3.one * s,
		{
			Baum_Krone = LEAF_DARK:Lerp(LEAF_LIGHT, shade),
		}
	)
end

function Builder.Pine(parent, cf, scale)
	return build(parent, "Tanne", "Pine", cf, Vector3.one * (scale or 1))
end

function Builder.Lantern(parent, cf, withLight)
	local model = build(parent, "Laterne", "Lantern", cf, Vector3.one)
	if withLight then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 222, 165)
		light.Brightness = 1
		light.Range = 16
		light.Shadows = false
		light.Parent = model:FindFirstChild("Laterne_Glas")
	end
	return model
end

function Builder.Bench(parent, cf)
	return build(parent, "Bank", "Bench", cf, Vector3.one)
end

function Builder.HayBale(parent, cf)
	return build(parent, "Heuballen", "HayBale", cf, Vector3.one)
end

-- liegt, Achse entlang X (wie FarmProps)
function Builder.RoundBale(parent, cf)
	return build(parent, "Rundballen", "RoundBale", cf, Vector3.one)
end

-- Holzfass (neu, gibt es in FarmProps nicht)
function Builder.Barrel(parent, cf, scale)
	return build(parent, "Fass", "Barrel", cf, Vector3.one * (scale or 1))
end

-- Wassertrog, Länge entlang X (Standard 6 wie FarmProps)
function Builder.Trough(parent, cf, length)
	local l = length or 6
	local model = newModel(parent, "Trough", cf)
	local stretch = Vector3.new(l / 6, 1, 1)
	placePart(model, "Trog_Holz", cf, stretch)
	placePart(model, "Trog_Wasser", cf, stretch)
	return model
end

-- Holzzaun von from nach to (beides in den Koordinaten von cf).
-- options: Rails (Anzahl Latten), Spacing (Pfostenabstand), Height, Color, PostColor
function Builder.Fence(parent, cf, from, to, options)
	options = options or {}
	local delta = to - from
	local length = delta.Magnitude
	if length < 0.5 then
		return nil
	end
	local height = options.Height or 3.8
	local rails = options.Rails or 2
	local direction = delta.Unit
	local model = newModel(parent, "Fence", cf * CFrame.new(from))
	local postData = DecoMeshData.Parts.Zaun_Pfosten
	local postScale = Vector3.new(1, height / postData.Size.Y, 1)
	local posts = math.max(1, math.floor(length / (options.Spacing or 8) + 0.5))
	for i = 0, posts do
		local position = from + direction * (length * i / posts)
		placePart(model, "Zaun_Pfosten", cf * CFrame.new(position), postScale, options.PostColor)
	end
	-- Latten: 1 Stud lang entlang X gebaut -> auf die Zaunlänge strecken und in Zaunrichtung drehen
	local railData = DecoMeshData.Parts.Zaun_Latte
	local middle = from + delta / 2
	local along = CFrame.lookAt(middle, middle + direction) * CFrame.Angles(0, math.rad(90), 0)
	for r = 1, rails do
		local y = height * (r / (rails + 1)) + 0.15
		local rail = placePart(model, "Zaun_Latte", CFrame.new(), Vector3.new(length, 1, 1), options.Color)
		rail.CFrame = cf * (along + Vector3.new(0, y, 0))
		rail.Size = Vector3.new(length, railData.Size.Y, railData.Size.Z)
	end
	return model
end

return Builder

-- BiogasModelBuilder.lua (ModuleScript, Server UND Client)
-- Cow Farm 2.0, Schritt 1: Biogasanlage, Kuhfladen und Schubkarre aus den Blender-Teilen in
-- ReplicatedStorage.Assets.BiogasParts (erzeugt von tools/make_biogas.py, Maße in BiogasMeshData.lua).
-- Fehlt das Modell oder passt ein Teil nicht, entstehen einfache Ersatz-Blöcke – das Spiel läuft trotzdem.
-- Schnittstelle zu Server/Client: siehe ARBEIT.md, "Schritt 1: Mist + Biogas".
--
--   local Biogas = require(ReplicatedStorage.Shared.BiogasModelBuilder)
--   local plant = Biogas.BuildPlant(cframe)          -- Teile "DepositPoint" (unsichtbar, am Trichter) und "Biogas_Kuppel"
--   local fladen = Biogas.BuildManure(cframe, golden) -- Model "Manure" mit PrimaryPart "Fladen_Mist"
--   local cart, setFill = Biogas.BuildCart(cframe)   -- setFill(0..1) zeigt den Mist in der Wanne
--
-- cframe = Boden-Mitte, Vorderseite = -Z (wie bei den Shops). Alle Teile sind verankert.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Palette = require(script.Parent:WaitForChild("Palette"))
local BiogasMeshData = require(script.Parent:WaitForChild("BiogasMeshData"))

local Builder = {}

local World = Palette.World
local M = Enum.Material

Builder.Colors = {
	Manure = Color3.fromRGB(92, 64, 40),
	Golden = Color3.fromRGB(240, 190, 60),
	Dome = Color3.fromRGB(96, 176, 80),
	DomeFull = Color3.fromRGB(150, 230, 110),
}

local STYLE = {
	Biogas_Tank = { Color = Color3.fromRGB(186, 182, 172), Material = M.Concrete, Collide = true },
	Biogas_Kuppel = { Color = Builder.Colors.Dome, Material = M.SmoothPlastic, Collide = true },
	Biogas_Haus = { Color = World.Wood, Material = M.WoodPlanks, Collide = true },
	Biogas_Dach = { Color = Color3.fromRGB(170, 60, 48), Material = M.SmoothPlastic, Collide = true },
	Biogas_Rohre = { Color = Color3.fromRGB(150, 156, 166), Material = M.Metal },
	Biogas_Trichter = { Color = Color3.fromRGB(90, 96, 106), Material = M.Metal, Collide = true },
	Biogas_Schild = { Color = World.WoodLight, Material = M.Wood },
	Fladen_Mist = { Color = Builder.Colors.Manure, Material = M.SmoothPlastic },
	Karre_Wanne = { Color = Color3.fromRGB(70, 140, 80), Material = M.Metal },
	Karre_Gestell = { Color = World.Wood, Material = M.Wood },
	Karre_Rad = { Color = Color3.fromRGB(40, 40, 44), Material = M.SmoothPlastic },
	Karre_Mist = { Color = Builder.Colors.Manure, Material = M.SmoothPlastic },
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
	local folder = assets and assets:FindFirstChild("BiogasParts")
	if not folder then
		return nil
	end
	for name, data in pairs(BiogasMeshData.Parts) do
		local part = folder:FindFirstChild(name, true)
		if not (part and part:IsA("MeshPart")) then
			warn(
				"[BiogasModelBuilder] BiogasParts: Teil fehlt oder ist kein MeshPart: "
					.. name
					.. " – nehme Ersatz-Blöcke"
			)
			return nil
		end
		local a = part.Size / part.Size.Magnitude
		local b = data.Size / data.Size.Magnitude
		if (a - b).Magnitude > 0.05 then
			warn("[BiogasModelBuilder] BiogasParts: " .. name .. " hat falsche Maße/Drehung – nehme Ersatz-Blöcke")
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

local function placePart(model, name, cf, scale)
	local data = BiogasMeshData.Parts[name]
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
	scale = scale or 1
	part.Name = name
	part.Size = data.Size * scale
	part.CFrame = cf * CFrame.new(data.Center * scale)
	part.Color = style.Color or World.Wood
	part.Material = style.Material or M.SmoothPlastic
	part.Anchored = true
	part.CanCollide = style.Collide == true
	part.CanTouch = false
	part.Parent = model
	return part
end

local function newModel(name, cf)
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.4, 0.4, 0.4)
	root.CFrame = cf
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Parent = model
	model.PrimaryPart = root
	return model
end

------------------------------------------------------------------------
-- Biogasanlage
------------------------------------------------------------------------
-- Gibt das Modell zurück (ohne Parent). Teil "DepositPoint" = unsichtbarer Block über dem Trichter:
-- dort setzt der Server den ProximityPrompt "Abladen" hin. Schild-Text: Builder.SetSign(plant, text).
function Builder.BuildPlant(cf)
	local model = newModel("BiogasPlant", cf)
	for _, name in ipairs(BiogasMeshData.Models.Anlage) do
		placePart(model, name, cf)
	end
	local deposit = Instance.new("Part")
	deposit.Name = "DepositPoint"
	deposit.Size = Vector3.new(3, 3, 3)
	deposit.CFrame = cf * CFrame.new(BiogasMeshData.Hopper)
	deposit.Transparency = 1
	deposit.Anchored = true
	deposit.CanCollide = false
	deposit.CanTouch = false
	deposit.Parent = model
	Builder.SetSign(model, "BIOGAS")
	return model
end

-- Text auf das Schild am Technik-Häuschen (Vorderseite -Z)
function Builder.SetSign(plant, text)
	local board = plant:FindFirstChild("Biogas_Schild")
	if not board then
		return nil
	end
	local gui = board:FindFirstChild("SignGui") or Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0.3
	gui.Parent = board
	local label = gui:FindFirstChild("Text") or Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Palette.Fonts.Heading
	label.TextScaled = true
	label.TextColor3 = Palette.Colors.Cream
	label.Text = text
	label.Parent = gui
	local stroke = label:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	stroke.Color = Palette.Colors.Outline
	stroke.Thickness = 3
	stroke.Parent = label
	return gui
end

------------------------------------------------------------------------
-- Kuhfladen
------------------------------------------------------------------------
-- golden = true: glänzt gold, funkelt und leuchtet leicht. Jeder Fladen zufällig gedreht.
function Builder.BuildManure(cf, golden)
	local model = Instance.new("Model")
	model.Name = "Manure"
	local turned = cf * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local part = placePart(model, "Fladen_Mist", turned, golden and 1.15 or 1)
	part.CanQuery = false
	part.CastShadow = true
	if golden then
		part.Color = Builder.Colors.Golden
		part.Material = M.Metal
		part.Reflectance = 0.25
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Name = "Sparkle"
		sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 236, 140))
		sparkle.LightEmission = 1
		sparkle.Rate = 6
		sparkle.Lifetime = NumberRange.new(0.6, 1.2)
		sparkle.Speed = NumberRange.new(0.5, 1.5)
		sparkle.Size = NumberSequence.new(0.18, 0)
		sparkle.SpreadAngle = Vector2.new(60, 60)
		sparkle.Parent = part
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 214, 90)
		light.Brightness = 1.2
		light.Range = 8
		light.Shadows = false
		light.Parent = part
	end
	model.PrimaryPart = part
	return model
end

------------------------------------------------------------------------
-- Schubkarre
------------------------------------------------------------------------
-- Gibt (model, setFill) zurück. setFill(0..1) zeigt, wie voll die Wanne ist (0 = leer).
function Builder.BuildCart(cf)
	local model = newModel("Wheelbarrow", cf)
	for _, name in ipairs(BiogasMeshData.Models.Schubkarre) do
		placePart(model, name, cf)
	end
	local mist = model:FindFirstChild("Karre_Mist")
	local data = BiogasMeshData.Parts.Karre_Mist
	local bottom = data.Center.Y - data.Size.Y / 2
	local function setFill(ratio)
		ratio = math.clamp(ratio or 0, 0, 1)
		mist.Transparency = ratio <= 0 and 1 or 0
		local height = math.max(data.Size.Y * ratio, 0.05)
		mist.Size = Vector3.new(data.Size.X, height, data.Size.Z)
		mist.CFrame = cf * CFrame.new(data.Center.X, bottom + height / 2, data.Center.Z)
	end
	setFill(0)
	return model, setFill
end

return Builder

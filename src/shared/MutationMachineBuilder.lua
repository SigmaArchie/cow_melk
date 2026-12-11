-- MutationMachineBuilder.lua (ModuleScript, Server UND Client)
-- Cow Farm 2.0, Schritt 2: die Mutations-Maschine aus den Blender-Teilen in ReplicatedStorage.Assets.MachineParts
-- (erzeugt von tools/make_machine.py, Maße in MachineMeshData.lua). Fehlt das Modell, kommen Ersatz-Blöcke.
--
--   local Machine = require(ReplicatedStorage.Shared.MutationMachineBuilder)
--   local model = Machine.Build(cframe)   -- Model "MutationMachine", Teil "InteractPoint" für den ProximityPrompt
--   Machine.Flash(model, color)           -- (Client) blitzt und leuchtet kurz in der Farbe des Ergebnisses
--
-- cframe = Boden-Mitte, Vorderseite = -Z. Schnittstelle: ARBEIT.md "Schritt 2".

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Palette = require(script.Parent:WaitForChild("Palette"))
local MachineMeshData = require(script.Parent:WaitForChild("MachineMeshData"))

local Builder = {}

local M = Enum.Material

Builder.LiquidColor = Color3.fromRGB(130, 255, 120)

local STYLE = {
	Maschine_Gehaeuse = { Color = Color3.fromRGB(64, 150, 150), Material = M.Metal, Collide = true },
	Maschine_Glas = { Color = Color3.fromRGB(200, 236, 255), Material = M.Glass, Transparency = 0.55, Collide = true },
	Maschine_Fluessigkeit = { Color = Builder.LiquidColor, Material = M.Neon, Transparency = 0.15 },
	Maschine_Spule = { Color = Color3.fromRGB(205, 120, 60), Material = M.Metal },
	Maschine_Antenne = { Color = Color3.fromRGB(150, 156, 166), Material = M.Metal },
	Maschine_Hebel = { Color = Color3.fromRGB(90, 96, 106), Material = M.Metal },
	Maschine_Knauf = { Color = Color3.fromRGB(226, 58, 58), Material = M.SmoothPlastic },
	Maschine_Lampen = { Color = Color3.fromRGB(255, 220, 90), Material = M.Neon },
	Maschine_Schild = { Color = Palette.World.WoodLight, Material = M.Wood },
	Maschine_Rohr = { Color = Color3.fromRGB(150, 156, 166), Material = M.Metal },
}

local template = nil -- nil = noch nicht geprüft, false = nicht benutzbar

local function getTemplate()
	if template ~= nil then
		return template or nil
	end
	template = false
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local folder = assets and assets:FindFirstChild("MachineParts")
	if not folder then
		return nil
	end
	for name, data in pairs(MachineMeshData.Parts) do
		local part = folder:FindFirstChild(name, true)
		if not (part and part:IsA("MeshPart")) then
			warn("[MutationMachineBuilder] MachineParts: Teil fehlt: " .. name .. " – nehme Ersatz-Blöcke")
			return nil
		end
		local a = part.Size / part.Size.Magnitude
		local b = data.Size / data.Size.Magnitude
		if (a - b).Magnitude > 0.05 then
			warn(
				"[MutationMachineBuilder] MachineParts: "
					.. name
					.. " hat falsche Maße/Drehung – nehme Ersatz-Blöcke"
			)
			return nil
		end
	end
	template = folder
	return folder
end

function Builder.HasModels()
	return getTemplate() ~= nil
end

function Builder.Build(cf)
	local model = Instance.new("Model")
	model.Name = "MutationMachine"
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

	local source = getTemplate()
	for _, name in ipairs(MachineMeshData.Order) do
		if not source and name == "Maschine_Spule" then
			continue -- als Ersatz-Block würde die Spule die leuchtende Röhre verdecken
		end
		local data = MachineMeshData.Parts[name]
		local style = STYLE[name] or {}
		local part
		if source then
			part = source:FindFirstChild(name, true):Clone()
			part.TextureID = ""
		else
			part = Instance.new("Part")
			part.TopSurface = Enum.SurfaceType.Smooth
			part.BottomSurface = Enum.SurfaceType.Smooth
		end
		part.Name = name
		part.Size = data.Size
		part.CFrame = cf * CFrame.new(data.Center)
		part.Color = style.Color or Color3.new(0.6, 0.6, 0.6)
		part.Material = style.Material or M.SmoothPlastic
		part.Transparency = style.Transparency or 0
		part.Anchored = true
		part.CanCollide = style.Collide == true
		part.CanTouch = false
		part.CastShadow = style.Material ~= M.Neon
		part.Parent = model
	end

	-- Licht in der Röhre
	local liquid = model:FindFirstChild("Maschine_Fluessigkeit")
	local light = Instance.new("PointLight")
	light.Name = "Glow"
	light.Color = Builder.LiquidColor
	light.Brightness = 1.2
	light.Range = 12
	light.Shadows = false
	light.Parent = liquid

	-- Schild beschriften
	local board = model:FindFirstChild("Maschine_Schild")
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.3
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Palette.Fonts.Heading
	label.TextScaled = true
	label.TextColor3 = Palette.Colors.Cream
	label.Text = "MUTATION"
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Color = Palette.Colors.Outline
	stroke.Thickness = 3
	stroke.Parent = label

	-- Stelle für den ProximityPrompt (unsichtbar, vor dem Schild)
	local interact = Instance.new("Part")
	interact.Name = "InteractPoint"
	interact.Size = Vector3.new(2, 2, 2)
	interact.CFrame = cf * CFrame.new(MachineMeshData.Interact)
	interact.Transparency = 1
	interact.Anchored = true
	interact.CanCollide = false
	interact.CanTouch = false
	interact.Parent = model
	return model
end

-- Kurzer Effekt beim Drehen (Client): Flüssigkeit blinkt bunt, Funken an der Antenne,
-- dann leuchtet sie in der Farbe des Ergebnisses und wird wieder grün.
function Builder.Flash(model, color)
	local liquid = model:FindFirstChild("Maschine_Fluessigkeit")
	local lamps = model:FindFirstChild("Maschine_Lampen")
	local antenna = model:FindFirstChild("Maschine_Antenne")
	if not liquid then
		return
	end
	local glow = liquid:FindFirstChild("Glow")
	local sparks = antenna and antenna:FindFirstChild("Sparks")
	if antenna and not sparks then
		sparks = Instance.new("ParticleEmitter")
		sparks.Name = "Sparks"
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 244, 150))
		sparks.LightEmission = 1
		sparks.Size = NumberSequence.new(0.25, 0)
		sparks.Lifetime = NumberRange.new(0.2, 0.4)
		sparks.Speed = NumberRange.new(6, 10)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Rate = 0
		sparks.Parent = antenna
	end
	local rainbow = {
		Color3.fromRGB(255, 90, 90),
		Color3.fromRGB(255, 200, 60),
		Color3.fromRGB(120, 255, 120),
		Color3.fromRGB(90, 180, 255),
		Color3.fromRGB(200, 120, 255),
	}
	task.spawn(function()
		if sparks then
			sparks:Emit(30)
		end
		for i = 1, 12 do
			local c = rainbow[(i % #rainbow) + 1]
			liquid.Color = c
			if glow then
				glow.Color = c
				glow.Brightness = 2.5
			end
			if lamps then
				lamps.Color = c
			end
			task.wait(0.08)
		end
		local final = color or Builder.LiquidColor
		liquid.Color = final
		if glow then
			glow.Color = final
		end
		if lamps then
			lamps.Color = final
		end
		if sparks then
			sparks:Emit(20)
		end
		task.wait(1.5)
		TweenService:Create(liquid, TweenInfo.new(1), { Color = Builder.LiquidColor }):Play()
		if glow then
			TweenService:Create(glow, TweenInfo.new(1), { Color = Builder.LiquidColor, Brightness = 1.2 }):Play()
		end
		if lamps then
			TweenService:Create(lamps, TweenInfo.new(1), { Color = STYLE.Maschine_Lampen.Color }):Play()
		end
	end)
end

return Builder

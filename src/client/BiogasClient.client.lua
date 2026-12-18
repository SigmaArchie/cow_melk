-- BiogasClient.client.lua
-- Alles, was sich an der Biogasanlage bewegt, leuchtet und klingt. Nur Effekte, entschieden wird hier nichts:
-- der Server setzt am Modell "BiogasPlant" die Attribute Tank, TankMax, Rate (Mist pro Sekunde) und TurboLevel.
--   * Anzeigetafel (Biogas_Anzeige): Strom pro Sekunde, Tank-Balken, Restzeit
--   * Füllstand-Rohr (Biogas_Fuellstand): grüne Brühe steigt und sinkt mit dem Tank
--   * Kuppel (Biogas_Kuppel): wird voller heller, "atmet" beim Arbeiten, hüpft beim Abladen
--   * Lüfter dreht, Schornstein dampft, Fackel brennt, Lampen laufen; im Leerlauf blinkt nur eine Lampe
--   * Abladen: Mist-Klumpen fliegen in den Trichter, "+25 Mist"; der Besitzer sieht ab und zu "⚡ +N"
-- Teile dürfen fehlen oder später kommen (StreamingEnabled): sie werden eingehängt, sobald sie da sind.
-- Leistung: EINE Schleife für alle Anlagen, bewegt werden nur die in der Nähe der Kamera.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiogasModelBuilder = require(Shared:WaitForChild("BiogasModelBuilder"))
local CowData = require(Shared:WaitForChild("CowData"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local player = Players.LocalPlayer
local Colors = Theme.Colors
local DomeColors = BiogasModelBuilder.Colors
local POWER_PER_MANURE = CowData.Manure.PowerPerManure or 1
local DEFAULT_RATE = CowData.Manure.ProcessRate or 1

local PLOPP_SOUND = "rbxassetid://9125703162" -- kurzes Platschen, wie beim Einsammeln
local ANIMATION_DISTANCE = 150 -- weiter entfernte Anlagen stehen still (spart Leistung)
local CHECK_INTERVAL = 0.5 -- Sekunden: so oft wird geschaut, welche Anlagen nah sind
local POWER_TEXT_INTERVAL = 6 -- Sekunden zwischen zwei "⚡ +N"
local OWNER_GRACE = 3 -- Sekunden nach Besitzerwechsel: geladener Tank ist kein Abladen
local LAMP_COUNT = 6
local BOUNCE_TIME = 1.2

local LIQUID_COLOR = Color3.fromRGB(112, 190, 52)
local BUBBLE_COLOR = Color3.fromRGB(214, 255, 150)
local FLAME_COLOR = Color3.fromRGB(255, 166, 64)

-- Einzelteile, die direkt am Modell hängen (Schlüssel = Name im Script)
local SLOTS = {
	Dome = "Biogas_Kuppel",
	Screen = "Biogas_Anzeige",
	Tube = "Biogas_Fuellstand",
	Chimney = "Biogas_Schornstein",
	Flare = "Biogas_Fackel",
	Hopper = "Biogas_Trichter",
}

local effectFolder = Instance.new("Folder")
effectFolder.Name = "BiogasEffekte"
effectFolder.Parent = workspace

local states = {} -- [Modell] = Zustand
local nearStates = {} -- Liste der Anlagen in Kamera-Nähe
local clumps = {} -- fliegende Mist-Klumpen

------------------------------------------------------------------------
-- Hilfen
------------------------------------------------------------------------
-- Oberkante eines Teils in der Welt, egal wie es gedreht ist
local function topOf(part)
	local cf, size = part.CFrame, part.Size
	local half = math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y
	half += math.abs(cf.LookVector.Y) * size.Z
	return part.Position + Vector3.yAxis * half / 2
end

-- Attachment, dessen "oben" wirklich nach oben zeigt (für Dampf und Flamme)
local function topAttachment(part)
	local attachment = Instance.new("Attachment")
	attachment.Name = "BiogasEffekt"
	attachment.Parent = part
	attachment.WorldCFrame = CFrame.new(topOf(part))
	return attachment
end

local function localPart(name, size, color, shape)
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Schwebender Text: steigt auf, verblasst und räumt sich selbst weg
local function floatingText(position, text, color, height)
	local anchor = localPart("Text", Vector3.one * 0.2, color, Enum.PartType.Block)
	anchor.Transparency = 1
	anchor.Position = position
	anchor.Parent = effectFolder

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(height * 6, height)
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Theme.Font
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
	local outline = Theme.textOutline(label)

	TweenService:Create(gui, TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0),
	}):Play()
	local fade = TweenInfo.new(0.6, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, 1)
	TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
	TweenService:Create(outline, fade, { Transparency = 1 }):Play()
	Debris:AddItem(anchor, 1.8)
end

-- Maße und Farbe, wie der Server sie gebaut hat (nur beim ersten Mal merken)
local function baseOf(state, part)
	local base = state.Base[part]
	if not base then
		base = { Size = part.Size, CFrame = part.CFrame, Color = part.Color }
		state.Base[part] = base
	end
	return base
end

local function isOwner(state)
	return state.Plot ~= nil and state.Plot:GetAttribute("OwnerUserId") == player.UserId
end

------------------------------------------------------------------------
-- Einhängen der einzelnen Teile: gibt zurück, was beim Verschwinden gelöscht werden muss
------------------------------------------------------------------------
local builders = {}

function builders.Dome(state, part)
	baseOf(state, part)
	state.DomeRatio = nil -- Farbe und Größe neu setzen
	state.DomeScale = nil
	return nil
end

function builders.Screen(state, part)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "BiogasTafel"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.MaxDistance = 200

	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Colors.Outline
	back.BorderSizePixel = 0
	back.Parent = gui

	local function newLabel(name, parent, position, size, color)
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = position
		label.Size = size
		label.Font = Theme.Font
		label.TextScaled = true
		label.TextColor3 = color
		label.Text = ""
		label.ZIndex = 3
		label.Parent = parent
		return label
	end

	local power = newLabel("Strom", back, UDim2.fromScale(0.5, 0.25), UDim2.fromScale(0.92, 0.42), Colors.Gold)
	local bar = Instance.new("Frame")
	bar.Name = "Balken"
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.fromScale(0.5, 0.61)
	bar.Size = UDim2.fromScale(0.9, 0.25)
	bar.BackgroundColor3 = Colors.Deep
	bar.BorderSizePixel = 0
	bar.Parent = back
	Theme.corner(bar, Theme.Radius.L)
	local fill = Instance.new("Frame")
	fill.Name = "Fuellung"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Colors.Green
	fill.BorderSizePixel = 0
	fill.ZIndex = 2
	fill.Parent = bar
	Theme.corner(fill, Theme.Radius.L)
	local tank = newLabel("Mist", bar, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.94, 0.86), Colors.Cream)
	Theme.textOutline(tank)
	local rest = newLabel("Rest", back, UDim2.fromScale(0.5, 0.87), UDim2.fromScale(0.92, 0.18), Colors.SubText)

	gui.Parent = part
	state.Display = { Power = power, Fill = fill, Tank = tank, Rest = rest }
	return { gui }
end

function builders.Tube(state, part)
	local base = baseOf(state, part)
	local width = math.min(base.Size.X, base.Size.Z) * 0.78
	-- Zylinder liegen bei Roblox entlang X, deshalb um 90 Grad aufgestellt (+X zeigt nach oben)
	local liquid = localPart("Fuellung", Vector3.new(0.1, width, width), LIQUID_COLOR, Enum.PartType.Cylinder)
	liquid.Material = Enum.Material.Neon
	liquid.Transparency = 1

	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Color = ColorSequence.new(BUBBLE_COLOR)
	bubbles.LightEmission = 0.4
	bubbles.Size = NumberSequence.new(math.clamp(width * 0.14, 0.1, 0.4))
	bubbles.Transparency = NumberSequence.new(0.2, 1)
	bubbles.Lifetime = NumberRange.new(0.5, 0.9)
	bubbles.Speed = NumberRange.new(0.8, 1.4)
	bubbles.EmissionDirection = Enum.NormalId.Right
	bubbles.SpreadAngle = Vector2.zero
	bubbles.Rate = 5
	bubbles.ZOffset = width
	bubbles.Enabled = false
	bubbles.Parent = liquid

	liquid.Parent = effectFolder
	state.Liquid = liquid
	state.LiquidWidth = width
	state.LiquidHeight = nil
	state.Emitters.Tube = bubbles
	return { liquid }
end

function builders.Chimney(state, part)
	local attachment = topAttachment(part)
	local steam = Instance.new("ParticleEmitter")
	steam.Texture = "rbxasset://textures/particles/smoke_main.dds"
	steam.Color = ColorSequence.new(Color3.fromRGB(246, 248, 244))
	steam.LightInfluence = 0.8
	steam.Size = NumberSequence.new(1.2, 4)
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.2, 0.5),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Lifetime = NumberRange.new(2, 3)
	steam.Speed = NumberRange.new(2.5, 4)
	steam.SpreadAngle = Vector2.new(10, 10)
	steam.Rotation = NumberRange.new(0, 360)
	steam.RotSpeed = NumberRange.new(-25, 25)
	steam.Rate = 4
	steam.Enabled = false
	steam.Parent = attachment
	state.Emitters.Chimney = steam
	return { attachment }
end

function builders.Flare(state, part)
	local attachment = topAttachment(part)
	local flame = Instance.new("ParticleEmitter")
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Color = ColorSequence.new(Color3.fromRGB(255, 226, 130), FLAME_COLOR)
	flame.LightEmission = 0.9
	flame.LightInfluence = 0
	flame.Size = NumberSequence.new(1.5, 0.2)
	flame.Transparency = NumberSequence.new(0.2, 1)
	flame.Lifetime = NumberRange.new(0.4, 0.7)
	flame.Speed = NumberRange.new(2.5, 4)
	flame.SpreadAngle = Vector2.new(8, 8)
	flame.Rotation = NumberRange.new(-20, 20)
	flame.Rate = 14
	flame.Enabled = false
	flame.Parent = attachment
	local light = Instance.new("PointLight")
	light.Color = FLAME_COLOR
	light.Range = 16
	light.Brightness = 1.2
	light.Shadows = false
	light.Enabled = false
	light.Parent = attachment
	state.Emitters.Flare = flame
	state.FlareLight = light
	return { attachment }
end

function builders.Hopper(state, part)
	local attachment = topAttachment(part)
	local splash = Instance.new("ParticleEmitter")
	splash.Color = ColorSequence.new(DomeColors.Manure)
	splash.Size = NumberSequence.new(0.45, 0.1)
	splash.Transparency = NumberSequence.new(0, 0.6)
	splash.Lifetime = NumberRange.new(0.4, 0.7)
	splash.Speed = NumberRange.new(5, 9)
	splash.SpreadAngle = Vector2.new(50, 50)
	splash.Acceleration = Vector3.new(0, -25, 0)
	splash.Rate = 0
	splash.Enabled = false
	splash.Parent = attachment
	local sound = Instance.new("Sound")
	sound.SoundId = PLOPP_SOUND
	sound.Volume = 0.3
	sound.PlaybackSpeed = 0.8
	sound.RollOffMinDistance = 8
	sound.RollOffMaxDistance = 80
	sound.Parent = attachment
	state.Splash = splash
	state.SplashSound = sound
	return { attachment }
end

-- Was im Zustand auf gelöschte Teile zeigen würde
local function forgetSlot(state, key)
	state.Emitters[key] = nil
	if key == "Screen" then
		state.Display = nil
	elseif key == "Tube" then
		state.Liquid = nil
	elseif key == "Flare" then
		state.FlareLight = nil
	elseif key == "Hopper" then
		state.Splash = nil
		state.SplashSound = nil
	end
end

local function clearSlot(state, key)
	local made = state.Made[key]
	if made then
		for _, instance in ipairs(made) do
			instance:Destroy()
		end
	end
	state.Made[key] = nil
	forgetSlot(state, key)
	local part = state.Parts[key]
	local base = part and state.Base[part]
	if base and key == "Dome" then
		part.Size = base.Size
		part.CFrame = base.CFrame
		part.Color = base.Color
	end
	state.Parts[key] = nil
end

-- Lüfter: alle Teile drehen sich um die Blickachse der Nabe
local function hookFan(state)
	state.Fan = nil
	local model = state.Plant:FindFirstChild("Biogas_Luefter")
	local hub = model and model:FindFirstChild("Nabe", true)
	if not (hub and hub:IsA("BasePart")) then
		return
	end
	local pivot = baseOf(state, hub).CFrame
	local fan = { Pivot = pivot, Parts = {}, Offsets = {}, CFrames = {} }
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			local cf = baseOf(state, part).CFrame
			table.insert(fan.Parts, part)
			table.insert(fan.Offsets, pivot:ToObjectSpace(cf))
			table.insert(fan.CFrames, cf)
		end
	end
	state.Fan = fan
end

------------------------------------------------------------------------
-- Anzeige
------------------------------------------------------------------------
local function formatAmount(value)
	local rounded = math.floor(value * 10 + 0.5) / 10
	return (string.gsub(tostring(rounded), "%.", ","))
end

local function formatTime(seconds)
	seconds = math.ceil(seconds)
	if seconds < 60 then
		return ("%d s"):format(seconds)
	end
	return ("%d:%02d min"):format(seconds // 60, seconds % 60)
end

local function updateScreen(state)
	local display = state.Display
	if not display then
		return
	end
	if state.Working then
		display.Power.Text = ("⚡ +%s / s"):format(formatAmount(state.Rate * POWER_PER_MANURE))
		display.Power.TextColor3 = Colors.Gold
		display.Rest.Text = "Leer in " .. formatTime(state.Tank / state.Rate)
	else
		display.Power.Text = "Wartet auf Mist"
		display.Power.TextColor3 = Colors.Orange
		display.Rest.Text = "Schubkarre am Trichter abladen"
	end
	display.Tank.Text = ("Mist %d/%d"):format(math.ceil(state.Tank), math.floor(state.TankMax))
	display.Fill.Visible = state.Ratio > 0
	display.Fill.BackgroundColor3 = state.Ratio >= 0.95 and Colors.Orange or Colors.Green
	display.Fill.Size = UDim2.fromScale(math.max(state.Ratio, 0.04), 1)
end

-- Dampf, Flamme und Blasen nur, wenn die Anlage läuft und nah ist
local function updateEmitters(state)
	local active = state.Working and state.Near
	for _, emitter in pairs(state.Emitters) do
		emitter.Enabled = active
	end
	if state.FlareLight then
		state.FlareLight.Enabled = active
	end
end

-- Sucht alle Teile (neu) und hängt die Effekte ein; läuft nur, wenn sich am Modell etwas geändert hat
local function hookParts(state)
	state.Dirty = false
	for key, name in pairs(SLOTS) do
		local part = state.Plant:FindFirstChild(name)
		if part and not part:IsA("BasePart") then
			part = nil
		end
		if state.Parts[key] ~= part then
			clearSlot(state, key)
			if part then
				state.Parts[key] = part
				state.Made[key] = builders[key](state, part)
			end
		end
	end
	for index = 1, LAMP_COUNT do
		local lamp = state.Plant:FindFirstChild("Biogas_Lampe" .. index)
		if lamp and lamp:IsA("BasePart") then
			state.Lamps[index] = lamp
			local base = baseOf(state, lamp)
			base.Dim = base.Dim or base.Color:Lerp(Color3.new(), 0.65)
		else
			state.Lamps[index] = false
		end
	end
	state.LampStep = nil
	state.Position = state.Plant:GetPivot().Position
	hookFan(state)
	updateScreen(state)
	updateEmitters(state)
end

------------------------------------------------------------------------
-- Abladen: Klumpen fliegen in den Trichter
------------------------------------------------------------------------
local function unloadEffect(state, amount)
	if not state.Near then
		return
	end
	state.BounceStart = os.clock()
	local target = state.Parts.Hopper or state.Plant:FindFirstChild("DepositPoint")
	if not (target and target:IsA("BasePart")) then
		return
	end
	local goal = topOf(target)
	local shown = math.max(math.floor(amount + 0.5), 1)
	floatingText(goal + Vector3.new(0, 2, 0), ("+%d Mist"):format(shown), Colors.Cream, 1.4)

	-- Start bei der Figur des Besitzers, wenn sie daneben steht, sonst schräg über dem Trichter
	local from = goal + Vector3.new(4, 3, 0)
	local ownerId = state.Plot and state.Plot:GetAttribute("OwnerUserId")
	local owner = ownerId and Players:GetPlayerByUserId(ownerId)
	local root = owner and owner.Character and owner.Character:FindFirstChild("HumanoidRootPart")
	if root and (root.Position - goal).Magnitude < 30 then
		from = root.Position
	end
	local now = os.clock()
	local count = math.clamp(math.ceil(amount / 5), 2, 8)
	for index = 1, count do
		local size = Vector3.one * (0.6 + math.random() * 0.5)
		local part = localPart("Klumpen", size, DomeColors.Manure, Enum.PartType.Ball)
		part.Position = from
		part.Transparency = 1 -- sichtbar, sobald er losfliegt
		part.Parent = effectFolder
		table.insert(clumps, {
			Part = part,
			From = from + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 2,
			To = goal,
			Start = now + (index - 1) * 0.07,
			Height = 3 + math.random() * 2,
			State = state,
			First = index == 1,
		})
	end
end

local function updateClumps(now)
	for index = #clumps, 1, -1 do
		local clump = clumps[index]
		local t = (now - clump.Start) / 0.5
		if t >= 1 or clump.State.Dead then
			clump.Part:Destroy()
			clumps[index] = clumps[#clumps]
			clumps[#clumps] = nil
			local state = clump.State
			if not state.Dead and state.Splash then
				state.Splash:Emit(5)
				if clump.First then
					state.SplashSound:Play()
				end
			end
		elseif t >= 0 then
			clump.Part.Transparency = 0
			clump.Part.Position = clump.From:Lerp(clump.To, t) + Vector3.yAxis * (4 * t * (1 - t) * clump.Height)
		end
	end
end

------------------------------------------------------------------------
-- Attribute vom Server
------------------------------------------------------------------------
local function readAttributes(state)
	local plant = state.Plant
	local known = plant:GetAttribute("Tank")
	local tank = known or 0
	local before = state.KnownTank
	state.KnownTank = known
	state.Tank = tank
	state.TankMax = math.max(plant:GetAttribute("TankMax") or CowData.Manure.TankMax or 100, 1)
	local rate = plant:GetAttribute("Rate") or DEFAULT_RATE
	state.Rate = rate > 0 and rate or DEFAULT_RATE
	state.Ratio = math.clamp(tank / state.TankMax, 0, 1)
	local working = tank > 0
	if working ~= state.Working then
		state.Working = working
		updateEmitters(state)
	end
	updateScreen(state)

	if before and known and os.clock() - state.OwnerChanged > OWNER_GRACE then
		if known > before then
			unloadEffect(state, known - before)
		elseif known < before then
			state.PowerMade += (before - known) * POWER_PER_MANURE
		end
	end
end

local function showPowerText(state, now)
	if now < state.NextPowerText then
		return
	end
	state.NextPowerText = now + POWER_TEXT_INTERVAL
	local made = math.floor(state.PowerMade + 0.01)
	if made < 1 then
		return
	end
	state.PowerMade = 0
	if not isOwner(state) then
		return
	end
	local house = state.Plant:FindFirstChild("Biogas_Dach") or state.Plant:FindFirstChild("Biogas_Haus")
	house = house or state.Parts.Screen
	local position = state.Position + Vector3.new(0, 10, 0)
	if house and house:IsA("BasePart") then
		position = topOf(house) + Vector3.yAxis
	end
	floatingText(position, ("⚡ +%d"):format(made), Colors.Gold, 1.1)
end

------------------------------------------------------------------------
-- Bewegung (pro Bild, nur nahe Anlagen)
------------------------------------------------------------------------
local function animateDome(state, now, dt)
	local dome = state.Parts.Dome
	if not dome then
		return
	end
	if not state.DomeRatio or math.abs(state.DomeRatio - state.ShownRatio) > 0.01 then
		state.DomeRatio = state.ShownRatio
		dome.Color = DomeColors.Dome:Lerp(DomeColors.DomeFull, state.ShownRatio)
	end

	-- Atmen wird weich ein- und ausgeblendet, das Hüpfen klingt von selbst ab
	local breath = state.Breath + ((state.Working and 1 or 0) - state.Breath) * math.min(dt * 2, 1)
	if not state.Working and breath < 0.01 then
		breath = 0
	end
	state.Breath = breath
	local scale = 1 + 0.018 * breath * math.sin(now * 2.2)
	local bounce = now - state.BounceStart
	if bounce < BOUNCE_TIME then
		scale += 0.08 * math.exp(-3.5 * bounce) * math.sin(bounce * 15)
	end
	if scale == state.DomeScale then
		return
	end
	state.DomeScale = scale
	local base = state.Base[dome]
	dome.Size = base.Size * scale
	-- Unterkante bleibt auf dem Tank sitzen
	dome.CFrame = base.CFrame + Vector3.yAxis * (base.Size.Y * (scale - 1) / 2)
end

local function animateTube(state)
	local tube, liquid = state.Parts.Tube, state.Liquid
	if not (tube and liquid) then
		return
	end
	local base = state.Base[tube]
	local full = base.Size.Y * 0.96
	local height = math.max(full * state.ShownRatio, 0.05)
	if state.LiquidHeight and math.abs(state.LiquidHeight - height) < 0.01 then
		return
	end
	state.LiquidHeight = height
	liquid.Transparency = state.ShownRatio > 0.005 and 0.1 or 1
	liquid.Size = Vector3.new(height, state.LiquidWidth, state.LiquidWidth)
	liquid.CFrame = base.CFrame * CFrame.new(0, (height - full) / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
end

local function animateFan(state, dt)
	local goal = state.Working and math.min(120 + state.Rate * 60, 600) or 0
	state.FanSpeed += (goal - state.FanSpeed) * math.min(dt * 1.5, 1)
	local fan = state.Fan
	if not fan or state.FanSpeed < 1 then
		return
	end
	state.FanAngle = (state.FanAngle + state.FanSpeed * dt) % 360
	local pivot = fan.Pivot * CFrame.Angles(0, 0, math.rad(state.FanAngle))
	for index, offset in ipairs(fan.Offsets) do
		fan.CFrames[index] = pivot * offset
	end
	workspace:BulkMoveTo(fan.Parts, fan.CFrames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function animateLamps(state, now)
	-- Läuft: Lauflicht. Leerlauf: alle dunkel, Lampe 1 blinkt langsam orange (negative Schritte)
	local step = state.Working and math.floor(now * 4) % LAMP_COUNT + 1 or -1 - math.floor(now * 0.8) % 2
	if step == state.LampStep then
		return
	end
	state.LampStep = step
	for index, lamp in ipairs(state.Lamps) do
		if lamp then
			local base = state.Base[lamp]
			if index == step then
				lamp.Color = base.Color
			elseif index == 1 and step == -2 then
				lamp.Color = Colors.Orange
			else
				lamp.Color = base.Dim
			end
		end
	end
end

-- Liste der nahen Anlagen neu füllen und geänderte Modelle einhängen
local function checkPlants()
	local camera = workspace.CurrentCamera
	local cameraPosition = camera and camera.CFrame.Position or Vector3.zero
	table.clear(nearStates)
	for _, state in pairs(states) do
		if state.Dirty then
			hookParts(state)
		end
		local near = (state.Position - cameraPosition).Magnitude < ANIMATION_DISTANCE
		if near ~= state.Near then
			state.Near = near
			updateEmitters(state)
		end
		if near then
			table.insert(nearStates, state)
		end
	end
end

------------------------------------------------------------------------
-- Anlagen finden und wieder aufräumen
------------------------------------------------------------------------
local function removePlant(plant)
	local state = states[plant]
	if not state then
		return
	end
	states[plant] = nil
	state.Dead = true
	for _, connection in ipairs(state.Connections) do
		connection:Disconnect()
	end
	for key in pairs(SLOTS) do
		clearSlot(state, key)
	end
	-- Streaming kann dasselbe Modell später wiederbringen: alles zurück in den Ausgangszustand
	for _, lamp in ipairs(state.Lamps) do
		if lamp then
			lamp.Color = state.Base[lamp].Color
		end
	end
	if state.Fan then
		for _, part in ipairs(state.Fan.Parts) do
			part.CFrame = state.Base[part].CFrame
		end
	end
end

local function addPlant(plant)
	if states[plant] or not plant:IsA("Model") then
		return
	end
	local decor = plant.Parent
	local state = {
		Plant = plant,
		Plot = decor and decor.Parent,
		Position = plant:GetPivot().Position,
		Parts = {}, -- [Schlüssel aus SLOTS] = Teil
		Made = {}, -- [Schlüssel] = hier gebaute Instanzen
		Base = {}, -- [Teil] = Ausgangsmaße
		Emitters = {},
		Lamps = {},
		Connections = {},
		Dirty = true,
		Near = false,
		Working = false,
		Rate = DEFAULT_RATE,
		Ratio = 0,
		ShownRatio = 0,
		Breath = 0,
		DomeScale = 1,
		BounceStart = -BOUNCE_TIME,
		FanSpeed = 0,
		FanAngle = 0,
		PowerMade = 0,
		NextPowerText = 0,
		OwnerChanged = os.clock(),
	}
	states[plant] = state

	local function onAttribute()
		readAttributes(state)
	end
	for _, name in ipairs({ "Tank", "TankMax", "Rate" }) do
		table.insert(state.Connections, plant:GetAttributeChangedSignal(name):Connect(onAttribute))
	end
	table.insert(
		state.Connections,
		plant.DescendantAdded:Connect(function(item)
			if item:IsA("BasePart") then
				state.Dirty = true
			end
		end)
	)
	table.insert(
		state.Connections,
		plant.DescendantRemoving:Connect(function(item)
			if item:IsA("BasePart") then
				state.Dirty = true
				state.Fan = nil -- sofort: entfernte Teile nicht mehr bewegen
			end
		end)
	)
	if state.Plot then
		table.insert(
			state.Connections,
			state.Plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
				state.OwnerChanged = os.clock()
				state.PowerMade = 0
			end)
		)
	end
	readAttributes(state)
	state.ShownRatio = state.Ratio
end

local plots = workspace:WaitForChild("CowFarmLayout"):WaitForChild("Plots")
plots.DescendantAdded:Connect(function(item)
	if item.Name == "BiogasPlant" then
		addPlant(item)
	end
end)
plots.DescendantRemoving:Connect(function(item)
	if states[item] then
		removePlant(item)
	end
end)
for _, item in ipairs(plots:GetDescendants()) do
	if item.Name == "BiogasPlant" then
		addPlant(item)
	end
end

local nextCheck = 0
RunService.Heartbeat:Connect(function(dt)
	local now = os.clock()
	if now >= nextCheck then
		nextCheck = now + CHECK_INTERVAL
		checkPlants()
	end
	for _, state in ipairs(nearStates) do
		if not state.Dead then
			state.ShownRatio += (state.Ratio - state.ShownRatio) * math.min(dt * 4, 1)
			animateDome(state, now, dt)
			animateTube(state)
			animateFan(state, dt)
			animateLamps(state, now)
			showPowerText(state, now)
		end
	end
	updateClumps(now)
end)

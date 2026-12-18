-- GoldRainClient.client.lua
-- Alles, was man vom Goldregen SIEHT und HÖRT (Server: GoldRainManager, Werte: CowData.GoldRain).
--   * Banner oben Mitte (unter den Meldungen): "GOLDREGEN in 8 ...", dann Aufruf + Zeit-Balken
--     (Attribute GoldRainAt / GoldRainUntil am Workspace, Server-Uhr)
--   * goldenes Licht (eigener ColorCorrectionEffect, das Wetter bleibt wie es ist) und Glitzer in der Luft
--   * neue Fladen mit Rain = true fallen vom Himmel: der echte liegt schon am Boden und ist so lange
--     unsichtbar, eine Kopie fällt herunter (nur auf diesem Client)

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local CowData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CowData"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local Colors = Theme.Colors
local Config = CowData.Config
local player = Players.LocalPlayer

local FALL_HEIGHT = 45 -- Studs
local FALL_TIME = 0.9
local FRESH_TIME = 2 -- Sekunden: ältere Fladen (später geladen) liegen einfach schon da
local VIEW_DISTANCE = 260 -- weiter weg lohnt sich der Effekt nicht

local function playSound(soundId, speed, volume, parent)
	if soundId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.PlaybackSpeed = speed
	sound.Volume = volume
	sound.RollOffMaxDistance = 90
	sound.Parent = parent or SoundService
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
	sound:Play()
end

------------------------------------------------------------------------
-- Banner (DisplayOrder unter dem HUD: verdeckt nie Knöpfe oder Fenster)
------------------------------------------------------------------------
local gui = Theme.screenGui("GoldRain", 4)
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local holder = Instance.new("Frame")
holder.Name = "Banner"
holder.AnchorPoint = Vector2.new(0.5, 0)
holder.Position = UDim2.fromScale(0.5, 0.2) -- darüber ist Platz für drei Meldungen
holder.Size = UDim2.fromOffset(420, 68)
holder.BackgroundTransparency = 1
holder.Parent = gui
Theme.softShadow(holder, Theme.Radius.L, 4)
Theme.autoScale(holder)

local panel = Theme.panel(holder, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromScale(1, 1),
	OutlineColor = Colors.Gold,
})
local pulse = Instance.new("UIScale")
pulse.Parent = panel
local title = Theme.label(panel, {
	Name = "Title",
	Position = UDim2.fromOffset(12, 8),
	Size = UDim2.new(1, -24, 0, 26),
	TextXAlignment = Enum.TextXAlignment.Center,
	TextSize = 20,
	TextColor3 = Colors.Gold,
	Text = "",
})
local bar = Theme.progressBar(panel, {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -9),
	Size = UDim2.new(1, -28, 0, 18),
	Color = Colors.Gold,
})

local function pop()
	pulse.Scale = 1.08
	Theme.tween(pulse, { Scale = 1 }, 0.3, Enum.EasingStyle.Back)
end

------------------------------------------------------------------------
-- Goldenes Licht und Glitzer rund um die Kamera
------------------------------------------------------------------------
local tint = Instance.new("ColorCorrectionEffect")
tint.Name = "GoldRainTint"
tint.Parent = Lighting

local glitterPart = Instance.new("Part")
glitterPart.Name = "GoldRainGlitter"
glitterPart.Anchored = true
glitterPart.CanCollide = false
glitterPart.CanQuery = false
glitterPart.CanTouch = false
glitterPart.CastShadow = false
glitterPart.Transparency = 1
glitterPart.Size = Vector3.new(90, 1, 90)
glitterPart.Parent = workspace

local glitter = Instance.new("ParticleEmitter")
glitter.Name = "Glitter"
glitter.Enabled = false
glitter.EmissionDirection = Enum.NormalId.Bottom
glitter.Color = ColorSequence.new(Color3.fromRGB(255, 226, 120))
glitter.LightEmission = 1
glitter.Size = NumberSequence.new(0.35, 0)
glitter.Speed = NumberRange.new(8, 14)
glitter.Lifetime = NumberRange.new(2.5, 3.5)
glitter.SpreadAngle = Vector2.new(15, 15)
glitter.Rate = 45
glitter.Parent = glitterPart

local followCamera = nil

local function setRaining(raining)
	glitter.Enabled = raining
	TweenService:Create(tint, TweenInfo.new(1.5, Enum.EasingStyle.Sine), {
		TintColor = raining and Color3.fromRGB(255, 238, 196) or Color3.new(1, 1, 1),
		Brightness = raining and 0.03 or 0,
		Saturation = raining and 0.1 or 0,
	}):Play()
	if raining and not followCamera then
		followCamera = RunService.RenderStepped:Connect(function()
			local camera = workspace.CurrentCamera
			if camera then
				glitterPart.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 25, 0))
			end
		end)
	elseif not raining and followCamera then
		followCamera:Disconnect()
		followCamera = nil
	end
end

------------------------------------------------------------------------
-- Ablauf: "Warn" (Countdown) -> "Rain" -> nil
------------------------------------------------------------------------
local phase = nil
local lastSecond = nil

local function setPhase(newPhase)
	if phase == newPhase then
		return
	end
	local wasRaining = phase == "Rain"
	phase = newPhase
	lastSecond = nil
	gui.Enabled = newPhase ~= nil
	if newPhase == "Warn" then
		playSound(Config.ShopOpenSoundId, 1, 0.5)
	elseif newPhase == "Rain" then
		title.Text = "GOLDREGEN! Sammle den goldenen Mist!"
		playSound(Config.RareCowSoundId, 1, 0.5)
		pop()
	end
	if wasRaining ~= (newPhase == "Rain") then
		setRaining(newPhase == "Rain")
	end
end

local function update()
	local startsAt = workspace:GetAttribute("GoldRainAt")
	local endsAt = workspace:GetAttribute("GoldRainUntil")
	local now = workspace:GetServerTimeNow()
	if not startsAt or not endsAt or now >= endsAt then
		setPhase(nil)
		return
	end
	local warning = now < startsAt
	setPhase(warning and "Warn" or "Rain")
	local left = warning and startsAt - now or endsAt - now
	local total = warning and CowData.GoldRain.WarnTime or endsAt - startsAt
	local second = math.ceil(left)
	bar.SetRatio(left / math.max(total, 1))
	if second ~= lastSecond then
		lastSecond = second
		bar.SetText(("noch %d s"):format(second))
		if warning then
			title.Text = ("GOLDREGEN in %d ..."):format(second)
			pop()
		end
	end
end

task.spawn(function()
	while true do
		update()
		task.wait(0.2)
	end
end)

------------------------------------------------------------------------
-- Fladen fallen vom Himmel
------------------------------------------------------------------------
local function impact(part)
	local attachment = Instance.new("Attachment")
	attachment.Name = "RainImpact"
	attachment.Parent = part
	local burst = Instance.new("ParticleEmitter")
	burst.Color = ColorSequence.new(Color3.fromRGB(255, 220, 100))
	burst.LightEmission = 0.8
	burst.Size = NumberSequence.new(0.55, 0)
	burst.Lifetime = NumberRange.new(0.4, 0.8)
	burst.Speed = NumberRange.new(7, 13)
	burst.SpreadAngle = Vector2.new(75, 75)
	burst.Acceleration = Vector3.new(0, -25, 0)
	burst.Rate = 0
	burst.Parent = attachment
	burst:Emit(16)
	playSound(Config.MilkDoneSoundId, 1.1 + math.random() * 0.2, 0.5, part)
	task.delay(1, function()
		attachment:Destroy()
	end)
end

local function addTrail(part)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0.5, 0, 0)
	top.Parent = part
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(-0.5, 0, 0)
	bottom.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 226, 120))
	trail.Transparency = NumberSequence.new(0.3, 1)
	trail.LightEmission = 0.8
	trail.FaceCamera = true
	trail.Lifetime = 0.35
	trail.Parent = part
end

local function onPile(pile)
	local droppedAt = pile:GetAttribute("DroppedAt")
	if not pile:GetAttribute("Rain") or not droppedAt then
		return
	end
	local part = pile:WaitForChild("Fladen_Mist", FRESH_TIME)
	local camera = workspace.CurrentCamera
	if not part or not camera or workspace:GetServerTimeNow() - droppedAt > FRESH_TIME then
		return
	end
	if (camera.CFrame.Position - part.Position).Magnitude > VIEW_DISTANCE then
		return
	end
	local falling = part:Clone()
	falling.Name = "FallingManure"
	falling.CFrame = part.CFrame + Vector3.new(0, FALL_HEIGHT, 0)
	addTrail(falling)
	falling.Parent = workspace
	part.LocalTransparencyModifier = 1 -- nur das Funkeln am Boden zeigt schon, wo er landet

	local info = TweenInfo.new(FALL_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local fall = TweenService:Create(falling, info, { CFrame = part.CFrame })
	fall.Completed:Connect(function()
		falling:Destroy()
		part.LocalTransparencyModifier = 0
		if pile.Parent then -- sonst schon eingesammelt
			impact(part)
		end
	end)
	fall:Play()
end

CollectionService:GetInstanceAddedSignal("Manure"):Connect(onPile)

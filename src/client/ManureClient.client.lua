-- ManureClient.client.lua
-- Cow Farm 2.0, Schritt 1: alles, was man vom Mist SIEHT und HÖRT. Entschieden wird nichts hier,
-- das macht der Server (Schnittstelle: ARBEIT.md "Schritt 1: Mist + Biogas").
--   * Einsammeln: Remotes.ManureCollected (amount, golden, position, combo, bonus) -> Fladen fliegt zur
--     Figur, "plopp" und EIN Text über der Figur, der mitzählt ("+12 Mist", golden: "+75 Goldmist!")
--   * Mist-Kombo: "Kombo x7" wird größer und bunter, der Plopp höher; beim Bonus Funken und "+5 Bonus!"
--   * Dreckige Kühe: Attribut "Dirty" (0-5) am Kuh-Modell (Tag "Cow") -> Fliegen + rotes "Dreckig -30 %"
-- Die Biogasanlage zeigt BiogasClient, den Goldregen GoldRainClient.
-- Gibt es den Server-Teil noch nicht, passiert einfach nichts (kein Fehler).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CowData = require(Shared:WaitForChild("CowData"))
local Palette = require(Shared:WaitForChild("Palette"))
local BiogasModelBuilder = require(Shared:WaitForChild("BiogasModelBuilder"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local Config = CowData.Config
local Settings = CowData.Manure
local PLOPP_GAP = 0.06 -- Sekunden: der Magnet holt oft viele Fladen auf einmal, dann nicht jeder Plopp einzeln
local MAX_BLOBS = 10 -- so viele Fladen fliegen höchstens gleichzeitig zur Figur
local MERGE_TIME = 0.9 -- Sekunden: so lange zählt "+12 Mist" weiter, statt neu anzufangen
local MANURE_TEXT = Color3.fromRGB(214, 170, 120)
local DIRT_PER_PILE = 10 -- Prozent weniger Milch pro Fladen (nur für die Anzeige; rechnen tut der Server)

local function playSound(soundId, speed, volume)
	if soundId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.PlaybackSpeed = speed or 1
	sound.Volume = volume or 0.5
	sound.Parent = SoundService
	sound:Play()
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
end

------------------------------------------------------------------------
-- Text über der Figur: drei feste Zeilen (Kombo, Mist, Bonus), die sich ändern statt sich zu stapeln
------------------------------------------------------------------------
local billboard = Instance.new("BillboardGui")
billboard.Name = "ManureText"
billboard.Size = UDim2.fromOffset(220, 112)
billboard.StudsOffsetWorldSpace = Vector3.new(0, 4.5, 0)
billboard.AlwaysOnTop = true
billboard.ClipsDescendants = false
billboard.LightInfluence = 0
billboard.ResetOnSpawn = false
billboard.Enabled = false
billboard.Parent = player:WaitForChild("PlayerGui")

local function makeLine(name, y, height)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.new(0.5, 0, 0, y)
	label.Size = UDim2.new(1, 0, 0, height)
	label.BackgroundTransparency = 1
	label.Font = Palette.Fonts.Heading
	label.TextScaled = true
	label.TextTransparency = 1
	label.Text = ""
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Color = Palette.Colors.Outline
	stroke.Thickness = 2.5
	stroke.Transparency = 1
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Parent = label
	return { Label = label, Stroke = stroke, Scale = scale, Tweens = {}, Until = 0, Shown = false }
end

local comboLine = makeLine("Combo", 24, 34)
local amountLine = makeLine("Amount", 62, 30)
local bonusLine = makeLine("Bonus", 94, 28)
local lines = { comboLine, amountLine, bonusLine }

local function playTweens(line, info, goals)
	for _, tween in ipairs(line.Tweens) do
		tween:Cancel()
	end
	line.Tweens = {}
	for object, goal in pairs(goals) do
		local tween = TweenService:Create(object, info, goal)
		table.insert(line.Tweens, tween)
		tween:Play()
	end
end

-- Zeile zeigen (mit kleinem "Plopp" auf die Größe size) und seconds lang stehen lassen
local function showLine(line, text, color, size, seconds)
	line.Until = os.clock() + seconds
	line.Shown = true
	line.Label.Text = text
	line.Label.TextColor3 = color
	line.Scale.Scale = size * 1.2
	playTweens(line, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		[line.Scale] = { Scale = size },
	})
	line.Label.TextTransparency = 0
	line.Stroke.Transparency = 0
end

local function hideLine(line)
	line.Shown = false
	local info = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	playTweens(line, info, {
		[line.Label] = { TextTransparency = 1 },
		[line.Stroke] = { Transparency = 1 },
	})
end

-- Kombo-Farbe: alle ComboStep Fladen die nächste
local COMBO_COLORS = {
	Palette.Colors.Cream,
	Palette.Colors.Gold,
	Palette.Colors.Orange,
	Palette.Colors.Red,
	Palette.Colors.Pink,
}

local shownAmount, shownGolden, shownBonus, shownCombo = 0, false, 0, 0
local renderQueued = false

-- Alle Fladen, die zusammen ankommen, ergeben nur EINE Änderung am Text
local function render()
	renderQueued = false
	local format = shownGolden and "+%d Goldmist!" or "+%d Mist"
	local color = shownGolden and BiogasModelBuilder.Colors.Golden or MANURE_TEXT
	showLine(amountLine, format:format(shownAmount), color, 1, MERGE_TIME)
	if shownCombo >= 2 then
		local colorIndex = math.min(math.floor(shownCombo / Settings.ComboStep) + 1, #COMBO_COLORS)
		local size = math.min(0.75 + shownCombo * 0.025, 1.3)
		showLine(comboLine, ("Kombo x%d"):format(shownCombo), COMBO_COLORS[colorIndex], size, Settings.ComboTime)
	elseif comboLine.Shown then
		hideLine(comboLine)
	end
	if shownBonus > 0 then
		showLine(bonusLine, ("+%d Bonus!"):format(shownBonus), Palette.Colors.Green, 1, MERGE_TIME)
	end
end

task.spawn(function()
	while true do
		task.wait(0.1)
		local now = os.clock()
		for _, line in ipairs(lines) do
			if line.Shown and now >= line.Until then
				hideLine(line)
			end
		end
		if not amountLine.Shown then
			shownAmount, shownGolden = 0, false
		end
		if not bonusLine.Shown then
			shownBonus = 0
		end
	end
end)

-- Funken und Klingeln beim Kombo-Bonus
local function bonusBurst(root, combo)
	playSound(Config.CoinSoundId, 1.2 + math.min(combo, 30) * 0.02, 0.5)
	if not root then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "ComboBurst"
	attachment.Parent = root
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Palette.Colors.Gold, Palette.Colors.Green)
	emitter.LightEmission = 0.8
	emitter.Size = NumberSequence.new(0.5, 0)
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Speed = NumberRange.new(8, 14)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 3
	emitter.Rate = 0
	emitter.Parent = attachment
	emitter:Emit(18)
	task.delay(1.2, function()
		attachment:Destroy()
	end)
end

------------------------------------------------------------------------
-- Einsammeln: Fladen fliegt zur Figur
------------------------------------------------------------------------
local blobCount = 0
local lastPlopp = 0

local function flyBlob(position, target, golden)
	if blobCount >= MAX_BLOBS then
		return
	end
	blobCount += 1
	local blob = Instance.new("Part")
	blob.Shape = Enum.PartType.Ball
	blob.Size = Vector3.new(0.9, 0.9, 0.9)
	blob.Anchored = true
	blob.CanCollide = false
	blob.CanQuery = false
	blob.CanTouch = false
	blob.Color = golden and BiogasModelBuilder.Colors.Golden or BiogasModelBuilder.Colors.Manure
	blob.Material = golden and Enum.Material.Neon or Enum.Material.SmoothPlastic
	blob.CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0))
	blob.Parent = workspace
	local fly = TweenService:Create(blob, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = CFrame.new(target),
		Size = Vector3.new(0.3, 0.3, 0.3),
	})
	fly.Completed:Connect(function()
		blobCount -= 1
		blob:Destroy()
	end)
	fly:Play()
end

local function onCollected(amount, golden, position, combo, bonus)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if typeof(position) ~= "Vector3" then
		position = root and root.Position or Vector3.zero
	end
	combo = combo or 0
	bonus = bonus or 0
	flyBlob(position, root and root.Position or position, golden)

	local now = os.clock()
	if now - lastPlopp >= PLOPP_GAP then
		lastPlopp = now
		local pitch = (golden and 1.1 or 1.4) + math.min(combo, 25) * 0.04 + math.random() * 0.1
		playSound(Config.MilkDoneSoundId, pitch, golden and 0.8 or 0.45)
	end
	if bonus > 0 then
		bonusBurst(root, combo)
	end

	shownAmount += amount or 0
	shownGolden = shownGolden or golden == true
	shownBonus += bonus
	shownCombo = combo
	billboard.Adornee = root
	billboard.Enabled = root ~= nil
	if not renderQueued then
		renderQueued = true
		task.defer(render)
	end
end

-- Das RemoteEvent baut Maxi (default.project.json); bis es da ist, warten wir darauf
local function hookRemote(remote)
	if remote.Name == "ManureCollected" and remote:IsA("RemoteEvent") then
		remote.OnClientEvent:Connect(onCollected)
	end
end
for _, remote in ipairs(Remotes:GetChildren()) do
	hookRemote(remote)
end
Remotes.ChildAdded:Connect(hookRemote)

------------------------------------------------------------------------
-- Dreckige Kühe: Fliegen + rotes Schild
------------------------------------------------------------------------
local function flies(parent)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Flies"
	emitter.Color = ColorSequence.new(Color3.fromRGB(25, 25, 25))
	emitter.LightInfluence = 1
	emitter.Size = NumberSequence.new(0.2)
	emitter.Lifetime = NumberRange.new(1, 1.6)
	emitter.Speed = NumberRange.new(1.5, 3)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.RotSpeed = NumberRange.new(-200, 200)
	emitter.Acceleration = Vector3.new(0, 0.5, 0)
	emitter.Drag = 2
	emitter.Rate = 0
	emitter.Parent = parent
	return emitter
end

local function dirtLabel(parent)
	local sign = Instance.new("BillboardGui")
	sign.Name = "DirtLabel"
	sign.Size = UDim2.fromOffset(150, 30)
	sign.StudsOffsetWorldSpace = Vector3.new(0, 4.6, 0)
	sign.MaxDistance = 80
	sign.LightInfluence = 0
	sign.Enabled = false
	sign.Parent = parent
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Palette.Fonts.Heading
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 96, 80)
	label.Parent = sign
	local stroke = Instance.new("UIStroke")
	stroke.Color = Palette.Colors.Outline
	stroke.Thickness = 2.5
	stroke.Parent = label
	return sign, label
end

local function watchCow(cow)
	if not cow:IsA("Model") then
		return
	end
	-- die Teile kommen oft erst kurz nach dem Modell beim Client an: bis zu 5 s warten
	local body = cow.PrimaryPart
	local deadline = os.clock() + 5
	while not body and os.clock() < deadline and cow.Parent do
		task.wait(0.1)
		body = cow.PrimaryPart or cow:FindFirstChild("Torso", true)
	end
	if not body then
		return
	end
	local emitter = flies(body)
	local sign, label = dirtLabel(body)
	local function update()
		local dirty = math.clamp(cow:GetAttribute("Dirty") or 0, 0, 5)
		emitter.Rate = dirty * 4
		sign.Enabled = dirty > 0
		label.Text = ("Dreckig −%d %%"):format(dirty * DIRT_PER_PILE)
	end
	cow:GetAttributeChangedSignal("Dirty"):Connect(update)
	update()
end

for _, cow in ipairs(CollectionService:GetTagged("Cow")) do
	task.spawn(watchCow, cow)
end
CollectionService:GetInstanceAddedSignal("Cow"):Connect(watchCow)

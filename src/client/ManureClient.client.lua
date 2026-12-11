-- ManureClient.client.lua
-- Cow Farm 2.0, Schritt 1: alles, was man vom Mist SIEHT und HÖRT. Entschieden wird nichts hier,
-- das macht der Server (Schnittstelle: ARBEIT.md "Schritt 1: Mist + Biogas").
--   * Einsammeln: Remotes.ManureCollected (amount, golden, position) -> Fladen fliegt zur Figur,
--     "plopp" und "+3 Mist" (golden: goldener Text, Funkeln)
--   * Dreckige Kühe: Attribut "Dirty" (0-5) am Kuh-Modell (Tag "Cow") -> Fliegen + rotes "Dreckig -30 %"
--   * Biogasanlage: Attribute "Tank"/"TankMax" am Modell "BiogasPlant" -> Kuppel wird heller und "atmet"
-- Gibt es den Server-Teil noch nicht, passiert einfach nichts (kein Fehler).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared:WaitForChild("Palette"))
local BiogasModelBuilder = require(Shared:WaitForChild("BiogasModelBuilder"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local player = Players.LocalPlayer

local PLOPP_SOUND = "rbxassetid://9125703162" -- kurzes Platschen (ProSoundEffects), höher abgespielt
local DIRT_PER_PILE = 10 -- Prozent weniger Milch pro Fladen (nur für die Anzeige; rechnen tut der Server)

local function playSound(soundId, speed, volume)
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

-- Schwebender Text an einer Stelle, steigt auf und verblasst
local function floatingText(position, text, color)
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(position + Vector3.new(0, 2.5, 0))
	anchor.Parent = workspace
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(160, 40)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.Parent = anchor
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Palette.Fonts.Heading
	label.TextScaled = true
	label.TextColor3 = color
	label.Text = text
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Color = Palette.Colors.Outline
	stroke.Thickness = 2.5
	stroke.Parent = label
	local info = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(anchor, info, { CFrame = anchor.CFrame + Vector3.new(0, 2.5, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	task.delay(1, function()
		anchor:Destroy()
	end)
end

------------------------------------------------------------------------
-- Einsammeln: Fladen fliegt zur Figur
------------------------------------------------------------------------
local function onCollected(amount, golden, position)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if typeof(position) ~= "Vector3" then
		position = root and root.Position or Vector3.zero
	end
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
	local target = root and root.Position or position
	local fly = TweenService:Create(blob, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = CFrame.new(target),
		Size = Vector3.new(0.3, 0.3, 0.3),
	})
	fly.Completed:Connect(function()
		blob:Destroy()
	end)
	fly:Play()

	playSound(PLOPP_SOUND, golden and 1.1 or 1.6 + math.random() * 0.3, golden and 0.8 or 0.45)
	local where = root and root.Position or position
	if golden then
		floatingText(where, ("+%d Goldmist!"):format(amount or 0), BiogasModelBuilder.Colors.Golden)
	else
		floatingText(where, ("+%d Mist"):format(amount or 0), Color3.fromRGB(214, 170, 120))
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
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "DirtLabel"
	billboard.Size = UDim2.fromOffset(150, 30)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 4.6, 0)
	billboard.MaxDistance = 80
	billboard.LightInfluence = 0
	billboard.Enabled = false
	billboard.Parent = parent
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Palette.Fonts.Heading
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 96, 80)
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Color = Palette.Colors.Outline
	stroke.Thickness = 2.5
	stroke.Parent = label
	return billboard, label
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
	local billboard, label = dirtLabel(body)
	local function update()
		local dirty = math.clamp(cow:GetAttribute("Dirty") or 0, 0, 5)
		emitter.Rate = dirty * 4
		billboard.Enabled = dirty > 0
		label.Text = ("Dreckig −%d %%"):format(dirty * DIRT_PER_PILE)
	end
	cow:GetAttributeChangedSignal("Dirty"):Connect(update)
	update()
end

for _, cow in ipairs(CollectionService:GetTagged("Cow")) do
	task.spawn(watchCow, cow)
end
CollectionService:GetInstanceAddedSignal("Cow"):Connect(watchCow)

------------------------------------------------------------------------
-- Biogasanlage: Kuppel zeigt, wie viel Mist gerade verarbeitet wird
------------------------------------------------------------------------
local watchedPlants = {}

local function watchPlant(plant)
	if watchedPlants[plant] or not (plant:IsA("Model") and plant.Name == "BiogasPlant") then
		return
	end
	local dome = plant:WaitForChild("Biogas_Kuppel", 5)
	if not dome then
		return
	end
	watchedPlants[plant] = true
	local baseSize = dome.Size
	local baseCFrame = dome.CFrame
	local breathing = nil
	local function update()
		local tank = plant:GetAttribute("Tank") or 0
		local tankMax = math.max(plant:GetAttribute("TankMax") or 100, 1)
		local ratio = math.clamp(tank / tankMax, 0, 1)
		TweenService:Create(dome, TweenInfo.new(0.4), {
			Color = BiogasModelBuilder.Colors.Dome:Lerp(BiogasModelBuilder.Colors.DomeFull, ratio),
		}):Play()
		if tank > 0 and not breathing then
			-- "atmet", solange Gas entsteht
			breathing = TweenService:Create(
				dome,
				TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{
					Size = baseSize * Vector3.new(1.02, 1.08, 1.02),
					CFrame = baseCFrame + Vector3.new(0, baseSize.Y * 0.04, 0),
				}
			)
			breathing:Play()
		elseif tank <= 0 and breathing then
			breathing:Cancel()
			breathing = nil
			dome.Size = baseSize
			dome.CFrame = baseCFrame
		end
	end
	plant:GetAttributeChangedSignal("Tank"):Connect(update)
	plant:GetAttributeChangedSignal("TankMax"):Connect(update)
	plant.Destroying:Connect(function()
		watchedPlants[plant] = nil
	end)
	update()
end

for _, item in ipairs(workspace:GetDescendants()) do
	if item.Name == "BiogasPlant" then
		task.spawn(watchPlant, item)
	end
end
workspace.DescendantAdded:Connect(function(item)
	if item.Name == "BiogasPlant" then
		task.spawn(watchPlant, item)
	end
end)

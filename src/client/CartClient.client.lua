-- CartClient.client.lua
-- Zeigt die Schubkarre in echt: Wer Mist geladen hat (Attribut CartManure am Spieler, setzt der Server),
-- schiebt vor sich eine Karre her. Nur Optik, jeder Client baut sie selbst für alle Spieler.
--   * Haufen wächst mit CartManure / CartCapacity, beim Besitzer steht bei voller Karre "VOLL!" darüber
--   * größere CartCapacity = etwas größere Karre und andere Wannen-Farbe
--   * Rad dreht sich mit dem Weg, beim Laufen wackelt sie leicht, in Kurven legt sie sich schräg
--   * unsichtbar beim Sitzen/Melken, tot, in der Ich-Perspektive und weit weg von der Kamera
--   * nach dem Abladen bleibt sie kurz stehen und verblasst dann

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BiogasMeshData = require(Shared:WaitForChild("BiogasMeshData"))
local BiogasModelBuilder = require(Shared:WaitForChild("BiogasModelBuilder"))
local Palette = require(Shared:WaitForChild("Palette"))

local player = Players.LocalPlayer

local VIEW_DISTANCE = 200 -- weiter weg von der Kamera gibt es keine Karre
local BASE_SCALE = 1.6 -- das Blender-Modell ist klein
local HAND_DISTANCE = 0.7 -- so weit vor der Körpermitte enden die Griffe
local PARK_TIME = 1.5 -- Sekunden, die die leere Karre noch stehen bleibt
local FADE_TIME = 0.4
local FILL_SPEED = 6 -- wie schnell der Haufen zur neuen Höhe wächst
local TURN_SPEED = 14 -- wie schnell die Karre der Blickrichtung folgt
local MAX_LEAN = math.rad(9) -- Neigung in Kurven
local LIFT = math.rad(4) -- beim Schieben sind die Griffe angehoben
local TELEPORT_DISTANCE = 15 -- größerer Sprung in einem Frame = Teleport, nicht gefahren
local DEFAULT_CAPACITY = 25

-- Stufen der Karre: ab dieser CartCapacity gelten Größe und Farbe
local TIERS = {
	{ Capacity = 400, Size = 1.24, Color = Color3.fromRGB(240, 190, 60) },
	{ Capacity = 200, Size = 1.18, Color = Color3.fromRGB(146, 84, 200) },
	{ Capacity = 100, Size = 1.12, Color = Color3.fromRGB(204, 62, 54) },
	{ Capacity = 50, Size = 1.06, Color = Color3.fromRGB(58, 124, 204) },
	{ Capacity = 0, Size = 1, Color = Color3.fromRGB(70, 140, 80) },
}

local PART_NAMES = { "Karre_Wanne", "Karre_Gestell", "Karre_Rad", "Karre_Mist" }
local Data = BiogasMeshData.Parts
local WHEEL = Data.Karre_Rad
local HEAP = Data.Karre_Mist
-- Ende der Griffe hinter der Karren-Mitte (+Z)
local HANDLE_END = Data.Karre_Gestell.Center.Z + Data.Karre_Gestell.Size.Z / 2

local folder = Instance.new("Folder")
folder.Name = "Schubkarren"
folder.Parent = workspace

local states = {} -- [Player] = Zustand

local function wrapAngle(a)
	return (a + math.pi) % (2 * math.pi) - math.pi
end

local function numberAttribute(owner, name, default)
	local value = owner:GetAttribute(name)
	return type(value) == "number" and value or default
end

local function tierOf(capacity)
	for _, tier in ipairs(TIERS) do
		if capacity >= tier.Capacity then
			return tier
		end
	end
	return TIERS[#TIERS]
end

------------------------------------------------------------------------
-- Karre bauen, färben, füllen
------------------------------------------------------------------------
local function addFullLabel(root)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "FullLabel"
	billboard.Size = UDim2.fromOffset(110, 36)
	billboard.LightInfluence = 0
	billboard.MaxDistance = 80
	billboard.Enabled = false
	billboard.Adornee = root
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Palette.Fonts.Heading
	label.TextScaled = true
	label.TextColor3 = Palette.Colors.Orange
	label.Text = "VOLL!"
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Color = Palette.Colors.Outline
	stroke.Thickness = 2.5
	stroke.Parent = label
	billboard.Parent = root
	return billboard
end

local function buildCart(state)
	local model = BiogasModelBuilder.BuildCart(CFrame.identity)
	local parts = {}
	for i, name in ipairs(PART_NAMES) do
		parts[i] = model:FindFirstChild(name)
		if not parts[i] then
			model:Destroy()
			return false
		end
	end
	parts[5] = model.PrimaryPart
	for _, part in ipairs(parts) do
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
	end
	state.Model = model
	state.Parts = parts
	state.CFrames = table.create(#parts, CFrame.identity)
	state.Label = state.Owner == player and addFullLabel(model.PrimaryPart) or nil
	state.Tier = nil
	state.Fill = 0
	state.ShownFill = nil
	state.ShownHidden = nil
	return true
end

local function destroyCart(state)
	if state.Model then
		state.Model:Destroy()
	end
	state.Model = nil
	state.Parts = nil
	state.Label = nil
	state.Alpha = 0
	state.Following = false
	state.Emptied = nil
end

local function applyTier(state, tier)
	if state.Tier == tier then
		return
	end
	state.Tier = tier
	state.Scale = BASE_SCALE * tier.Size
	for i, name in ipairs(PART_NAMES) do
		state.Parts[i].Size = Data[name].Size * state.Scale
	end
	state.Parts[1].Color = tier.Color
	state.ShownFill = nil -- Haufen neu ausmessen
end

-- Die Wanne wird nach oben breiter: der Haufen steigt deshalb mit und wird dabei breiter und höher
local function applyFill(state, dt, ratio)
	state.Fill += (ratio - state.Fill) * (1 - math.exp(-FILL_SPEED * dt))
	if math.abs(ratio - state.Fill) < 0.005 then
		state.Fill = ratio
	end
	local fill = state.Fill
	if state.ShownFill == fill then
		return
	end
	state.ShownFill = fill
	local heap = state.Parts[4]
	local wide = 0.6 + 0.32 * fill
	local height = 0.2 + 0.45 * fill
	heap.Transparency = fill <= 0 and 1 or 0
	heap.Size = Vector3.new(HEAP.Size.X * wide, height, HEAP.Size.Z * wide) * state.Scale
	state.HeapCenter = Vector3.new(HEAP.Center.X, 0.7 + 0.6 * fill + height / 2, HEAP.Center.Z) * state.Scale
end

------------------------------------------------------------------------
-- Bewegung
------------------------------------------------------------------------
-- Abstand von der Körpermitte zum Boden (R6: Beine sind 2 Studs lang, R15: HipHeight)
local function groundOffset(humanoid, root)
	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		return humanoid.HipHeight + root.Size.Y * 1.5
	end
	return humanoid.HipHeight + root.Size.Y / 2
end

local function follow(state, dt, humanoid, root)
	local look = root.CFrame.LookVector
	local heading = math.atan2(-look.X, -look.Z)
	if not state.Following then
		state.Following = true
		state.Heading = heading
		state.Position = nil
		state.Walk = 0
		state.Lean = 0
	end
	local turn = wrapAngle(heading - state.Heading) * (1 - math.exp(-TURN_SPEED * dt))
	state.Heading = wrapAngle(state.Heading + turn)

	local ground = root.Position - Vector3.new(0, groundOffset(humanoid, root), 0)
	local facing = CFrame.Angles(0, state.Heading, 0)
	local position = ground + facing.LookVector * (HAND_DISTANCE + HANDLE_END * state.Scale)

	local moved = 0
	if state.Position then
		local delta = position - state.Position
		if delta.Magnitude < TELEPORT_DISTANCE then
			moved = delta:Dot(facing.LookVector) -- rückwärts = negativ
		end
	end
	state.Position = position
	state.Spin = (state.Spin - moved / (WHEEL.Size.Z / 2 * state.Scale)) % (2 * math.pi)
	state.Phase = (state.Phase + math.abs(moved) * 0.9) % (2 * math.pi)

	local speed = math.abs(moved) / dt
	local blend = 1 - math.exp(-10 * dt)
	state.Walk += (math.clamp(speed / 12, 0, 1) - state.Walk) * blend
	local lean = math.clamp(turn / dt * 0.05, -MAX_LEAN, MAX_LEAN) * state.Walk
	state.Lean += (lean - state.Lean) * blend

	-- um die Stelle kippen, an der das Rad den Boden berührt
	local pivot = CFrame.new(0, 0, WHEEL.Center.Z * state.Scale)
	local bounce = math.abs(math.sin(state.Phase)) * 0.09 * state.Walk
	local pitch = -(LIFT + math.sin(state.Phase * 2) * math.rad(0.8)) * state.Walk
	state.Pose = CFrame.new(position + Vector3.new(0, bounce, 0))
		* facing
		* pivot
		* CFrame.Angles(pitch, 0, state.Lean)
		* pivot:Inverse()
end

local function placeParts(state)
	local pose, scale, cframes = state.Pose, state.Scale, state.CFrames
	cframes[1] = pose * CFrame.new(Data.Karre_Wanne.Center * scale)
	cframes[2] = pose * CFrame.new(Data.Karre_Gestell.Center * scale)
	cframes[3] = pose * CFrame.new(WHEEL.Center * scale) * CFrame.Angles(state.Spin, 0, 0)
	cframes[4] = pose * CFrame.new(state.HeapCenter)
	cframes[5] = pose
	workspace:BulkMoveTo(state.Parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
end

------------------------------------------------------------------------
-- Ein Spieler, ein Frame
------------------------------------------------------------------------
local function update(state, dt, now, camera)
	local owner = state.Owner
	local manure = numberAttribute(owner, "CartManure", 0)
	if manure <= 0 and not state.Model then
		return
	end
	local capacity = math.max(numberAttribute(owner, "CartCapacity", DEFAULT_CAPACITY), 1)
	local cameraPosition = camera.CFrame.Position

	local character = owner.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if state.Character ~= character then
		state.Character = character -- neu gespawnt: nicht vom alten Platz herüberfahren
		state.Following = false
	end
	local usable = humanoid ~= nil
		and root ~= nil
		and character:IsDescendantOf(workspace)
		and humanoid.Health > 0
		and not humanoid.Sit

	-- zu weit weg: sofort weg damit
	local center = root and root.Position or state.Position
	if not center or (center - cameraPosition).Magnitude > VIEW_DISTANCE then
		destroyCart(state)
		return
	end

	local show
	if manure > 0 then
		state.Emptied = nil
		show = usable
	else
		state.Emptied = state.Emptied or now
		state.Following = false -- leer: stehen bleiben
		show = usable and now - state.Emptied < PARK_TIME
	end

	if not state.Model then
		if not show or state.Broken then
			return
		end
		if not buildCart(state) then
			state.Broken = true -- Teile fehlen: nicht jeden Frame neu versuchen
			return
		end
	end

	if show and manure > 0 then
		applyTier(state, tierOf(capacity))
		follow(state, dt, humanoid, root)
	else
		state.Following = false
	end
	if not state.Pose or not state.Scale then
		destroyCart(state)
		return
	end

	local step = dt / FADE_TIME
	state.Alpha = math.clamp(state.Alpha + (show and step or -step), 0, 1)
	if state.Alpha <= 0 then
		destroyCart(state)
		return
	end

	local ratio = math.clamp(manure / capacity, 0, 1)
	applyFill(state, dt, ratio)
	placeParts(state)

	-- eigene Karre in der Ich-Perspektive ausblenden
	local head = character and character:FindFirstChild("Head")
	local firstPerson = owner == player and head ~= nil and (head.Position - cameraPosition).Magnitude < 1.5
	local hidden = firstPerson and 1 or 1 - state.Alpha
	if state.ShownHidden ~= hidden then
		state.ShownHidden = hidden
		for _, part in ipairs(state.Parts) do
			part.LocalTransparencyModifier = hidden
		end
	end
	if state.Label then
		state.Label.Enabled = show and ratio >= 1 and not firstPerson
		if state.Label.Enabled then
			state.Label.StudsOffsetWorldSpace = Vector3.new(0, 2.6 * state.Scale + math.sin(now * 4) * 0.15, 0)
		end
	end
	if state.Model.Parent ~= folder then
		state.Model.Parent = folder
	end
end

------------------------------------------------------------------------
-- Spieler kommen und gehen
------------------------------------------------------------------------
local function addPlayer(owner)
	if not states[owner] then
		states[owner] = { Owner = owner, Alpha = 0, Spin = 0, Phase = 0, Following = false }
	end
end

Players.PlayerAdded:Connect(addPlayer)
for _, owner in ipairs(Players:GetPlayers()) do
	addPlayer(owner)
end
Players.PlayerRemoving:Connect(function(owner)
	local state = states[owner]
	states[owner] = nil
	if state then
		destroyCart(state)
	end
end)

RunService.RenderStepped:Connect(function(deltaTime)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local dt = math.clamp(deltaTime, 1 / 1000, 0.1)
	local now = os.clock()
	for _, state in pairs(states) do
		update(state, dt, now, camera)
	end
end)

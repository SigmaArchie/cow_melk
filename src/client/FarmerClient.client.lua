-- FarmerClient.client.lua
-- Bewegt den Auto-Melker-Bauern (FarmerModel). Der Server (FarmerManager) setzt nur Attribute,
-- hier wird daraus eine flüssige Bewegung – bei allen Spielern gleich, weil alles aus der Serverzeit
-- gerechnet wird:
--   State = "Walk":  läuft den Weg aus "Path" ab (ab PathStart mit Speed), Beine und Arme schwingen,
--                    in der rechten Hand der leere Melk-Eimer
--   State = "Sit":   setzt sich auf den Schemel (SitCFrame) und melkt: Arme ziehen abwechselnd
--   State = "Stand": steht (StandCFrame) und schaut sich gemütlich um
-- Den eigenen Bauern anklicken öffnet das Auto-Melker-Fenster.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FarmerModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("FarmerModel"))
local UIBus = require(script.Parent:WaitForChild("UIBus"))

local player = Players.LocalPlayer
local Rig = FarmerModel.Rig

local ANIMATION_DISTANCE = 220 -- weiter weg bleibt er stehen, wo der Server ihn hingestellt hat
local GROUPS = { "Body", "Head", "ArmL", "ArmR", "LegL", "LegR" }
local SIT_TIME = 0.35 -- Sekunden zum Hinsetzen / Aufstehen
local STEP_SPEED = 6 -- Studs pro Sekunde beim Umsetzen (Schemel <-> daneben)
local TURN_SPEED = math.rad(320) -- Grad pro Sekunde beim Umdrehen

local farmers = {} -- [Model] = Zustand

local function cameraPosition()
	local camera = workspace.CurrentCamera
	return camera and camera.CFrame.Position or Vector3.zero
end

local function approach(value, target, step)
	if value < target then
		return math.min(target, value + step)
	end
	return math.max(target, value - step)
end

local function headingOf(direction)
	return math.atan2(-direction.X, -direction.Z)
end

local function wrapAngle(a)
	return (a + math.pi) % (2 * math.pi) - math.pi
end

------------------------------------------------------------------------
-- Einrichten: Teile und ihre Lage relativ zum jeweiligen Gelenk merken
------------------------------------------------------------------------
local function setup(model)
	if farmers[model] or not model:IsDescendantOf(workspace) then
		return
	end
	farmers[model] = false -- wird gerade eingerichtet
	local root = model:WaitForChild("Root", 15)
	local groups = {}
	for _, name in ipairs(GROUPS) do
		groups[name] = root and model:WaitForChild(name, 15)
		if not groups[name] then
			farmers[model] = nil
			return
		end
	end
	local rootCF = root.CFrame
	local state = {
		Model = model,
		Groups = {},
		Carried = {},
		Parts = {},
		Phase = 0,
		Walk = 0,
		Sit = 0,
		Position = nil,
		Heading = nil,
	}
	for name, g in pairs(groups) do
		local joint = rootCF * CFrame.new(g:GetAttribute("Joint") or Vector3.zero)
		local entry = { Parts = {}, Offsets = {} }
		for _, item in ipairs(g:GetDescendants()) do
			if item:IsA("BasePart") then
				table.insert(entry.Parts, item)
				table.insert(entry.Offsets, joint:ToObjectSpace(item.CFrame))
				if item:GetAttribute("Carried") then
					table.insert(state.Carried, item)
				end
			end
		end
		state.Groups[name] = entry
	end
	-- eigenen Bauern anklicken -> Auto-Melker-Fenster
	local click = model:FindFirstChildOfClass("ClickDetector")
	if click and model:GetAttribute("OwnerUserId") == player.UserId then
		click.MouseClick:Connect(function(clicker)
			if clicker == player then
				UIBus.OpenPage:Fire("AutoMilker")
			end
		end)
	end
	farmers[model] = state
end

for _, model in ipairs(CollectionService:GetTagged("Farmer")) do
	task.spawn(setup, model)
end
CollectionService:GetInstanceAddedSignal("Farmer"):Connect(function(model)
	task.spawn(setup, model)
end)
CollectionService:GetInstanceRemovedSignal("Farmer"):Connect(function(model)
	farmers[model] = nil
end)

------------------------------------------------------------------------
-- Ziel aus den Attributen: Stelle am Boden, Blickrichtung, läuft er, sitzt er (Hüft-Höhe)
------------------------------------------------------------------------
local function target(state, now)
	local model = state.Model
	local kind = model:GetAttribute("State")
	local groundY = model:GetAttribute("GroundY") or 0
	if kind == "Walk" then
		local text = model:GetAttribute("Path")
		if text ~= state.PathText then
			state.PathText = text
			state.Points = FarmerModel.DecodePath(text, groundY)
		end
		local start = model:GetAttribute("PathStart") or now
		local speed = model:GetAttribute("Speed") or 6
		local position, direction, done = FarmerModel.SamplePath(state.Points, (now - start) * speed)
		return position, direction, not done, nil, speed
	elseif kind == "Sit" then
		local sit = model:GetAttribute("SitCFrame")
		if typeof(sit) == "CFrame" then
			return Vector3.new(sit.X, groundY, sit.Z), sit.LookVector, false, sit.Y, 0
		end
	end
	local stand = model:GetAttribute("StandCFrame")
	if typeof(stand) == "CFrame" then
		return stand.Position, stand.LookVector, false, nil, 0
	end
	local pivot = model:GetPivot()
	return pivot.Position, pivot.LookVector, false, nil, 0
end

local function animate(state, now, dt, parts, cframes)
	local position, direction, walking, sitHip, speed = target(state, now)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	local wantHeading = flat.Magnitude > 0.01 and headingOf(flat) or (state.Heading or 0)

	-- Stelle: beim Laufen genau auf dem Weg, sonst kurz hinübergehen (Schemel), weit weg = springen
	if not state.Position or walking or (position - state.Position).Magnitude > 8 then
		state.Position = position
	else
		local diff = position - state.Position
		local step = STEP_SPEED * dt
		state.Position = diff.Magnitude > step and state.Position + diff.Unit * step or position
	end
	if not state.Heading then
		state.Heading = wantHeading
	else
		local turn = wrapAngle(wantHeading - state.Heading)
		state.Heading += math.clamp(turn, -TURN_SPEED * dt, TURN_SPEED * dt)
	end
	state.Walk = approach(state.Walk, walking and 1 or 0, dt * 5)
	state.Sit = approach(state.Sit, sitHip and 1 or 0, dt / SIT_TIME)
	if sitHip then
		state.SitHip = sitHip
	end
	state.Phase += dt * math.max(speed, 3) * 1.15

	local walk, sit = state.Walk, state.Sit
	local swing = math.sin(state.Phase) * 0.6 * walk
	local bob = math.abs(math.sin(state.Phase)) * 0.12 * walk
	local standHip = state.Position.Y + Rig.Hip + bob
	local hipY = standHip + ((state.SitHip or standHip) - standHip) * sit

	-- Melken: Arme vor, abwechselnd ziehen; im Stehen leicht atmen und umschauen
	local pull = math.sin(now * 2 * math.pi * 1.6)
	local idle = (1 - walk) * (1 - sit)
	local armL = swing * -0.8 + sit * (math.rad(62) + pull * math.rad(12)) + idle * math.sin(now * 1.3) * 0.04
	local armR = swing * 0.8 + sit * (math.rad(62) - pull * math.rad(12)) - idle * math.sin(now * 1.3) * 0.04
	local legL = swing * (1 - sit) + sit * math.rad(72)
	local legR = -swing * (1 - sit) + sit * math.rad(72)
	local lean = sit * math.rad(12) + walk * math.rad(4)
	local nod = sit * math.rad(14) + sit * pull * math.rad(2)
	local look = idle * math.sin(now * 0.45) * 0.45

	local hip = CFrame.new(state.Position.X, hipY, state.Position.Z) * CFrame.Angles(0, state.Heading, 0)
	local body = hip * CFrame.Angles(-lean, 0, 0)
	local poses = {
		Body = body,
		Head = body * CFrame.new(0, Rig.Neck - Rig.Hip, 0) * CFrame.Angles(0, look, 0) * CFrame.Angles(-nod, 0, 0),
		ArmL = body * CFrame.new(-Rig.ShoulderX, Rig.Shoulder - Rig.Hip, 0) * CFrame.Angles(armL, 0, 0),
		ArmR = body * CFrame.new(Rig.ShoulderX, Rig.Shoulder - Rig.Hip, 0) * CFrame.Angles(armR, 0, 0),
		LegL = hip * CFrame.new(-Rig.LegX, 0, 0) * CFrame.Angles(legL, 0, 0),
		LegR = hip * CFrame.new(Rig.LegX, 0, 0) * CFrame.Angles(legR, 0, 0),
	}
	for name, entry in pairs(state.Groups) do
		local joint = poses[name]
		for i, part in ipairs(entry.Parts) do
			table.insert(parts, part)
			table.insert(cframes, joint * entry.Offsets[i])
		end
	end
	-- beim Melken steht sein Eimer unter der Kuh: den in der Hand ausblenden
	local hidden = sit > 0.5 and 1 or 0
	for _, part in ipairs(state.Carried) do
		part.LocalTransparencyModifier = hidden
	end
end

RunService.Heartbeat:Connect(function(dt)
	local camPos = cameraPosition()
	local now = workspace:GetServerTimeNow()
	local parts, cframes = {}, {}
	for model, state in pairs(farmers) do
		if not model.Parent then
			farmers[model] = nil
		elseif state then
			local pivot = state.Position or model:GetPivot().Position
			if (pivot - camPos).Magnitude < ANIMATION_DISTANCE then
				animate(state, now, math.min(dt, 0.1), parts, cframes)
			else
				state.Position, state.Heading = nil, nil -- beim Wiederkommen direkt an die richtige Stelle
			end
		end
	end
	if #parts > 0 then
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end
end)

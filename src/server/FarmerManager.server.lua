-- FarmerManager.server.lua
-- Auto-Melker: ein Bauer (NPC) auf der eigenen Farm, der von Kuh zu Kuh geht und sie melkt –
-- gemütlich, selber melken ist schneller. Werte: CowData.Farmer · Logik: FarmerService ·
-- Modell + Wege: FarmerModel · Animation: FarmerClient · Kühe/Schemel/Eimer: MilkBridge (CowManager).
--
--   * Remotes.FarmerAction -> ("Hire") Bauer für Coins einstellen · ("Pause") / ("Resume")
--   * Gamepass "Auto-Melker" (CowManager setzt das Attribut HasAutoMilker) = Bauer gratis
--   * Ablauf: nächste bereite Kuh suchen -> auf den Gassen zwischen den Feldern hinlaufen ->
--     auf den Schemel setzen -> MilkTime Sekunden melken (Eimer füllt sich) -> Milch in den
--     Auto-Melker-Eimer, Kuh bekommt ihre normale Pause -> kurz durchschnaufen -> nächste Kuh.
--     Keine Kuh bereit oder Milchkanne voll: zurück zum Warteplatz hinter dem Gatter.
-- Attribute am Spieler (MenuUI): HasFarmer, FarmerPaused
-- Attribute am Bauern-Modell (FarmerClient): State = "Walk" | "Sit" | "Stand", Path (Weg als Text,
--   Welt-x/z), PathStart (Server-Zeit), Speed, GroundY, SitCFrame (Hüfte auf dem Schemel),
--   StandCFrame (Füße), OwnerUserId
-- Attribute an der Kuh: FarmerComing (er läuft hin -> die Kuh geht auf ihren Platz zurück),
--   FarmerMilking + BeingMilked (während er melkt; der Spieler kann sie dann nicht melken)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CowData = require(Shared:WaitForChild("CowData"))
local FarmerModel = require(Shared:WaitForChild("FarmerModel"))
local Palette = require(Shared:WaitForChild("Palette"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local FarmerService = require(script.Parent:WaitForChild("FarmerService"))
local ManureService = require(script.Parent:WaitForChild("ManureService"))
local MilkBridge = require(script.Parent:WaitForChild("MilkBridge"))

local Settings = CowData.Farmer
local Map = CowData.Map
local FarmerAction = DataService.GetRemote("FarmerAction", "RemoteFunction")

local STATUS_COLOR = Palette.Colors.Cream
local PAUSE_COLOR = Palette.Colors.Orange
local WORK_COLOR = Color3.fromRGB(150, 222, 132)

local workers = {} -- [player] = { Model, Status, Origin, Pos (lokal), Player }
local lastAction = {}

local function serverNow()
	return workspace:GetServerTimeNow()
end

local function formatTime(seconds)
	seconds = math.max(0, math.floor(seconds))
	return ("%d:%02d"):format(math.floor(seconds / 60), seconds % 60)
end

local function hasPass(player)
	return player:GetAttribute("HasAutoMilker") == true
end

local function findPlot(player)
	local layout = workspace:FindFirstChild("CowFarmLayout")
	local plots = layout and layout:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in ipairs(plots:GetChildren()) do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end
	return nil
end

local function alive(player, worker)
	return workers[player] == worker and worker.Model.Parent ~= nil and player.Parent ~= nil
end

------------------------------------------------------------------------
-- Umrechnen lokal (Plot) <-> Welt
------------------------------------------------------------------------
local function toWorld(worker, p)
	return (worker.Origin * CFrame.new(p.X, Map.GroundTop, p.Z)).Position
end

local function toLocal(worker, position)
	local p = worker.Origin:PointToObjectSpace(position)
	return Vector3.new(math.floor(p.X * 100 + 0.5) / 100, 0, math.floor(p.Z * 100 + 0.5) / 100)
end

local function directionToWorld(worker, direction)
	return (worker.Origin * CFrame.new(direction)).Position - worker.Origin.Position
end

------------------------------------------------------------------------
-- Zustände des Modells (FarmerClient liest die Attribute)
------------------------------------------------------------------------
local function setStatus(worker, text, color)
	worker.Status.Text = text
	worker.Status.TextColor3 = color or STATUS_COLOR
end

-- stehen bleiben (lokale Stelle, Blickrichtung in der Welt)
local function standAt(worker, localPos, direction)
	local position = toWorld(worker, localPos)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.01 then
		flat = directionToWorld(worker, Vector3.new(0, 0, -1))
	end
	local cf = CFrame.lookAt(position, position + flat.Unit)
	worker.Pos = localPos
	worker.Model:SetAttribute("StandCFrame", cf)
	worker.Model:SetAttribute("State", "Stand")
	worker.Model:PivotTo(cf)
end

-- Weg ablaufen (lokale Punkte). shouldAbort() = true -> sofort stehen bleiben (gibt false zurück)
local function walk(player, worker, points, shouldAbort)
	local length = FarmerService.PathLength(points)
	if length < 0.05 then
		worker.Pos = points[#points]
		return true
	end
	local world = {}
	for _, p in ipairs(points) do
		table.insert(world, toWorld(worker, p))
	end
	local speed = Settings.WalkSpeed
	local start = serverNow()
	local model = worker.Model
	model:SetAttribute("Path", FarmerModel.EncodePath(world))
	model:SetAttribute("PathStart", start)
	model:SetAttribute("Speed", speed)
	model:SetAttribute("State", "Walk")
	local duration = length / speed
	while true do
		task.wait(0.2)
		if not alive(player, worker) then
			return false
		end
		local elapsed = serverNow() - start
		if elapsed >= duration then
			break
		end
		if shouldAbort and shouldAbort() then
			local p, direction = FarmerModel.SamplePath(points, elapsed * speed)
			standAt(worker, Vector3.new(p.X, 0, p.Z), directionToWorld(worker, direction))
			return false
		end
	end
	local _, direction = FarmerModel.SamplePath(points, length)
	worker.Pos = points[#points]
	worker.LastDirection = directionToWorld(worker, direction)
	-- der Server stellt das Modell ans Ziel (für Spieler, bei denen gerade nichts animiert wird)
	local finish = world[#world]
	model:PivotTo(CFrame.lookAt(finish, finish + worker.LastDirection))
	return true
end

------------------------------------------------------------------------
-- Kühe
------------------------------------------------------------------------
local function isBusy(player, cowId, bridge)
	if bridge.IsPlayerMilking(player, cowId) then
		return true
	end
	local spot = bridge.GetSpot(player, cowId)
	return spot ~= nil and spot.Cow:GetAttribute("BeingMilked") == true
end

-- Milchkanne voll: er melkt nicht, sonst hätten die Kühe Pause und die Milch wäre weg
local function isCanFull(player)
	return DataService.GetMilkSpace(player) <= 0
end

local function stillReady(player, cowId, slot, bridge)
	local data = DataService.Get(player)
	local cow = data and data.Cows[cowId]
	return cow ~= nil
		and cow.Slot == slot
		and (cow.MilkReadyAt or 0) <= os.time()
		and FarmerService.IsWorking(data, hasPass(player))
		and not isCanFull(player)
		and not isBusy(player, cowId, bridge)
end

-- Oberkante eines (evtl. gedrehten) Parts
local function topOf(part)
	local cf, size = part.CFrame, part.Size
	return part.Position.Y
		+ 0.5
			* (math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z)
end

-- Sitzen: Hüfte auf dem Schemel, Blick zum Euter. Aufstehen: einen Schritt zurück Richtung Gasse.
local function seatFrames(worker, spot)
	local seat = spot.Seat
	local home = spot.Cow:GetAttribute("HomeCFrame")
	if typeof(home) ~= "CFrame" then
		home = spot.Cow:GetPivot()
	end
	local udder = home * Vector3.new(0, 0, spot.Cow:GetAttribute("UdderZ") or 1)
	local flat = (udder - seat.Position) * Vector3.new(1, 0, 1)
	local direction = flat.Magnitude > 0.1 and flat.Unit or home.RightVector
	local hip = Vector3.new(seat.Position.X, topOf(seat) + 0.05, seat.Position.Z)
	local groundY = worker.Origin.Position.Y + Map.GroundTop
	local feet = Vector3.new(seat.Position.X, groundY, seat.Position.Z) - direction * 1.1
	return CFrame.lookAt(hip, hip + direction), CFrame.lookAt(feet, feet + direction), direction
end

local function milkCow(player, worker, bridge, cow, path)
	local cowId, slot, name = cow.Id, cow.Slot, cow.Name
	local spot = bridge.GetSpot(player, cowId)
	if not spot then
		return
	end
	spot.Cow:SetAttribute("FarmerComing", true)
	setStatus(worker, "🚶 Geht zu " .. name, STATUS_COLOR)
	local arrived = walk(player, worker, path, function()
		return not stillReady(player, cowId, slot, bridge)
	end)
	if spot.Cow.Parent then
		spot.Cow:SetAttribute("FarmerComing", nil)
	end
	spot = bridge.GetSpot(player, cowId)
	if not arrived or not spot or not alive(player, worker) or not stillReady(player, cowId, slot, bridge) then
		if spot then
			spot.Cow:SetAttribute("FarmerComing", nil)
		end
		if arrived and alive(player, worker) then
			standAt(worker, worker.Pos, worker.LastDirection or Vector3.new(0, 0, -1))
		end
		return
	end

	-- hinsetzen und melken
	local sitCF, standCF, direction = seatFrames(worker, spot)
	local model = worker.Model
	model:SetAttribute("SitCFrame", sitCF)
	model:SetAttribute("StandCFrame", standCF)
	model:SetAttribute("State", "Sit")
	model:PivotTo(standCF)
	local function claim(target)
		target.Cow:SetAttribute("BeingMilked", true)
		target.Cow:SetAttribute("FarmerMilking", true)
		bridge.SetMilkingGear(target, true)
		target.SetFill(0)
	end
	claim(spot)
	bridge.RefreshLabels(player)
	setStatus(worker, ("🥛 Melkt %s"):format(name), WORK_COLOR)

	local steps = math.max(1, math.floor(Settings.MilkTime / 0.5 + 0.5))
	local finished = true
	for i = 1, steps do
		task.wait(Settings.MilkTime / steps)
		local data = DataService.Get(player)
		local real = data and data.Cows[cowId]
		local current = alive(player, worker) and bridge.GetSpot(player, cowId) or nil
		if not current or not real or real.Slot ~= slot then
			finished = false -- Kuh aufgehoben, Spieler weg ...
			break
		end
		if current ~= spot then
			-- Kuh wurde neu gebaut (z.B. gewachsen): am neuen Modell weitermachen
			spot = current
			claim(spot)
		end
		if isCanFull(player) then
			finished = false -- der Spieler hat die Milchkanne inzwischen voll gemacht: Kuh bleibt bereit
			break
		end
		spot.SetFill(i / steps)
		setStatus(worker, ("🥛 Melkt %s  %d %%"):format(name, math.floor(i / steps * 100 + 0.5)), WORK_COLOR)
	end

	local data = DataService.Get(player)
	local real = data and data.Cows[cowId]
	if finished and real then
		local now = os.time()
		-- dreckige Kuh: auch beim Bauern weniger Milch
		local dirtMultiplier = ManureService.GetDirtMultiplier(spot.Cow:GetAttribute("Dirty"))
		local milk = math.floor(FarmerService.GetMilk(real, now) * dirtMultiplier + 0.5)
		local info = CowData.Rarities[real.Rarity] or CowData.Rarities.Common
		real.MilkReadyAt = now + info.MilkCooldown
		local liters = DataService.AddAutoMilk(player, milk)
		if liters > 0 then
			local farmer = FarmerService.Ensure(data)
			farmer.Liters += liters
			farmer.Milked += 1
			bridge.ShowPopup(spot.Torso, ("+%s L"):format(CowData.FormatNumber(liters)), Palette.Colors.Cream)
			bridge.RefreshHeld(player)
		end
	end

	-- Kuh freigeben; Schemel und Eimer kurz danach wegräumen (wie beim Selbermelken)
	if spot.Cow.Parent then
		spot.Cow:SetAttribute("BeingMilked", false)
		spot.Cow:SetAttribute("FarmerMilking", nil)
	end
	bridge.RefreshLabels(player)
	local released = spot
	task.delay(1.5, function()
		if released.Cow.Parent and released.Cow:GetAttribute("BeingMilked") ~= true then
			released.SetFill(0)
			bridge.SetMilkingGear(released, false)
		end
	end)

	if alive(player, worker) then
		standAt(worker, toLocal(worker, standCF.Position), direction)
		if finished then
			setStatus(worker, "😮‍💨 Kurz durchschnaufen", STATUS_COLOR)
			task.wait(Settings.RestTime)
		end
	end
end

-- zurück zum Warteplatz (bricht ab, sobald shouldAbort() true ist)
local function goHome(player, worker, shouldAbort)
	local home = FarmerService.GetHome()
	if (worker.Pos - home).Magnitude < 0.1 then
		return true
	end
	local arrived = walk(player, worker, FarmerService.FindPath(worker.Pos, home), shouldAbort)
	if arrived and alive(player, worker) then
		standAt(worker, home, directionToWorld(worker, Vector3.new(0, 0, -1)))
	end
	return arrived
end

local function runWorker(player, worker)
	local bridge = MilkBridge.Get()
	local function busy(cowId)
		return isBusy(player, cowId, bridge)
	end
	local function seatOf(cow)
		local spot = bridge.GetSpot(player, cow.Id)
		if not spot or not spot.Seat or not spot.Seat.Parent then
			return nil
		end
		return toLocal(worker, spot.Seat.Position)
	end
	local function anyReady()
		local data = DataService.Get(player)
		return data ~= nil
			and not isCanFull(player)
			and FarmerService.IsWorking(data, hasPass(player))
			and FarmerService.ChooseCow(data.Cows, worker.Pos, os.time(), busy, seatOf) ~= nil
	end

	while alive(player, worker) do
		local data = DataService.Get(player)
		if not data then
			break
		end
		FarmerService.Ensure(data)
		if not FarmerService.IsWorking(data, hasPass(player)) then
			setStatus(worker, "☕ Macht Pause", PAUSE_COLOR)
			goHome(player, worker, function()
				return FarmerService.IsWorking(data, hasPass(player))
			end)
			task.wait(Settings.CheckInterval)
		elseif isCanFull(player) then
			setStatus(worker, "🥛 Milchkanne voll – bitte verkaufen!", PAUSE_COLOR)
			goHome(player, worker, function()
				return not isCanFull(player)
			end)
			task.wait(Settings.CheckInterval)
		else
			local now = os.time()
			local cow, path = FarmerService.ChooseCow(data.Cows, worker.Pos, now, busy, seatOf)
			if cow then
				milkCow(player, worker, bridge, cow, path)
			else
				local readyIn = FarmerService.GetNextReadyIn(data.Cows, now)
				if readyIn then
					setStatus(worker, ("💤 Wartet – nächste Kuh in %s"):format(formatTime(readyIn)), STATUS_COLOR)
				else
					setStatus(worker, "💤 Wartet – keine Kuh auf der Weide", STATUS_COLOR)
				end
				goHome(player, worker, anyReady)
				task.wait(Settings.CheckInterval)
			end
		end
		task.wait()
	end
end

------------------------------------------------------------------------
-- Bauer auf die Farm stellen / wegnehmen
------------------------------------------------------------------------
local function buildLabel(model)
	local head = model:FindFirstChild("Head")
	local headPart = head and head:FindFirstChild("Head")
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "FarmerLabel"
	billboard.Size = UDim2.fromOffset(210, 52)
	billboard.StudsOffset = Vector3.new(0, 2.6, 0)
	billboard.MaxDistance = 110
	billboard.LightInfluence = 0
	billboard.Adornee = headPart
	billboard.Parent = model
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "Name"
	nameLabel.Size = UDim2.fromScale(1, 0.55)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Palette.Fonts.Heading
	nameLabel.TextScaled = true
	nameLabel.TextColor3 = Palette.Colors.Cream
	nameLabel.TextStrokeTransparency = 0.3
	nameLabel.Text = "🧑‍🌾 " .. Settings.Name
	nameLabel.Parent = billboard
	local status = Instance.new("TextLabel")
	status.Name = "Status"
	status.Position = UDim2.fromScale(0, 0.55)
	status.Size = UDim2.fromScale(1, 0.45)
	status.BackgroundTransparency = 1
	status.Font = Palette.Fonts.Body
	status.TextScaled = true
	status.TextColor3 = STATUS_COLOR
	status.TextStrokeTransparency = 0.3
	status.Text = ""
	status.Parent = billboard
	return status
end

local function updateAttributes(player, data)
	local farmer = FarmerService.Ensure(data)
	player:SetAttribute("HasFarmer", FarmerService.IsHired(data, hasPass(player)))
	player:SetAttribute("FarmerPaused", farmer.Paused)
end

local function spawnFarmer(player)
	if workers[player] then
		return
	end
	local slot = player:GetAttribute("PlotSlot")
	local plot = findPlot(player)
	if not slot or not plot then
		return
	end
	local origin = CowData.GetPlotOrigin(slot)
	local home = FarmerService.GetHome()
	local position = (origin * CFrame.new(home.X, Map.GroundTop, home.Z)).Position
	local forward = (origin * CFrame.new(0, 0, -1)).Position - origin.Position
	local cf = CFrame.lookAt(position, position + forward)

	local model = FarmerModel.Build(cf)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("GroundY", position.Y)
	model:SetAttribute("StandCFrame", cf)
	model:SetAttribute("State", "Stand")
	pcall(function()
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	end)
	local status = buildLabel(model)
	-- anklicken öffnet beim Besitzer das Auto-Melker-Fenster (FarmerClient)
	local click = Instance.new("ClickDetector")
	click.MaxActivationDistance = 60
	click.Parent = model
	CollectionService:AddTag(model, "Farmer")
	model.Parent = plot

	local worker = { Model = model, Status = status, Origin = origin, Pos = home, Player = player }
	workers[player] = worker
	task.spawn(runWorker, player, worker)
end

local function removeFarmer(player)
	local worker = workers[player]
	workers[player] = nil
	if worker then
		worker.Model:Destroy()
	end
end

local function refreshPlayer(player)
	local data = DataService.Get(player)
	if not data then
		return
	end
	updateAttributes(player, data)
	if FarmerService.IsHired(data, hasPass(player)) then
		spawnFarmer(player)
	end
end

local function onPlayerAdded(player)
	local data = DataService.WaitForData(player)
	if not data or not player.Parent then
		return
	end
	-- warten, bis die Farm steht (CowManager)
	for _ = 1, 120 do
		if player:GetAttribute("PlotSlot") and findPlot(player) then
			break
		end
		task.wait(0.5)
	end
	player:GetAttributeChangedSignal("HasAutoMilker"):Connect(function()
		refreshPlayer(player) -- Gamepass gekauft
	end)
	refreshPlayer(player)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
Players.PlayerRemoving:Connect(function(player)
	removeFarmer(player)
	lastAction[player] = nil
end)

------------------------------------------------------------------------
-- Remote: einstellen, Pause
------------------------------------------------------------------------
FarmerAction.OnServerInvoke = function(player, action)
	if type(action) ~= "string" then
		return false, "Ungültig."
	end
	-- Spam-Schutz (Info darf öfter, das Fenster fragt beim Öffnen)
	local clock = os.clock()
	if action ~= "Info" then
		if lastAction[player] and clock - lastAction[player] < 0.4 then
			return false, "Langsam!"
		end
		lastAction[player] = clock
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Deine Daten laden noch."
	end
	local farmer = FarmerService.Ensure(data)

	if action == "Hire" then
		local ok, message = FarmerService.CanHire(data, hasPass(player))
		if not ok then
			return false, message
		end
		if not DataService.SpendCoins(player, Settings.Price) then
			return false, "Zu wenig Coins."
		end
		farmer.Owned = true
		farmer.Paused = false
		refreshPlayer(player)
		DataService.Notify(
			player,
			("🧑‍🌾 %s ist eingestellt! Er geht jetzt von Kuh zu Kuh und melkt – gemütlich."):format(
				Settings.Name
			),
			"rare"
		)
		return true
	elseif action == "Pause" or action == "Resume" then
		if not FarmerService.IsHired(data, hasPass(player)) then
			return false, "Du hast noch keinen Bauern."
		end
		farmer.Paused = action == "Pause"
		updateAttributes(player, data)
		return true
	elseif action == "Info" then
		return true,
			{
				Hired = FarmerService.IsHired(data, hasPass(player)),
				Paused = farmer.Paused,
				Liters = farmer.Liters,
				Milked = farmer.Milked,
			}
	end
	return false, "Unbekannte Aktion."
end

-- FarmerService.lua (ModuleScript, nur Server)
-- Logik für den Auto-Melker-Bauern (Werte: CowData.Farmer), nur mit Daten – deshalb gut testbar.
-- Den Bauern selbst (Modell, Laufen, Melken) steuert FarmerManager.server.lua.
--
--   data.Farmer = { Owned = true/false, Paused = true/false, Liters = gesamt gemolken, Milked = Anzahl Kühe }
--
-- Wege: Der Bauer läuft nicht quer durch die Kühe, sondern auf den "Gassen" zwischen den Feldern
-- (senkrecht zwischen den Spalten, waagrecht zwischen den Reihen). Alle Punkte sind lokale
-- Plot-Koordinaten (x, z; y = 0), wie bei CowData.GetGridCellLocal.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CowData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CowData"))

local FarmerService = {}

local Map = CowData.Map
local Settings = CowData.Farmer
local EPS = 0.01

------------------------------------------------------------------------
-- Daten
------------------------------------------------------------------------
function FarmerService.Ensure(data)
	if type(data.Farmer) ~= "table" then
		data.Farmer = {}
	end
	local farmer = data.Farmer
	farmer.Owned = farmer.Owned == true
	farmer.Paused = farmer.Paused == true
	if type(farmer.Liters) ~= "number" or farmer.Liters ~= farmer.Liters or farmer.Liters < 0 then
		farmer.Liters = 0
	end
	if type(farmer.Milked) ~= "number" or farmer.Milked ~= farmer.Milked or farmer.Milked < 0 then
		farmer.Milked = 0
	end
	return farmer
end

-- Hat der Spieler einen Bauern? (gekauft oder über den Gamepass)
function FarmerService.IsHired(data, hasPass)
	return hasPass == true or (type(data.Farmer) == "table" and data.Farmer.Owned == true)
end

-- Arbeitet er gerade? (eingestellt und nicht in Pause)
function FarmerService.IsWorking(data, hasPass)
	return FarmerService.IsHired(data, hasPass) and not (type(data.Farmer) == "table" and data.Farmer.Paused == true)
end

function FarmerService.CanHire(data, hasPass)
	if FarmerService.IsHired(data, hasPass) then
		return false, Settings.Name .. " arbeitet schon für dich."
	end
	if (data.Coins or 0) < Settings.Price then
		return false, ("Zu wenig Coins (%s nötig)."):format(CowData.FormatNumber(Settings.Price))
	end
	return true
end

-- Milch für eine Kuh: ein voller Eimer (Kälber geben weniger), ohne Mutationen
function FarmerService.GetMilk(cow, now)
	local liters = CowData.Config.PullsPerMilking * CowData.GetMilkPerPull(cow, now) * Settings.MilkShare
	return math.max(0, math.floor(liters + 0.5))
end

------------------------------------------------------------------------
-- Orte
------------------------------------------------------------------------
function FarmerService.GetHome()
	return Vector3.new(Settings.HomeX, 0, Settings.HomeZ)
end

-- Ungefähre Lage des Schemels neben der Kuh auf Feld "cell" (der echte Schemel kann etwas abweichen)
function FarmerService.GetSeatLocal(cell)
	local home = CowData.GetGridCellLocal(cell).Position + Vector3.new(Map.CowOffsetX or 0, 0, 0)
	return Vector3.new(home.X + Settings.SeatOffsetX, 0, home.Z + Settings.SeatOffsetZ)
end

-- Gassen: x-Werte der senkrechten, z-Werte der waagrechten Gassen
function FarmerService.GetLanes()
	local xs, zs = {}, {}
	local x0 = -(Map.GridColumns / 2) * Map.GridCellX
	for i = 0, Map.GridColumns do
		table.insert(xs, x0 + i * Map.GridCellX)
	end
	local z0 = Map.GridFirstRowZ - Map.GridCellZ / 2
	for j = 0, Map.GridRows do
		table.insert(zs, z0 + j * Map.GridCellZ)
	end
	return xs, zs
end

local laneXs, laneZs = FarmerService.GetLanes()

local function onList(value, list)
	for _, v in ipairs(list) do
		if math.abs(v - value) < EPS then
			return true
		end
	end
	return false
end

local function nearest(value, list)
	local best, bestDistance = list[1], math.huge
	for _, v in ipairs(list) do
		local d = math.abs(v - value)
		if d < bestDistance - EPS then
			best, bestDistance = v, d
		end
	end
	return best
end

-- Waagrechte Gasse für den Wechsel von z1 nach z2: kürzester Umweg, bei Gleichstand nah bei z1
local function crossLane(z1, z2)
	local best, bestCost, bestNear = laneZs[1], math.huge, math.huge
	for _, z in ipairs(laneZs) do
		local cost = math.abs(z1 - z) + math.abs(z - z2)
		local near = math.abs(z1 - z)
		if cost < bestCost - EPS or (math.abs(cost - bestCost) <= EPS and near < bestNear) then
			best, bestCost, bestNear = z, cost, near
		end
	end
	return best
end

function FarmerService.PathLength(points)
	local length = 0
	for i = 2, #points do
		length += (points[i] - points[i - 1]).Magnitude
	end
	return length
end

-- doppelte Punkte und Punkte mitten auf einer Geraden weglassen
local function simplify(points)
	local out = {}
	for _, p in ipairs(points) do
		local flat = Vector3.new(p.X, 0, p.Z)
		if #out == 0 or (flat - out[#out]).Magnitude > EPS then
			table.insert(out, flat)
		end
	end
	local i = 2
	while i < #out do
		local a, b, c = out[i - 1], out[i], out[i + 1]
		local ab, bc = b - a, c - b
		if ab:Cross(bc).Magnitude < EPS and ab:Dot(bc) > 0 then
			table.remove(out, i)
		else
			i += 1
		end
	end
	return out
end

-- Weg von "from" nach "to" über die Gassen (beide lokale Punkte). Liste mit Start und Ziel.
function FarmerService.FindPath(from, to)
	from = Vector3.new(from.X, 0, from.Z)
	to = Vector3.new(to.X, 0, to.Z)
	if (to - from).Magnitude < EPS then
		return { from }
	end
	-- auf eine senkrechte Gasse treten (vom Schemel aus nach links, vom Warteplatz steht man schon drauf)
	local function entry(p)
		if onList(p.X, laneXs) then
			return p
		end
		return Vector3.new(nearest(p.X, laneXs), 0, p.Z)
	end
	local a, b = entry(from), entry(to)
	local generic = { from, a }
	if math.abs(a.X - b.X) > EPS then
		local z = crossLane(a.Z, b.Z)
		table.insert(generic, Vector3.new(a.X, 0, z))
		table.insert(generic, Vector3.new(b.X, 0, z))
	end
	table.insert(generic, b)
	table.insert(generic, to)
	generic = simplify(generic)
	-- mitten auf einer waagrechten Gasse stehen geblieben (Ziel geändert): gleich auf ihr weiter?
	if onList(from.Z, laneZs) and not onList(from.X, laneXs) then
		local direct = simplify({ from, Vector3.new(b.X, 0, from.Z), b, to })
		if FarmerService.PathLength(direct) < FarmerService.PathLength(generic) - EPS then
			return direct
		end
	end
	return generic
end

-- Nächste Kuh: die mit dem kürzesten Weg unter allen, die auf der Farm stehen, bereit sind und nicht
-- gerade anders gemolken werden.
--   isBusy(cowId) -> true, wenn die Kuh gerade nicht geht (z.B. der Spieler melkt sie)
--   seatOf(cow)   -> lokale Lage des Schemels (nil = Kuh steht noch nicht da)
-- Gibt cow, path, length zurück (oder nil).
function FarmerService.ChooseCow(cows, from, now, isBusy, seatOf)
	local bestCow, bestPath, bestLength = nil, nil, math.huge
	for _, cow in pairs(cows) do
		local ready = cow.Slot ~= nil and (cow.MilkReadyAt or 0) <= now
		if ready and not (isBusy and isBusy(cow.Id)) then
			local seat
			if seatOf then
				seat = seatOf(cow)
			else
				seat = FarmerService.GetSeatLocal(cow.Slot)
			end
			if seat then
				local path = FarmerService.FindPath(from, seat)
				local length = FarmerService.PathLength(path)
				local better = length < bestLength - EPS
					or (math.abs(length - bestLength) <= EPS and bestCow and cow.Slot < bestCow.Slot)
				if better then
					bestCow, bestPath, bestLength = cow, path, length
				end
			end
		end
	end
	return bestCow, bestPath, bestCow and bestLength or nil
end

-- Wann ist die nächste Kuh bereit? (Sekunden ab now, nil = keine Kuh auf der Farm)
function FarmerService.GetNextReadyIn(cows, now)
	local soonest = nil
	for _, cow in pairs(cows) do
		if cow.Slot then
			local wait = math.max(0, (cow.MilkReadyAt or 0) - now)
			if not soonest or wait < soonest then
				soonest = wait
			end
		end
	end
	return soonest
end

return FarmerService

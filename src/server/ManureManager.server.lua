-- ManureManager.server.lua
-- Cow Farm 2.0, Schritt 1: Mist + Biogas auf jeder Farm (Regeln: ManureService, Werte: CowData.Manure).
-- Schnittstelle zum Client (ManureClient, HUD): ARBEIT.md "Schritt 1: Mist + Biogas".
--   * Fladen fallen: jede ausgewachsene Kuh alle DropInterval Sekunden einen, höchstens MaxPerCow
--     neben ihr; 1 % golden. Sie liegen im Ordner "Manure" im Plot (Tag "Manure",
--     Attribute Amount, Golden, OwnerUserId, Cell = Feld auf der Weide).
--   * Kuh dreckig: Attribut "Dirty" am Kuh-Modell = Fladen neben ihr (CowManager zieht beim Melken ab)
--   * Einsammeln: alle 0,2 s Abstand Figur <-> Fladen (MagnetRadius), Mist in die Schubkarre,
--     Remotes.ManureCollected(amount, golden, position, combo, bonus) für den Effekt
--   * Mist-Kombo: Fladen schnell hintereinander (ComboTime); jeder ComboStep-te gibt ComboBonus extra
--   * Goldregen: GoldRainManager legt Fladen ohne Cell in denselben Ordner (machen keine Kuh dreckig)
--   * Abladen: ProximityPrompt an "DepositPoint" der Biogasanlage (baut FarmBuilder), Schubkarre -> Tank
--   * Anlage: jede Sekunde ProcessRate Mist aus dem Tank -> Strom (Attribut Power am Spieler);
--     Attribute an der Anlage: Tank, TankMax, Rate (Mist pro Sekunde), TurboLevel (Anzeige: BiogasClient)
-- Die Fladen werden nicht gespeichert (nach dem Beitreten fallen neue); Strom, Schubkarre und Tank schon.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CowData = require(Shared:WaitForChild("CowData"))
local BiogasModelBuilder = require(Shared:WaitForChild("BiogasModelBuilder"))
local DataService = require(script.Parent:WaitForChild("DataService"))
local ManureService = require(script.Parent:WaitForChild("ManureService"))
local UpgradeService = require(script.Parent:WaitForChild("UpgradeService"))

local Settings = CowData.Manure
local ManureCollected = DataService.GetRemote("ManureCollected", "RemoteEvent")

local rng = Random.new()
-- [Player] = { Plot, Folder, Plant, PlantLevel, NextDrop = { [CowId] = Zeit }, Combo, LastPile,
--              LastFullNote, LastPrompt, LastWarn }
local states = {}

------------------------------------------------------------------------
-- Hilfen
------------------------------------------------------------------------
-- Plot des Spielers (baut CowManager beim Beitreten), wartet höchstens "timeout" Sekunden
local function findPlot(player, timeout)
	local plots = workspace:WaitForChild("CowFarmLayout"):WaitForChild("Plots")
	local deadline = os.clock() + (timeout or 30)
	while player.Parent and os.clock() < deadline do
		for _, plot in ipairs(plots:GetChildren()) do
			if plot:GetAttribute("OwnerUserId") == player.UserId then
				return plot
			end
		end
		task.wait(0.25)
	end
	return nil
end

-- Attribute für Client und HUD (setzt nur der Server). Nach einem Hof-Upgrade ändern sich auch
-- CartCapacity, MagnetRadius und TankMax: deshalb gleicht die 1-Sekunden-Schleife alles ab.
local function syncPlayer(player, data)
	player:SetAttribute("Power", data.Power)
	player:SetAttribute("CartManure", data.CartManure)
	player:SetAttribute("CartCapacity", ManureService.GetCartCapacity(data))
	player:SetAttribute("MagnetRadius", ManureService.GetMagnetRadius(data))
end

local function syncPlant(state, data)
	local plant = state.Plant
	if not (plant and plant.Parent) then
		return
	end
	local level = UpgradeService.GetLevel(data, "Turbo")
	plant:SetAttribute("Tank", data.BiogasTank)
	plant:SetAttribute("TankMax", ManureService.GetTankMax(data))
	plant:SetAttribute("Rate", ManureService.GetProcessRate(data))
	plant:SetAttribute("TurboLevel", level)
	if state.PlantLevel ~= level then
		state.PlantLevel = level
		if BiogasModelBuilder.ApplyLevel then
			BiogasModelBuilder.ApplyLevel(plant, level) -- Ausbau sichtbar machen
		end
	end
end

-- Alle Kuh-Modelle (Tag "Cow") im Plot: [CowId] = Modell. Aufbau: Cows/<CowId>/<Kuh-Modell>;
-- nur diese zwei Ebenen ansehen, die vielen Einzelteile der Kühe wären zu langsam.
local function getCowModels(plot)
	local result = {}
	local cows = plot:FindFirstChild("Cows")
	if cows then
		for _, spot in ipairs(cows:GetChildren()) do
			for _, item in ipairs(spot:GetChildren()) do
				local cowId = item:GetAttribute("CowId")
				if cowId and CollectionService:HasTag(item, "Cow") then
					result[cowId] = item
				end
			end
		end
	end
	return result
end

-- Wie viele Fladen liegen auf jedem Feld der Weide? [Feld] = Anzahl. Gezählt wird pro Feld, nicht pro Kuh:
-- wird die Kuh umgestellt oder verkauft, bleibt der Mist dort liegen und macht die nächste Kuh dreckig.
local function countPiles(folder)
	local counts = {}
	for _, pile in ipairs(folder:GetChildren()) do
		local cell = pile:GetAttribute("Cell")
		if cell then
			counts[cell] = (counts[cell] or 0) + 1
		end
	end
	return counts
end

-- "Dirty" an jeder Kuh = Fladen neben ihr (nur setzen, wenn es sich ändert)
local function updateDirt(state, data)
	local counts = countPiles(state.Folder)
	for cowId, model in pairs(getCowModels(state.Plot)) do
		local cow = data.Cows[cowId]
		local dirty = math.min(cow and counts[cow.Slot or 0] or 0, Settings.MaxPerCow)
		if model:GetAttribute("Dirty") ~= dirty then
			model:SetAttribute("Dirty", dirty)
		end
	end
end

------------------------------------------------------------------------
-- Fladen fallen lassen
------------------------------------------------------------------------
local function dropPile(player, state, cowModel, cow)
	local home = cowModel:GetAttribute("HomeCFrame")
	if typeof(home) ~= "CFrame" then
		return
	end
	local angle = rng:NextNumber(0, math.pi * 2)
	local distance = rng:NextNumber(1.5, Settings.DropDistance)
	local position = home.Position + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
	local golden = ManureService.RollGolden(rng)

	local pile = BiogasModelBuilder.BuildManure(CFrame.new(position), golden)
	pile:SetAttribute("Amount", ManureService.GetPileAmount(cow.Rarity, golden, cow))
	pile:SetAttribute("Golden", golden)
	pile:SetAttribute("OwnerUserId", player.UserId)
	pile:SetAttribute("Cell", cow.Slot)
	CollectionService:AddTag(pile, "Manure")
	pile.Parent = state.Folder
	if golden then
		DataService.Notify(player, ("✨ %s hat einen goldenen Fladen gemacht!"):format(cow.Name), "rare")
	end
end

local function dropTick(player, state, now)
	local data = DataService.Get(player)
	if not data then
		return
	end
	local counts = countPiles(state.Folder)
	local models = getCowModels(state.Plot)
	for cowId, model in pairs(models) do
		local cow = data.Cows[cowId]
		if cow and cow.Slot and ManureService.CanDrop(cow, counts[cow.Slot] or 0, now) then
			local nextDrop = state.NextDrop[cowId]
			if not nextDrop then
				-- neue Kuh (oder frisch beigetreten): nicht alle Kühe gleichzeitig
				state.NextDrop[cowId] = now + Settings.DropInterval * rng:NextNumber(0.3, 1)
			elseif now >= nextDrop then
				state.NextDrop[cowId] = now + Settings.DropInterval
				dropPile(player, state, model, cow)
			end
		else
			-- volle Kuh / Kalb: Uhr startet neu, sobald wieder Platz ist
			state.NextDrop[cowId] = nil
		end
	end
	-- Uhren von Kühen aufräumen, die nicht mehr auf der Weide stehen (verkauft, aufgehoben)
	for cowId in pairs(state.NextDrop) do
		if not models[cowId] then
			state.NextDrop[cowId] = nil
		end
	end
	updateDirt(state, data)
end

------------------------------------------------------------------------
-- Einsammeln (Abstand Figur <-> Fladen)
------------------------------------------------------------------------
local function collectTick(player, state)
	local data = DataService.Get(player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not data or not root or not humanoid or humanoid.Health <= 0 then
		return
	end
	local radius = ManureService.GetMagnetRadius(data)
	local radiusSquared = radius * radius
	local here = root.Position
	local hereX, hereZ = here.X, here.Z
	local changed = false
	for _, pile in ipairs(state.Folder:GetChildren()) do
		local part = pile.PrimaryPart
		local position = part and part.Position
		if position and (position.X - hereX) ^ 2 + (position.Z - hereZ) ^ 2 <= radiusSquared then
			if ManureService.IsCartFull(data) then
				if not state.LastFullNote or os.clock() - state.LastFullNote > 20 then
					state.LastFullNote = os.clock()
					DataService.Notify(player, "🛒 Schubkarre voll! Bring den Mist zur Biogasanlage.", "error")
				end
				break
			end
			local amount = pile:GetAttribute("Amount") or 0
			local golden = pile:GetAttribute("Golden") == true
			local taken = ManureService.AddToCart(data, amount)
			if taken > 0 then
				changed = true
				local combo, bonus = 0, 0
				if taken >= amount then
					-- nur ganze Fladen zählen für die Kombo; der Bonus passt nie über den Rand
					local clock = os.clock()
					local pause = state.LastPile and clock - state.LastPile
					local extra
					combo, extra = ManureService.NextCombo(state.Combo or 0, pause)
					state.Combo = combo
					state.LastPile = clock
					bonus = ManureService.AddToCart(data, extra)
				end
				ManureCollected:FireClient(player, taken, golden, position, combo, bonus)
				if taken >= amount then
					pile:Destroy()
				else
					-- passte nicht ganz hinein: der Rest bleibt liegen
					pile:SetAttribute("Amount", amount - taken)
				end
			end
		end
	end
	if changed then
		syncPlayer(player, data)
		updateDirt(state, data)
	end
end

------------------------------------------------------------------------
-- Biogasanlage: Abladen + Strom
------------------------------------------------------------------------
local function onDeposit(player, state)
	if os.clock() - (state.LastPrompt or 0) < 0.3 then
		return
	end
	state.LastPrompt = os.clock()
	local data = DataService.Get(player)
	if not data then
		return
	end
	local moved, reason = ManureService.Deposit(data)
	if moved > 0 then
		state.LastFullNote = nil
		syncPlayer(player, data)
		syncPlant(state, data)
		local text = ("⚡ %s Mist in die Biogasanlage gekippt!"):format(CowData.FormatNumber(moved))
		DataService.Notify(player, text, "success")
	elseif reason == "empty" then
		DataService.Notify(player, "Deine Schubkarre ist leer – sammle zuerst Kuhfladen auf der Weide.", "info")
	elseif reason == "full" then
		DataService.Notify(player, "Die Biogasanlage ist voll – warte, bis sie Mist zu Strom gemacht hat.", "info")
	end
end

local function setupPlant(player, state)
	local plant = state.Plot:FindFirstChild("BiogasPlant", true)
	if not plant then
		warn("[ManureManager] Keine Biogasanlage auf der Farm von", player.Name)
		return
	end
	state.Plant = plant
	local deposit = plant:FindFirstChild("DepositPoint")
	if deposit then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "DepositPrompt"
		prompt.ActionText = "Abladen"
		prompt.ObjectText = "Biogasanlage"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Parent = deposit
		prompt.Triggered:Connect(function(who)
			if who == player then
				onDeposit(player, state)
			else
				DataService.Notify(who, "Das ist nicht deine Biogasanlage!", "error")
			end
		end)
	end
end

------------------------------------------------------------------------
-- Spieler
------------------------------------------------------------------------
local function onPlayerAdded(player)
	local data = DataService.WaitForData(player)
	if not data then
		return
	end
	ManureService.Ensure(data)
	syncPlayer(player, data)

	local plot = findPlot(player)
	if not plot or not player.Parent then
		return
	end
	local folder = plot:FindFirstChild("Manure") or Instance.new("Folder")
	folder.Name = "Manure"
	folder.Parent = plot

	local state = { Plot = plot, Folder = folder, NextDrop = {} }
	states[player] = state
	setupPlant(player, state)
	syncPlant(state, data)
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
Players.PlayerRemoving:Connect(function(player)
	states[player] = nil -- den Plot samt Fladen räumt CowManager weg
end)

-- Plot weg (Spieler raus) oder neu gebaut? Dann diesen Zustand vergessen
local function isAlive(player, state)
	return state.Plot.Parent ~= nil and state.Folder.Parent ~= nil and player.Parent ~= nil
end

-- Ein Fehler bei einem Spieler darf die Schleife nicht für alle anhalten (Meldung höchstens alle 30 s)
local function runSafe(state, callback, ...)
	local ok, err = pcall(callback, ...)
	if not ok and (not state.LastWarn or os.clock() - state.LastWarn > 30) then
		state.LastWarn = os.clock()
		warn("[ManureManager] Fehler:", err)
	end
end

-- Anlage: eine Sekunde Strom machen und alle Werte abgleichen (gleiche Werte schickt Roblox nicht neu)
local function plantTick(player, state)
	local data = DataService.Get(player)
	if data then
		ManureService.Process(data)
		syncPlayer(player, data)
		syncPlant(state, data)
	end
end

-- Einsammeln: schnell (alle 0,2 s)
task.spawn(function()
	while true do
		task.wait(Settings.CollectInterval)
		for player, state in pairs(states) do
			if isAlive(player, state) then
				runSafe(state, collectTick, player, state)
			end
		end
	end
end)

-- Fladen fallen lassen + Anlage: jede Sekunde
task.spawn(function()
	while true do
		task.wait(1)
		local now = os.time()
		for player, state in pairs(states) do
			if isAlive(player, state) then
				runSafe(state, dropTick, player, state, now)
				runSafe(state, plantTick, player, state)
			elseif not player.Parent then
				states[player] = nil -- Spieler ist beim Beitreten gleich wieder gegangen
			end
		end
	end
end)

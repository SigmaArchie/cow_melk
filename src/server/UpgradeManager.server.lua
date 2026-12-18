-- UpgradeManager.server.lua
-- Cow Farm 2.0, Schritt 2: Hof-Upgrades für Strom ⚡ (Regeln: UpgradeService, Werte: CowData.Upgrades).
--   * Remotes.GetUpgrades() -> Liste · Remotes.BuyUpgrade(id) -> ok, Meldung (Fenster: UpgradeClient)
--   * Attribute am Spieler nach Laden und Kauf: Power, CartCapacity, MagnetRadius, MilkCapacity
--     (TankMax an der Anlage gleicht ManureManager jede Sekunde ab)
--   * ProximityPrompt "Hof-Upgrades" (Taste F) am Häuschen der Biogasanlage öffnet das Fenster

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DataService = require(script.Parent:WaitForChild("DataService"))
local ManureService = require(script.Parent:WaitForChild("ManureService"))
local UpgradeService = require(script.Parent:WaitForChild("UpgradeService"))

local OpenShop = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("OpenShop")
local GetUpgrades = DataService.GetRemote("GetUpgrades", "RemoteFunction")
local BuyUpgrade = DataService.GetRemote("BuyUpgrade", "RemoteFunction")

local LIST_CACHE_TIME = 0.2 -- Sekunden: gleiche Anfragen bekommen so lange dieselbe Liste (Schutz gegen Spam)
local BUY_INTERVAL = 0.25 -- Sekunden zwischen zwei Käufen

local listCache = {} -- [Player] = { Time, List }
local lastBuy = {} -- [Player] = Zeit

-- Alles, was von den Upgrades abhängt, als Attribute für Client und HUD
local function syncUpgrades(player, data)
	player:SetAttribute("Power", data.Power)
	player:SetAttribute("CartCapacity", ManureService.GetCartCapacity(data))
	player:SetAttribute("MagnetRadius", ManureService.GetMagnetRadius(data))
	player:SetAttribute("MilkCapacity", UpgradeService.GetValue(data, "MilkCan"))
end

------------------------------------------------------------------------
-- Remotes
------------------------------------------------------------------------
GetUpgrades.OnServerInvoke = function(player)
	local data = DataService.Get(player)
	if not data then
		return {}
	end
	local now = os.clock()
	local entry = listCache[player]
	if entry and now - entry.Time < LIST_CACHE_TIME then
		return entry.List
	end
	UpgradeService.Ensure(data)
	local list = UpgradeService.GetList(data)
	listCache[player] = { Time = now, List = list }
	return list
end

BuyUpgrade.OnServerInvoke = function(player, id)
	if type(id) ~= "string" then
		return false, "Dieses Upgrade gibt es nicht."
	end
	local data = DataService.Get(player)
	if not data then
		return false, "Deine Farm wird noch geladen."
	end
	local now = os.clock()
	if lastBuy[player] and now - lastBuy[player] < BUY_INTERVAL then
		return false, "Nicht so schnell!"
	end
	lastBuy[player] = now

	local ok, message = UpgradeService.Buy(data, id)
	if ok then
		listCache[player] = nil
		syncUpgrades(player, data)
	end
	return ok, message
end

------------------------------------------------------------------------
-- Prompt an der Biogasanlage
------------------------------------------------------------------------
-- Plot des Spielers (baut CowManager beim Beitreten), wartet höchstens 30 Sekunden
local function findPlot(player)
	local plots = workspace:WaitForChild("CowFarmLayout"):WaitForChild("Plots")
	local deadline = os.clock() + 30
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

local function setupPrompt(player, plot)
	local plant = plot:FindFirstChild("BiogasPlant", true)
	local house = plant and plant:FindFirstChild("Biogas_Haus")
	if not house then
		warn("[UpgradeManager] Kein Häuschen an der Biogasanlage von", player.Name)
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "UpgradePrompt"
	prompt.ActionText = "Hof-Upgrades"
	prompt.ObjectText = "Biogasanlage"
	prompt.KeyboardKeyCode = Enum.KeyCode.F -- E ist "Abladen" am Trichter daneben
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(who)
		if who == player then
			OpenShop:FireClient(player, "Upgrades")
		else
			DataService.Notify(who, "Das ist nicht deine Biogasanlage!", "error")
		end
	end)
	prompt.Parent = house
end

------------------------------------------------------------------------
-- Spieler
------------------------------------------------------------------------
local function onPlayerAdded(player)
	local data = DataService.WaitForData(player)
	if not data then
		return
	end
	ManureService.Ensure(data) -- bringt auch die Upgrades und den Strom in Ordnung
	syncUpgrades(player, data)

	local plot = findPlot(player)
	if plot then
		setupPrompt(player, plot)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
Players.PlayerRemoving:Connect(function(player)
	listCache[player] = nil
	lastBuy[player] = nil
end)

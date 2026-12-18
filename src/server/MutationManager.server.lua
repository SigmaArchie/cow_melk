-- MutationManager.server.lua
-- Cow Farm 2.0, Schritt 2: Mutations-Maschine auf jeder Farm (Regeln: MutationService,
-- Werte: CowData.MutationMachine, Fenster: UpgradeClient). Schnittstelle: ARBEIT.md "Schritt 2".
--   * ProximityPrompt "Mutation" an "InteractPoint" der Maschine (baut FarmBuilder) -> OpenShop("Mutation")
--   * GetMutationInfo() -> Chancen, Pech-Schutz und ausgewachsene Kühe
--   * RollMutation(cowId) -> ok, Ergebnis | Meldung (der Server würfelt und zieht den Strom ab)
--   * ConfirmMutation(cowId, keepNew) -> ok, Meldung (nur nach einem Ergebnis mit NeedsChoice)
-- Offene Entscheidungen merkt sich nur der Server; neues Drehen oder Verlassen = die alte Mutation bleibt.
-- Das Aussehen der Kuh (cow.Mutation) macht CowManager, aber erst ab cow.MutationShowAt (Zeit).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CowData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CowData"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local DataService = require(script.Parent:WaitForChild("DataService"))
local MutationService = require(script.Parent:WaitForChild("MutationService"))

local GetMutationInfo = DataService.GetRemote("GetMutationInfo", "RemoteFunction")
local RollMutation = DataService.GetRemote("RollMutation", "RemoteFunction")
local ConfirmMutation = DataService.GetRemote("ConfirmMutation", "RemoteFunction")

-- Sekunden zwischen zwei Anfragen eines Spielers
local INFO_INTERVAL = 0.25
local ROLL_INTERVAL = 1
local CONFIRM_INTERVAL = 0.3
local PROMPT_INTERVAL = 0.5

local ANNOUNCE_RANK = 4 -- ab diesem Rank erfährt es der ganze Server ...
-- ... aber erst, wenn die Walze im Fenster steht: spinAnimation in UpgradeClient wartet 22-mal
-- (0,04 s, jedes Mal 12 % länger) = 3,7 s, dazu Bildraten-Rundung und Ping
local ANNOUNCE_DELAY = 4.5

local rng = Random.new()
-- [Player] = { Last = { [Anfrage] = Zeit }, Info = letzte Antwort von GetMutationInfo,
--              Pending = { CowId, Mutation } oder nil }
local states = {}

------------------------------------------------------------------------
-- Hilfen
------------------------------------------------------------------------
-- false, wenn dieselbe Anfrage gerade erst kam
local function allow(state, key, interval)
	local now = os.clock()
	if now - (state.Last[key] or -math.huge) < interval then
		return false
	end
	state.Last[key] = now
	return true
end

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

-- Kuh des Spielers oder nil (cowId kommt vom Client und kann alles sein)
local function getOwnCow(data, cowId)
	if type(cowId) ~= "string" then
		return nil
	end
	return data.Cows[cowId]
end

local function announce(player, mutation)
	local info = CowData.MachineMutations[mutation]
	if info.Rank < ANNOUNCE_RANK then
		return
	end
	task.delay(ANNOUNCE_DELAY, function()
		if player.Parent then
			DataService.NotifyAll(
				("🧬 %s hat an der Mutations-Maschine „%s“ gezogen (%s)!"):format(
					player.DisplayName,
					info.Name,
					info.Effect
				),
				"rare"
			)
		end
	end)
end

------------------------------------------------------------------------
-- Anfragen vom Fenster
------------------------------------------------------------------------
GetMutationInfo.OnServerInvoke = function(player)
	local data = DataService.WaitForData(player, 10)
	local state = states[player]
	if not data or not state then
		return nil
	end
	-- Zu schnell hintereinander: letzte Antwort nochmal (bei nil würde das Fenster Beispieldaten zeigen)
	if allow(state, "Info", INFO_INTERVAL) or not state.Info then
		MutationService.Ensure(data)
		state.Info = MutationService.GetInfo(data)
	end
	return state.Info
end

RollMutation.OnServerInvoke = function(player, cowId)
	local data, state = DataService.Get(player), states[player]
	if not data or not state then
		return false, "Deine Daten laden noch – versuch es gleich nochmal."
	end
	if not allow(state, "Roll", ROLL_INTERVAL) then
		return false, "Nicht so schnell – die Maschine dreht sich noch!"
	end
	local cow = getOwnCow(data, cowId)
	if not cow then
		return false, "Diese Kuh gehört dir nicht (mehr)."
	end

	MutationService.Ensure(data)
	local ok, result = MutationService.Roll(data, cow, rng)
	if not ok then
		return false, result
	end
	player:SetAttribute("Power", data.Power)
	state.Info = nil
	state.Pending = result.NeedsChoice and { CowId = cowId, Mutation = result.Mutation } or nil
	if cow.Mutation ~= result.Previous then
		cow.MutationShowAt = os.time() + math.ceil(ANNOUNCE_DELAY) -- so lange sieht die Kuh noch alt aus
		DataService.FireInventoryChanged(player)
	end
	if result.Mutation then
		announce(player, result.Mutation)
	end
	return true, result
end

ConfirmMutation.OnServerInvoke = function(player, cowId, keepNew)
	local data, state = DataService.Get(player), states[player]
	if not data or not state then
		return false, "Deine Daten laden noch – versuch es gleich nochmal."
	end
	if not allow(state, "Confirm", CONFIRM_INTERVAL) then
		return false, "Nicht so schnell!"
	end
	local pending = state.Pending
	if type(cowId) ~= "string" or not pending or pending.CowId ~= cowId then
		return false, "Für diese Kuh gibt es gerade nichts zu entscheiden."
	end
	state.Pending = nil
	local cow = getOwnCow(data, cowId)
	if not cow then
		return false, "Diese Kuh gehört dir nicht (mehr)."
	end

	local previous = cow.Mutation
	local ok, message = MutationService.Confirm(cow, pending.Mutation, keepNew)
	state.Info = nil
	if cow.Mutation ~= previous then
		cow.MutationShowAt = nil -- die Walze steht schon
		DataService.FireInventoryChanged(player)
	end
	return ok, message
end

------------------------------------------------------------------------
-- Maschine auf dem Hof
------------------------------------------------------------------------
local function setupMachine(player, state, plot)
	local machine = plot:FindFirstChild("MutationMachine", true)
	local interact = machine and machine:FindFirstChild("InteractPoint")
	if not interact then
		warn("[MutationManager] Keine Mutations-Maschine auf der Farm von", player.Name)
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MutationPrompt"
	prompt.ActionText = "Mutation"
	prompt.ObjectText = "Mutations-Maschine"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = interact
	prompt.Triggered:Connect(function(who)
		if who ~= player then
			DataService.Notify(who, "Das ist nicht deine Mutations-Maschine!", "error")
		elseif allow(state, "Prompt", PROMPT_INTERVAL) then
			Remotes.OpenShop:FireClient(player, "Mutation")
		end
	end)
end

------------------------------------------------------------------------
-- Spieler
------------------------------------------------------------------------
local function onPlayerAdded(player)
	local state = { Last = {} }
	states[player] = state
	local data = DataService.WaitForData(player)
	if not data then
		return
	end
	MutationService.Ensure(data)
	local plot = findPlot(player)
	if plot and player.Parent then
		setupMachine(player, state, plot)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end
Players.PlayerRemoving:Connect(function(player)
	states[player] = nil -- offene Entscheidung verfällt, die Kuh behält ihre alte Mutation
end)

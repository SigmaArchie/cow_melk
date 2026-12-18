-- MutationService.lua (ModuleScript)
-- Cow Farm 2.0, Schritt 2: Regeln der Mutations-Maschine, nur Daten (ohne Remotes und Modelle).
-- Benutzt von MutationManager.server.lua. Werte: CowData.MachineMutations, CowData.MutationMachine.
-- Schnittstelle zum Fenster (UpgradeClient): ARBEIT.md "Schritt 2".
--
--   data.MutationPity = Nieten hintereinander (0 .. PityMax), cow.Mutation = Id aus MachineMutations oder nil
--
-- Eine Kuh hat höchstens EINE Maschinen-Mutation. Wird nichts schlechter (Milch UND Mist), kommt die
-- neue gleich drauf. Sonst entscheidet der Spieler (NeedsChoice), bis dahin behält die Kuh die alte:
-- z.B. Golden -> Dünger-Kuh gibt mehr Mist, aber weniger Milch.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CowData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CowData"))

local Settings = CowData.MutationMachine
local Mutations = CowData.MachineMutations

local MutationService = {}

-- Summe aller Chancen (der Rest bis 100 ist die Niete)
local totalChance = 0
for _, id in ipairs(CowData.MachineMutationOrder) do
	totalChance += Mutations[id].Chance
end

local function getTier(cow)
	local info = CowData.Rarities[cow.Rarity] or CowData.Rarities.Common
	return info.Tier
end

-- Nach dem Laden: kaputte oder alte Werte reparieren
function MutationService.Ensure(data)
	local pity = data.MutationPity
	if type(pity) ~= "number" or pity ~= pity then
		pity = 0
	end
	data.MutationPity = math.clamp(math.floor(pity), 0, Settings.PityMax)
	for _, cow in pairs(data.Cows) do
		if cow.Mutation ~= nil and not Mutations[cow.Mutation] then
			cow.Mutation = nil
		end
	end
end

-- Strom ⚡ für einmal Drehen mit dieser Kuh
function MutationService.GetCost(cow)
	local costs = Settings.CostByTier
	return costs[math.clamp(getTier(cow), 1, #costs)]
end

-- Alles für das Fenster (Antwort von GetMutationInfo). Kälber stehen nicht in der Liste.
function MutationService.GetInfo(data)
	local chances = {}
	for _, id in ipairs(CowData.MachineMutationOrder) do
		local info = Mutations[id]
		table.insert(chances, { Id = id, Name = info.Name, Chance = info.Chance, Effect = info.Effect })
	end

	local now = os.time()
	local grown = {}
	for _, cow in pairs(data.Cows) do
		if CowData.IsGrown(cow, now) then
			table.insert(grown, cow)
		end
	end
	-- wertvollste Art zuerst, dann nach Name; die Id macht die Reihenfolge eindeutig
	table.sort(grown, function(a, b)
		local tierA, tierB = getTier(a), getTier(b)
		if tierA ~= tierB then
			return tierA > tierB
		end
		if a.Name ~= b.Name then
			return a.Name < b.Name
		end
		return a.Id < b.Id
	end)

	local cows = {}
	for _, cow in ipairs(grown) do
		table.insert(cows, {
			Id = cow.Id,
			Name = cow.Name,
			Rarity = cow.Rarity,
			Mutation = cow.Mutation,
			Cost = MutationService.GetCost(cow),
		})
	end
	return { Chances = chances, Pity = data.MutationPity, PityMax = Settings.PityMax, Cows = cows }
end

-- Würfelt eine Mutation (nil = Niete). guaranteed = Pech-Schutz: ohne Niete, Gewichte wie die Chancen
local function pickMutation(rng, guaranteed)
	local roll = rng:NextNumber() * (guaranteed and totalChance or 100)
	local sum = 0
	for _, id in ipairs(CowData.MachineMutationOrder) do
		sum += Mutations[id].Chance
		if roll < sum then
			return id
		end
	end
	return guaranteed and CowData.MachineMutationOrder[1] or nil
end

-- Einmal drehen: zieht den Strom ab und würfelt. Rückgabe: false, Meldung oder
-- true, { Mutation = Id oder nil (Niete), Previous = alte Id oder nil, NeedsChoice = true/false }
function MutationService.Roll(data, cow, rng)
	if not CowData.IsGrown(cow, os.time()) then
		return false, "Kälber dürfen noch nicht in die Maschine – warte, bis die Kuh ausgewachsen ist."
	end
	local cost = MutationService.GetCost(cow)
	if data.Power < cost then
		return false, ("Dir fehlen noch %s ⚡ Strom."):format(CowData.FormatNumber(math.ceil(cost - data.Power)))
	end
	data.Power -= cost

	local previous = cow.Mutation
	local mutation = pickMutation(rng, data.MutationPity >= Settings.PityMax)
	if not mutation then
		data.MutationPity += 1
		return true, { Mutation = nil, Previous = previous, NeedsChoice = false }
	end
	data.MutationPity = 0

	local old, new = Mutations[previous or mutation], Mutations[mutation]
	local needsChoice = new.Milk < old.Milk or new.Manure < old.Manure
	if not needsChoice then
		cow.Mutation = mutation
	end
	return true, { Mutation = mutation, Previous = previous, NeedsChoice = needsChoice }
end

-- Antwort auf "Behalten oder ersetzen?". pendingId = gewürfelte Mutation, die noch wartet.
-- Ersetzt nur, wenn keepNew genau true ist. Rückgabe: ok, Meldung
function MutationService.Confirm(cow, pendingId, keepNew)
	if not Mutations[pendingId] then
		return false, "Diese Mutation gibt es nicht."
	end
	if keepNew == true then
		cow.Mutation = pendingId
	end
	return true
end

return MutationService

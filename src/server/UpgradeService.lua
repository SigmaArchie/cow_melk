-- UpgradeService.lua (ModuleScript, nur Server)
-- Cow Farm 2.0, Schritt 2: Regeln für die Hof-Upgrades, nur mit Daten – deshalb gut testbar.
-- Remotes und Attribute macht UpgradeManager.server.lua (Werte: CowData.Upgrades, Fenster: UpgradeClient).
--
--   data.Upgrades = { [Upgrade] = Stufe } (1 = von Anfang an; fehlt ein Eintrag: Stufe 1)
--
-- Andere Scripts fragen nur GetValue(data, "Cart" | "Magnet" | "Milking" | "MilkCan" | "Turbo").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CowData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CowData"))

local UpgradeService = {}

-- Ganze Stufe von 1 bis maxLevel; alles Kaputte (nil, Text, NaN, unendlich) ist Stufe 1
local function cleanLevel(value, maxLevel)
	if type(value) ~= "number" or value ~= value or math.abs(value) == math.huge then
		return 1
	end
	return math.clamp(math.floor(value), 1, maxLevel)
end

local function formatValue(info, level)
	return info.Format:format(CowData.FormatNumber(info.Levels[level].Value))
end

------------------------------------------------------------------------
-- Daten
------------------------------------------------------------------------
-- Bringt data.Upgrades in Ordnung. Unbekannte Einträge bleiben stehen (Upgrades aus späteren Schritten).
function UpgradeService.Ensure(data)
	if type(data.Upgrades) ~= "table" then
		data.Upgrades = {}
	end
	for id, info in pairs(CowData.Upgrades) do
		data.Upgrades[id] = cleanLevel(data.Upgrades[id], #info.Levels)
	end
	return data
end

function UpgradeService.GetLevel(data, id)
	local info = CowData.Upgrades[id]
	local levels = data and data.Upgrades
	if not info or type(levels) ~= "table" then
		return 1
	end
	return cleanLevel(levels[id], #info.Levels)
end

-- Wert der aktuellen Stufe, z.B. GetValue(data, "Cart") = Platz in der Schubkarre
function UpgradeService.GetValue(data, id)
	local info = CowData.Upgrades[id]
	if not info then
		return 0
	end
	return info.Levels[UpgradeService.GetLevel(data, id)].Value
end

------------------------------------------------------------------------
-- Liste und Kauf
------------------------------------------------------------------------
-- Liste für das Fenster HOF-UPGRADES (Aufbau: ARBEIT.md "Schritt 2", GetUpgrades)
function UpgradeService.GetList(data)
	local list = {}
	for _, id in ipairs(CowData.UpgradeOrder) do
		local info = CowData.Upgrades[id]
		local level = UpgradeService.GetLevel(data, id)
		local nextLevel = info.Levels[level + 1]
		table.insert(list, {
			Id = id,
			Name = info.Name,
			Description = info.Description,
			Level = level,
			MaxLevel = #info.Levels,
			Cost = nextLevel and nextLevel.Cost or nil,
			Now = formatValue(info, level),
			Next = nextLevel and formatValue(info, level + 1) or nil,
		})
	end
	return list
end

-- Kauft die nächste Stufe für Strom. Gibt (ok, Meldung) zurück.
function UpgradeService.Buy(data, id)
	local info = type(id) == "string" and CowData.Upgrades[id]
	if not info then
		return false, "Dieses Upgrade gibt es nicht."
	end
	UpgradeService.Ensure(data)
	local level = data.Upgrades[id]
	local nextLevel = info.Levels[level + 1]
	if not nextLevel then
		return false, ("%s ist schon fertig ausgebaut."):format(info.Name)
	end
	local power = data.Power
	if type(power) ~= "number" or power ~= power then
		power = 0
	end
	if power < nextLevel.Cost then
		local missing = CowData.FormatNumber(math.ceil(nextLevel.Cost - power))
		return false, ("Dir fehlen noch %s ⚡ – bring Mist zur Biogasanlage!"):format(missing)
	end
	data.Power = power - nextLevel.Cost
	data.Upgrades[id] = level + 1
	return true, ("%s verbessert: jetzt %s!"):format(info.Name, formatValue(info, level + 1))
end

return UpgradeService

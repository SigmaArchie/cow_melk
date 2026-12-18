-- ManureService.lua (ModuleScript, nur Server)
-- Cow Farm 2.0, Schritt 1: Regeln für Mist und Biogas, nur mit Daten – deshalb gut testbar.
-- Fladen, Einsammeln, Anlage und Attribute steuert ManureManager.server.lua (Werte: CowData.Manure).
--
--   data.Power      = Strom ⚡ (ganze Zahl)
--   data.CartManure = Mist in der Schubkarre
--   data.BiogasTank = Mist in der Biogasanlage, der noch zu Strom wird
--
-- Schubkarre, Magnet und Tempo kommen aus den Hof-Upgrades (UpgradeService), der Tank wächst mit der
-- Schubkarre mit.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CowData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CowData"))
local UpgradeService = require(script.Parent:WaitForChild("UpgradeService"))

local ManureService = {}

local Settings = CowData.Manure

-- Zahl >= 0 und keine NaN, sonst 0 (alte oder kaputte Speicherstände)
local function cleanNumber(value)
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return math.floor(value)
end

------------------------------------------------------------------------
-- Daten
------------------------------------------------------------------------
function ManureService.Ensure(data)
	UpgradeService.Ensure(data) -- zuerst: davon hängt ab, wie viel in Schubkarre und Tank passt
	data.Power = cleanNumber(data.Power)
	data.CartManure = math.min(cleanNumber(data.CartManure), ManureService.GetCartCapacity(data))
	data.BiogasTank = math.min(cleanNumber(data.BiogasTank), ManureService.GetTankMax(data))
	return data
end

function ManureService.GetCartCapacity(data)
	return UpgradeService.GetValue(data, "Cart")
end

function ManureService.GetMagnetRadius(data)
	return UpgradeService.GetValue(data, "Magnet")
end

-- Vier volle Schubkarren passen immer hinein
function ManureService.GetTankMax(data)
	return math.max(Settings.TankMax, 4 * ManureService.GetCartCapacity(data))
end

function ManureService.GetProcessRate(data)
	return UpgradeService.GetValue(data, "Turbo")
end

------------------------------------------------------------------------
-- Fladen
------------------------------------------------------------------------
-- Mist in einem Fladen dieser Kuh-Art (golden = 25-fach; cow optional: Faktor der Maschinen-Mutation)
function ManureService.GetPileAmount(rarity, golden, cow)
	local info = CowData.Rarities[rarity] or CowData.Rarities.Common
	local amounts = Settings.AmountByTier
	local amount = amounts[math.clamp(info.Tier or 1, 1, #amounts)]
	if golden then
		amount *= Settings.GoldenMultiplier
	end
	return math.floor(amount * CowData.GetMachineManureFactor(cow))
end

function ManureService.RollGolden(rng)
	return rng:NextNumber() < Settings.GoldenChance
end

-- Darf diese Kuh jetzt einen Fladen fallen lassen? (nur ausgewachsen, höchstens MaxPerCow liegen)
function ManureService.CanDrop(cow, pilesNow, now)
	return cow ~= nil and CowData.IsGrown(cow, now) and pilesNow < Settings.MaxPerCow
end

-- Milch-Faktor für eine Kuh mit "dirty" Fladen daneben: 1 = sauber, 0,7 = drei Fladen
function ManureService.GetDirtMultiplier(dirty)
	if type(dirty) ~= "number" or dirty ~= dirty or dirty <= 0 then
		return 1
	end
	return 1 - math.min(math.floor(dirty) * Settings.DirtPerPile, Settings.MaxDirt)
end

------------------------------------------------------------------------
-- Schubkarre und Anlage
------------------------------------------------------------------------
-- Legt bis zu "amount" Mist in die Schubkarre. Gibt zurück, wie viel wirklich hineinpasste.
function ManureService.AddToCart(data, amount)
	local space = ManureService.GetCartCapacity(data) - data.CartManure
	local taken = math.clamp(math.floor(amount), 0, math.max(space, 0))
	data.CartManure += taken
	return taken
end

-- Mist-Kombo: noch ein Fladen eingesammelt, "pause" Sekunden nach dem letzten (nil = der erste).
-- Gibt (neue Kombo, Extra-Mist) zurück; Extra-Mist gibt es für jeden ComboStep-ten Fladen.
function ManureService.NextCombo(combo, pause)
	if not pause or pause > Settings.ComboTime then
		combo = 0
	end
	combo += 1
	return combo, combo % Settings.ComboStep == 0 and Settings.ComboBonus or 0
end

function ManureService.IsCartFull(data)
	return data.CartManure >= ManureService.GetCartCapacity(data)
end

-- Schubkarre in die Anlage kippen (so viel in den Tank passt). Gibt (abgeladen, Grund) zurück;
-- Grund ist "empty" (Schubkarre leer) oder "full" (Tank voll), wenn nichts abgeladen wurde.
function ManureService.Deposit(data)
	if data.CartManure <= 0 then
		return 0, "empty"
	end
	local space = ManureService.GetTankMax(data) - data.BiogasTank
	if space <= 0 then
		return 0, "full"
	end
	local moved = math.min(data.CartManure, space)
	data.CartManure -= moved
	data.BiogasTank += moved
	return moved, nil
end

-- Eine Sekunde Anlage: verarbeitet Mist aus dem Tank zu Strom. Gibt den neuen Strom zurück (0 = nichts).
function ManureService.Process(data)
	local used = math.min(data.BiogasTank, ManureService.GetProcessRate(data))
	if used <= 0 then
		return 0
	end
	local power = used * Settings.PowerPerManure
	data.BiogasTank -= used
	data.Power += power
	return power
end

return ManureService

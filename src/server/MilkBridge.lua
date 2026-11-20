-- MilkBridge.lua (ModuleScript, nur Server)
-- Schnittstelle zwischen CowManager (Kühe, Schemel, Eimer, Melken) und anderen Server-Skripten, die
-- Kühe melken wollen (FarmerManager: der Auto-Melker-Bauer). So muss niemand in CowManager herumbauen.
--
-- CowManager meldet beim Start seine Funktionen an (MilkBridge.Register):
--   GetSpot(player, cowId)          -> Platz der Kuh { Cow, Torso, Seat, Stool, Bucket, SetFill } oder nil
--   SetMilkingGear(spot, sichtbar)  -> Schemel und Eimer zeigen/verstecken
--   IsPlayerMilking(player, cowId)  -> melkt der Spieler diese Kuh gerade selbst?
--   RefreshLabels(player)           -> Status-Zeilen über den Kühen neu schreiben
--   RefreshHeld(player)             -> getragenen Eimer neu bauen (Auto-Melker-Eimer ist gewachsen)
--   ShowPopup(part, text, farbe)    -> kleine Schwebe-Schrift ("+20 L")
-- Andere Skripte holen sie mit MilkBridge.Get() (wartet, bis CowManager so weit ist).

local MilkBridge = {}

local api = nil
local waiting = {}

function MilkBridge.Register(functions)
	api = functions
	local list = waiting
	waiting = {}
	for _, thread in ipairs(list) do
		task.spawn(thread)
	end
end

function MilkBridge.Get()
	if not api then
		table.insert(waiting, coroutine.running())
		coroutine.yield()
	end
	return api
end

return MilkBridge

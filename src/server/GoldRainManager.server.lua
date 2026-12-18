-- GoldRainManager.server.lua
-- Goldregen: ab und zu regnet es auf ALLEN Farmen gleichzeitig goldene Fladen (Werte: CowData.GoldRain).
--   * Ankündigung WarnTime Sekunden vorher: Meldung + Attribute am Workspace (Server-Uhr,
--     workspace:GetServerTimeNow()): GoldRainAt = Beginn, GoldRainUntil = Ende; danach wieder leer
--   * In Duration Sekunden fallen PilesPerFarm Fladen pro Farm. Wer mittendrin beitritt, bekommt den Rest.
--   * Die Fladen liegen im Ordner "Manure" der Farm wie normale (ManureManager sammelt sie ein), aber ohne
--     "Cell" (machen keine Kuh dreckig), mit Rain = true und DroppedAt (Server-Uhr, für den Fall-Effekt)
-- Banner, Licht, Fall-Effekt und Sounds: GoldRainClient.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CowData = require(Shared:WaitForChild("CowData"))
local BiogasModelBuilder = require(Shared:WaitForChild("BiogasModelBuilder"))
local DataService = require(script.Parent:WaitForChild("DataService"))

local Settings = CowData.GoldRain
local Map = CowData.Map
local plots = workspace:WaitForChild("CowFarmLayout"):WaitForChild("Plots")

local PATH_SHARE = 0.25 -- so viele Fladen landen auf dem Weg zum Hof-Tor, der Rest auf der Weide
local MIN_GAP = 7 -- Studs: so weit liegen zwei Fladen möglichst auseinander
local TRIES = 12 -- so oft einen freien Platz suchen, dann den letzten nehmen
local FADE_TIME = 1.5

local rng = Random.new()

-- nur feste Teile zählen als besetzt (Bäume, Zäune, Heuballen ...)
local solidOnly = OverlapParams.new()
solidOnly.RespectCanCollide = true
solidOnly.MaxParts = 1

local function randomLocal()
	if rng:NextNumber() < PATH_SHARE then
		return Vector3.new(rng:NextNumber(-4, 4), Map.GroundTop, rng:NextNumber(36, 100))
	end
	local halfWidth = Map.PlotWidth / 2 - 6
	local z = rng:NextNumber(Map.PlotBackZ + 6, Map.PastureFrontZ - 4)
	return Vector3.new(rng:NextNumber(-halfWidth, halfWidth), Map.GroundTop, z)
end

local function isFree(position, folder)
	for _, pile in ipairs(folder:GetChildren()) do
		local part = pile.PrimaryPart
		if part and (part.Position - position).Magnitude < MIN_GAP then
			return false
		end
	end
	return #workspace:GetPartBoundsInRadius(position + Vector3.new(0, 3, 0), 2, solidOnly) == 0
end

local function findPlace(origin, folder)
	local position
	for _ = 1, TRIES do
		position = origin * randomLocal()
		if isFree(position, folder) then
			break
		end
	end
	return position
end

-- Liegengeblieben: verblassen und weg (bis zuletzt kann man den Fladen noch einsammeln)
local function fadeOut(pile)
	local part = pile.PrimaryPart
	if not pile.Parent or not part then
		return
	end
	for _, item in ipairs(part:GetChildren()) do
		if item:IsA("ParticleEmitter") or item:IsA("Light") then
			item.Enabled = false
		end
	end
	TweenService:Create(part, TweenInfo.new(FADE_TIME), { Transparency = 1 }):Play()
	task.delay(FADE_TIME, function()
		pile:Destroy()
	end)
end

local function dropPile(plot)
	local folder = plot:FindFirstChild("Manure") -- legt ManureManager an
	local userId = plot:GetAttribute("OwnerUserId")
	local slot = plot:GetAttribute("Slot")
	if not plot.Parent or not folder or not userId or not slot then
		return
	end
	local position = findPlace(CowData.GetPlotOrigin(slot), folder)
	local pile = BiogasModelBuilder.BuildManure(CFrame.new(position), true)
	pile:SetAttribute("Amount", Settings.Amount)
	pile:SetAttribute("Golden", true)
	pile:SetAttribute("OwnerUserId", userId)
	pile:SetAttribute("Rain", true)
	pile:SetAttribute("DroppedAt", workspace:GetServerTimeNow())
	CollectionService:AddTag(pile, "Manure")
	pile.Parent = folder
	task.delay(Settings.Lifetime, fadeOut, pile)
end

local function runEvent()
	local startsAt = workspace:GetServerTimeNow() + Settings.WarnTime
	workspace:SetAttribute("GoldRainUntil", startsAt + Settings.Duration)
	workspace:SetAttribute("GoldRainAt", startsAt)
	DataService.NotifyAll(("In %d Sekunden kommt ein Goldregen! Lauf zur Farm!"):format(Settings.WarnTime), "rare")
	task.wait(Settings.WarnTime)

	-- in jedem Schritt ein Fladen pro Farm, überall ein bisschen versetzt
	local step = Settings.Duration / Settings.PilesPerFarm
	for _ = 1, Settings.PilesPerFarm do
		for _, plot in ipairs(plots:GetChildren()) do
			task.delay(rng:NextNumber(0, step * 0.8), dropPile, plot)
		end
		task.wait(step)
	end
	DataService.NotifyAll("Der Goldregen ist vorbei – sammle schnell den Rest ein!", "info")
end

task.spawn(function()
	local interval = RunService:IsStudio() and Settings.StudioInterval or Settings.Interval
	while true do
		task.wait(math.max(interval - Settings.WarnTime, 1))
		-- ein Fehler darf den nächsten Goldregen nicht verhindern
		local ok, err = pcall(runEvent)
		if not ok then
			warn("[GoldRainManager] Fehler:", err)
		end
		workspace:SetAttribute("GoldRainAt", nil)
		workspace:SetAttribute("GoldRainUntil", nil)
	end
end)

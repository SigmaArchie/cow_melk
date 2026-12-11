-- CoinDisplay.client.lua  (das HUD)
-- Feste Bildschirm-Zonen, nichts überlappt:
--   oben links    Coins + Milch + Strom ⚡ + Schubkarre (Zahlen zählen hoch), Nächstes Ziel, Wetter (nur bei Events)
--   links Mitte   4 Knöpfe: KARTE (M), KÜHE (I), HOF (U, Hof-Upgrades), BONUS (mit Streak-Zahl)
--   oben Mitte    Meldungen (max. 3, verschwinden nach 2,5 s)
--   unten rechts  VERKAUFEN (pulsiert, sobald Milch da ist), darüber der Wert der Milch
-- Stil und Bausteine kommen aus Theme.lua. Safe-Area: Theme.screenGui (CoreUISafe).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local CowData = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CowData"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Theme = require(script.Parent:WaitForChild("Theme"))
local UIBus = require(script.Parent:WaitForChild("UIBus"))

local Colors = Theme.Colors
local Config = CowData.Config
local player = Players.LocalPlayer

local function playSound(soundId, volume)
	if not soundId or soundId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.6
	sound.Parent = SoundService
	sound:Play()
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
end

local gui = Theme.screenGui("HUD", 5)
gui.Parent = player:WaitForChild("PlayerGui")

-- Tastenkürzel nur zeigen, wenn es eine Tastatur gibt (nicht auf Handy/Controller)
local showKeyHints = UserInputService.KeyboardEnabled

------------------------------------------------------------------------
-- Oben links: Coins + Milch
------------------------------------------------------------------------
local currency = Instance.new("Frame")
currency.Name = "Currency"
currency.Position = UDim2.fromOffset(Theme.Spacing.L + 4, Theme.Spacing.M)
currency.Size = UDim2.fromOffset(210, 0)
currency.AutomaticSize = Enum.AutomaticSize.Y
currency.BackgroundTransparency = 1
currency.Parent = gui
local currencyLayout = Instance.new("UIListLayout")
currencyLayout.Padding = UDim.new(0, Theme.Spacing.S)
currencyLayout.SortOrder = Enum.SortOrder.LayoutOrder
currencyLayout.Parent = currency
Theme.autoScale(currency)

-- Leiste: Symbol in einem Kreis links (ganz in der Leiste), dahinter die Zahl
local function makeCounter(order, iconBuilder, accent)
	local holder = Instance.new("Frame")
	holder.Name = "Counter" .. order
	holder.LayoutOrder = order
	holder.Size = UDim2.fromOffset(200, 40) -- 4 Zeilen (Coins, Milch, Strom, Schubkarre): schlank halten
	holder.BackgroundTransparency = 1
	holder.Parent = currency
	Theme.softShadow(holder, 20, 4)

	local bar = Theme.panel(holder, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Colors.Panel,
		BackgroundTransparency = 0.05,
		Radius = 20,
	})
	local badge = Theme.panel(bar, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 5, 0.5, 0),
		Size = UDim2.fromOffset(32, 32),
		BackgroundColor3 = Theme.darken(accent, 0.6),
		Radius = 16,
		Outline = 0,
	})
	iconBuilder(badge, 25, UDim2.fromScale(0.5, 0.5))

	local value = Theme.label(bar, {
		Name = "Value",
		Position = UDim2.fromOffset(46, 0),
		Size = UDim2.new(1, -56, 1, 0),
		TextSize = 23,
		Text = "0",
	})

	local scale = Instance.new("UIScale")
	scale.Parent = holder
	return value, scale
end

local coinValue, coinScale = makeCounter(1, Theme.coinIcon, Colors.Gold)
local milkValue, milkScale = makeCounter(2, Theme.milkIcon, Colors.Blue)

local function pop(scale)
	scale.Scale = 1.1
	Theme.tween(scale, { Scale = 1 }, 0.3, Enum.EasingStyle.Back)
end

-- Zahl zählt sanft zum neuen Wert
local function bindCounter(attribute, label, scale, onIncrease)
	local shown = Instance.new("NumberValue")
	local known = nil
	shown.Changed:Connect(function(v)
		label.Text = CowData.FormatNumber(v)
	end)
	local function update()
		local target = player:GetAttribute(attribute)
		if target == nil then
			return
		end
		if known == nil then
			shown.Value = target
			label.Text = CowData.FormatNumber(target)
		else
			Theme.tween(shown, { Value = target }, 0.5)
			if target > known then
				pop(scale)
				if onIncrease then
					onIncrease()
				end
			end
		end
		known = target
	end
	player:GetAttributeChangedSignal(attribute):Connect(update)
	update()
end

bindCounter("Coins", coinValue, coinScale, function()
	playSound(Config.CoinSoundId, 0.6)
end)
-- Milchkanne: "120/200", sobald der Server MilkCapacity setzt (Schritt 2), sonst nur die Zahl.
-- Voll = rote Zahl (verkaufen!)
local function updateMilkCan()
	local milk = player:GetAttribute("Milk") or 0
	local capacity = player:GetAttribute("MilkCapacity")
	if capacity then
		milkValue.Text = ("%s/%s"):format(CowData.FormatNumber(milk), CowData.FormatNumber(capacity))
		milkValue.TextColor3 = milk >= capacity and Color3.fromRGB(255, 120, 100) or Colors.Text
	else
		milkValue.Text = CowData.FormatNumber(milk)
		milkValue.TextColor3 = Colors.Text
	end
end
local lastMilk = player:GetAttribute("Milk") or 0
player:GetAttributeChangedSignal("Milk"):Connect(function()
	local milk = player:GetAttribute("Milk") or 0
	if milk > lastMilk then
		pop(milkScale)
	end
	lastMilk = milk
	updateMilkCan()
end)
player:GetAttributeChangedSignal("MilkCapacity"):Connect(updateMilkCan)
updateMilkCan()

------------------------------------------------------------------------
-- Cow Farm 2.0: Strom ⚡ (aus der Biogasanlage) und Schubkarre (Mist)
-- Attribute setzt der Server, siehe ARBEIT.md "Schritt 1": Power, CartManure, CartCapacity
------------------------------------------------------------------------
local function boltIcon(parent, size, position)
	-- gezeichneter Blitz: zwei schräge Balken
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = position
	holder.Size = UDim2.fromOffset(size, size)
	holder.BackgroundTransparency = 1
	holder.ZIndex = Theme.zOf(parent) + 1
	holder.Parent = parent
	for i, spec in ipairs({ { 0.56, 0.3, -24 }, { 0.44, 0.7, -24 } }) do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(spec[1], spec[2])
		bar.Size = UDim2.fromScale(0.3, 0.55)
		bar.Rotation = spec[3]
		bar.BackgroundColor3 = Colors.Gold
		bar.BorderSizePixel = 0
		bar.ZIndex = holder.ZIndex + i
		bar.Parent = holder
		Theme.border(bar, 2, Colors.Outline)
	end
	return holder
end

local function manureIcon(parent, size, position)
	-- kleiner Kuhfladen: drei braune Ringe übereinander
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = position
	holder.Size = UDim2.fromOffset(size, size)
	holder.BackgroundTransparency = 1
	holder.ZIndex = Theme.zOf(parent) + 1
	holder.Parent = parent
	for i, spec in ipairs({ { 0.9, 0.72 }, { 0.66, 0.52 }, { 0.4, 0.34 } }) do
		local ring = Instance.new("Frame")
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(0.5, spec[2])
		ring.Size = UDim2.fromScale(spec[1], 0.3)
		ring.BackgroundColor3 = Color3.fromRGB(120, 84, 52):Lerp(Color3.fromRGB(150, 108, 70), (i - 1) / 2)
		ring.BorderSizePixel = 0
		ring.ZIndex = holder.ZIndex + i
		ring.Parent = holder
		Theme.corner(ring, UDim.new(1, 0))
		Theme.border(ring, 1.5, Colors.Outline)
	end
	return holder
end

local powerValue, powerScale = makeCounter(3, boltIcon, Colors.Gold)
bindCounter("Power", powerValue, powerScale)

-- Schubkarre zeigt "voll / passt rein"; wird rot und pulsiert, wenn sie voll ist
local cartValue, cartScale = makeCounter(4, manureIcon, Colors.Orange)
local cartFullTween = nil
local function updateCart()
	local amount = player:GetAttribute("CartManure") or 0
	local capacity = player:GetAttribute("CartCapacity") or 25
	cartValue.Text = ("%s/%s"):format(CowData.FormatNumber(amount), CowData.FormatNumber(capacity))
	local full = amount >= capacity
	cartValue.TextColor3 = full and Color3.fromRGB(255, 120, 100) or Colors.Text
	if full and not cartFullTween then
		cartFullTween = TweenService:Create(
			cartScale,
			TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Scale = 1.06 }
		)
		cartFullTween:Play()
	elseif not full and cartFullTween then
		cartFullTween:Cancel()
		cartFullTween = nil
		cartScale.Scale = 1
	end
end
player:GetAttributeChangedSignal("CartManure"):Connect(function()
	pop(cartScale)
	updateCart()
end)
player:GetAttributeChangedSignal("CartCapacity"):Connect(updateCart)
updateCart()

------------------------------------------------------------------------
-- Nächstes Ziel: kleiner Hinweis unter Coins/Milch (nur aus vorhandenen Werten berechnet)
------------------------------------------------------------------------
local goalHolder = Instance.new("Frame")
goalHolder.Name = "NextGoal"
goalHolder.LayoutOrder = 5
goalHolder.Size = UDim2.fromOffset(200, 0)
goalHolder.AutomaticSize = Enum.AutomaticSize.Y
goalHolder.BackgroundTransparency = 1
goalHolder.Parent = currency
local goalPanel = Theme.panel(goalHolder, {
	Size = UDim2.fromScale(1, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = Colors.Panel,
	BackgroundTransparency = 0.25,
	Radius = Theme.Radius.M,
})
Theme.padding(goalPanel, Theme.Spacing.S)
local goalLayout = Instance.new("UIListLayout")
goalLayout.Padding = UDim.new(0, 2)
goalLayout.SortOrder = Enum.SortOrder.LayoutOrder
goalLayout.Parent = goalPanel
Theme.label(goalPanel, {
	LayoutOrder = 1,
	Size = UDim2.new(1, 0, 0, 14),
	Font = Theme.BodyFont,
	TextSize = Theme.TextSize.Tiny,
	TextColor3 = Colors.Blue,
	Text = "NÄCHSTES ZIEL",
})
local goalText = Theme.label(goalPanel, {
	LayoutOrder = 2,
	Size = UDim2.fromScale(1, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Font = Theme.BodyFont,
	TextSize = Theme.TextSize.Small,
	TextWrapped = true,
	Text = "",
})

local function currentGoal()
	local coins = player:GetAttribute("Coins") or 0
	local milk = player:GetAttribute("Milk") or 0
	local cows = player:GetAttribute("CowCount") or 0
	local cowPrice = CowData.Rarities.Common.ShopPrice
	local cratePrice = CowData.Crates.Basic.CoinPrice

	if milk > 0 then
		return "Verkaufe deine Milch (Knopf VERKAUFEN)"
	end
	if cows < 2 then
		if coins >= cowPrice then
			return ("Kauf deine zweite Kuh im Kuh-Shop (%s Coins)"):format(CowData.FormatNumber(cowPrice))
		end
		return ("Melke deine Kuh. Für Kuh Nr. 2 brauchst du %s Coins"):format(CowData.FormatNumber(cowPrice))
	end
	if coins >= cratePrice then
		return ("Öffne eine Holzkiste am Marktplatz (%s Coins)"):format(CowData.FormatNumber(cratePrice))
	end
	if cows < Config.MaxCows then
		return ("Melke deine Kühe, züchte im Zucht-Stall oder spare %s Coins für eine Holzkiste"):format(
			CowData.FormatNumber(cratePrice)
		)
	end
	return "Deine Farm ist voll – sammle Coins und tausche Kühe aus!"
end

local function updateGoal()
	local text = currentGoal()
	if goalText.Text ~= text then
		goalText.Text = text
	end
end
for _, attribute in ipairs({ "Coins", "Milk", "CowCount" }) do
	player:GetAttributeChangedSignal(attribute):Connect(updateGoal)
end
updateGoal()

------------------------------------------------------------------------
-- Wetter-Anzeige unter dem Ziel (nur während eines Events, siehe WeatherManager.server.lua)
------------------------------------------------------------------------
local weatherHolder = Instance.new("Frame")
weatherHolder.Name = "Weather"
weatherHolder.LayoutOrder = 6
weatherHolder.Size = UDim2.fromOffset(200, 0)
weatherHolder.AutomaticSize = Enum.AutomaticSize.Y
weatherHolder.BackgroundTransparency = 1
weatherHolder.Visible = false
weatherHolder.Parent = currency
local weatherPanel = Theme.panel(weatherHolder, {
	Size = UDim2.fromScale(1, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = Colors.Panel,
	BackgroundTransparency = 0.1,
	Radius = Theme.Radius.M,
	OutlineColor = Colors.Blue,
})
Theme.padding(weatherPanel, Theme.Spacing.S)
local weatherLayout = Instance.new("UIListLayout")
weatherLayout.Padding = UDim.new(0, 2)
weatherLayout.SortOrder = Enum.SortOrder.LayoutOrder
weatherLayout.Parent = weatherPanel
local weatherTitle = Theme.label(weatherPanel, {
	LayoutOrder = 1,
	Size = UDim2.new(1, 0, 0, 20),
	TextSize = Theme.TextSize.Body,
	Text = "",
})
local weatherHint = Theme.label(weatherPanel, {
	LayoutOrder = 2,
	Size = UDim2.fromScale(1, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	Font = Theme.BodyFont,
	TextSize = Theme.TextSize.Small,
	TextColor3 = Colors.Gold,
	TextWrapped = true,
	Text = "",
})

local function updateWeather()
	local id = workspace:GetAttribute("Weather") or "Clear"
	local info = CowData.Weather[id]
	if not info or id == "Clear" then
		weatherHolder.Visible = false
		return
	end
	weatherHolder.Visible = true
	local endsAt = workspace:GetAttribute("WeatherEndsAt") or 0
	local left = math.max(0, math.floor(endsAt - workspace:GetServerTimeNow()))
	if endsAt > 0 then
		weatherTitle.Text = ("%s %s · %d:%02d"):format(
			info.Icon,
			info.DisplayName:upper(),
			math.floor(left / 60),
			left % 60
		)
	else
		weatherTitle.Text = ("%s %s"):format(info.Icon, info.DisplayName:upper())
	end
	weatherHint.Text = info.Hint
end
workspace:GetAttributeChangedSignal("Weather"):Connect(updateWeather)
workspace:GetAttributeChangedSignal("WeatherEndsAt"):Connect(updateWeather)
updateWeather()
task.spawn(function()
	while true do
		task.wait(0.5)
		if weatherHolder.Visible then
			updateWeather()
		end
	end
end)

------------------------------------------------------------------------
-- Links Mitte: KARTE / KÜHE / WERKZEUG / BONUS
------------------------------------------------------------------------
local side = Instance.new("Frame")
side.Name = "SideButtons"
side.AnchorPoint = Vector2.new(0, 0.5)
side.Position = UDim2.new(0, Theme.Spacing.L, 0.5, 0)
side.Size = UDim2.fromOffset(84, 0)
side.AutomaticSize = Enum.AutomaticSize.Y
side.BackgroundTransparency = 1
side.Parent = gui
local sideLayout = Instance.new("UIListLayout")
sideLayout.Padding = UDim.new(0, Theme.Spacing.S)
sideLayout.SortOrder = Enum.SortOrder.LayoutOrder
sideLayout.Parent = side
Theme.autoScale(side)

-- Mittig links, aber nie über der Spalte oben links (Coins, Milch, Ziel, Wetter wachsen nach unten)
side.AnchorPoint = Vector2.zero
local function placeSide()
	local top = gui.AbsolutePosition.Y
	local below = currency.AbsolutePosition.Y + currency.AbsoluteSize.Y - top + Theme.Spacing.M
	local centered = (gui.AbsoluteSize.Y - side.AbsoluteSize.Y) / 2
	side.Position = UDim2.fromOffset(Theme.Spacing.L, math.max(centered, below))
end
currency:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeSide)
side:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeSide)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeSide)
task.defer(placeSide)

local function sideButton(order, text, color, keyHint, drawIcon, onClick, textSize)
	local face, holder = Theme.button(side, {
		Name = text,
		Size = UDim2.fromOffset(84, 84),
		Color = color,
		LayoutOrder = order,
		Radius = Theme.Radius.L,
		Lip = 5,
	})
	drawIcon(face)
	Theme.label(face, {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.new(1, 0, 0, 20),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextSize = textSize or 16,
		Text = text,
	})
	if keyHint and showKeyHints then
		local key = Theme.label(face, {
			Position = UDim2.fromOffset(6, 5),
			Size = UDim2.fromOffset(18, 18),
			BackgroundTransparency = 0.2,
			BackgroundColor3 = Colors.Deep,
			TextXAlignment = Enum.TextXAlignment.Center,
			Font = Theme.BodyFont,
			TextSize = 11,
			Text = keyHint,
		})
		Theme.corner(key, 5)
	end
	face.Activated:Connect(onClick)
	return face, holder
end

-- Karten-Symbol: drei Felder wie eine gefaltete Karte
local function drawMapIcon(face)
	local icon = Instance.new("Frame")
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.new(0.5, 0, 0.5, -10)
	icon.Size = UDim2.fromOffset(44, 34)
	icon.BackgroundTransparency = 1
	icon.ZIndex = face.ZIndex
	icon.Parent = face
	for i, color in ipairs({ Color3.fromRGB(120, 200, 110), Colors.Cream, Color3.fromRGB(120, 200, 110) }) do
		local panel = Instance.new("Frame")
		panel.Position = UDim2.fromScale((i - 1) / 3, i == 2 and 0.08 or 0)
		panel.Size = UDim2.new(1 / 3, 1, 0.92, 0)
		panel.BackgroundColor3 = color
		panel.BorderSizePixel = 0
		panel.ZIndex = face.ZIndex
		panel.Parent = icon
		Theme.border(panel, 1.5, Colors.Outline)
	end
	local pin = Instance.new("Frame")
	pin.AnchorPoint = Vector2.new(0.5, 0.5)
	pin.Position = UDim2.fromScale(0.5, 0.45)
	pin.Size = UDim2.fromOffset(12, 12)
	pin.BackgroundColor3 = Colors.Red
	pin.ZIndex = face.ZIndex
	pin.Parent = icon
	Theme.corner(pin, UDim.new(1, 0))
	Theme.border(pin, 1.5, Colors.Outline)
end

local function drawCowIcon(face)
	Theme.cowIcon(face, 42, UDim2.new(0.5, 0, 0.5, -10), Color3.new(1, 1, 1), Color3.fromRGB(30, 30, 35))
end

-- Geschenk-Symbol: Kiste mit Schleife
local function drawGiftIcon(face)
	local box = Instance.new("Frame")
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.new(0.5, 0, 0.5, -8)
	box.Size = UDim2.fromOffset(38, 30)
	box.BackgroundColor3 = Colors.Red
	box.BorderSizePixel = 0
	box.ZIndex = face.ZIndex
	box.Parent = face
	Theme.corner(box, 4)
	Theme.border(box, 1.5, Colors.Outline)
	local ribbon = Instance.new("Frame")
	ribbon.AnchorPoint = Vector2.new(0.5, 0)
	ribbon.Position = UDim2.fromScale(0.5, 0)
	ribbon.Size = UDim2.new(0, 8, 1, 0)
	ribbon.BackgroundColor3 = Colors.Cream
	ribbon.BorderSizePixel = 0
	ribbon.ZIndex = face.ZIndex
	ribbon.Parent = box
	local lid = Instance.new("Frame")
	lid.AnchorPoint = Vector2.new(0.5, 1)
	lid.Position = UDim2.new(0.5, 0, 0, 2)
	lid.Size = UDim2.new(1, 6, 0, 9)
	lid.BackgroundColor3 = Theme.darken(Colors.Red, 0.15)
	lid.BorderSizePixel = 0
	lid.ZIndex = face.ZIndex
	lid.Parent = box
	Theme.corner(lid, 3)
	Theme.border(lid, 1.5, Colors.Outline)
end

sideButton(1, "KARTE", Colors.Blue, "M", drawMapIcon, function()
	UIBus.ToggleOverview:Fire()
end)
sideButton(2, "KÜHE", Colors.Steel, "I", drawCowIcon, function()
	UIBus.ToggleInventory:Fire()
end)
-- Werkzeug-Symbol: Hammer (Stiel + Kopf, schräg)
local function drawToolIcon(face)
	local icon = Instance.new("Frame")
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.new(0.5, 0, 0.5, -10)
	icon.Size = UDim2.fromOffset(44, 44)
	icon.BackgroundTransparency = 1
	icon.Rotation = -35
	icon.ZIndex = face.ZIndex
	icon.Parent = face
	local handle = Instance.new("Frame")
	handle.AnchorPoint = Vector2.new(0.5, 0)
	handle.Position = UDim2.new(0.5, 0, 0, 10)
	handle.Size = UDim2.fromOffset(9, 34)
	handle.BackgroundColor3 = Color3.fromRGB(176, 120, 76)
	handle.BorderSizePixel = 0
	handle.ZIndex = face.ZIndex
	handle.Parent = icon
	Theme.corner(handle, 3)
	Theme.border(handle, 1.5, Colors.Outline)
	local head = Instance.new("Frame")
	head.AnchorPoint = Vector2.new(0.5, 0)
	head.Position = UDim2.fromScale(0.5, 0)
	head.Size = UDim2.fromOffset(32, 13)
	head.BackgroundColor3 = Color3.fromRGB(176, 184, 196)
	head.BorderSizePixel = 0
	head.ZIndex = face.ZIndex
	head.Parent = icon
	Theme.corner(head, 3)
	Theme.border(head, 1.5, Colors.Outline)
end

-- Cow Farm 2.0: statt WERKZEUG (fällt weg) öffnet HOF die Hof-Upgrades (UpgradeClient, Taste U)
sideButton(3, "HOF", Colors.Orange, "U", drawToolIcon, function()
	UIBus.OpenPage:Fire("Upgrades")
end)
local bonusFace = sideButton(4, "BONUS", Colors.Green, nil, drawGiftIcon, function()
	UIBus.OpenPage:Fire("Daily")
end)

-- Streak-Zahl als rotes Abzeichen am Bonus-Knopf
local badge = Theme.label(bonusFace, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(1, -6, 0, 6),
	Size = UDim2.fromOffset(28, 28),
	BackgroundTransparency = 0,
	BackgroundColor3 = Colors.Red,
	TextXAlignment = Enum.TextXAlignment.Center,
	TextSize = 16,
	Text = "0",
	ZIndex = bonusFace.ZIndex + 2,
})
Theme.corner(badge, UDim.new(1, 0))
Theme.border(badge, Theme.Stroke.Normal, Colors.Panel)
local function updateStreak()
	local streak = player:GetAttribute("LoginStreak") or 0
	badge.Text = tostring(streak)
	badge.Visible = streak > 0
end
player:GetAttributeChangedSignal("LoginStreak"):Connect(updateStreak)
updateStreak()

------------------------------------------------------------------------
-- Unten rechts: VERKAUFEN
------------------------------------------------------------------------
local sellZone = Instance.new("Frame")
sellZone.Name = "SellZone"
sellZone.AnchorPoint = Vector2.new(1, 1)
sellZone.Position = UDim2.new(1, -Theme.Spacing.L, 1, -Theme.Spacing.L)
sellZone.Size = UDim2.fromOffset(230, 72)
sellZone.BackgroundTransparency = 1
sellZone.Parent = gui
Theme.autoScale(sellZone)

local sellPulse = Instance.new("Frame") -- eigene Ebene fürs Pulsieren
sellPulse.AnchorPoint = Vector2.new(0.5, 0.5)
sellPulse.Position = UDim2.fromScale(0.5, 0.5)
sellPulse.Size = UDim2.fromScale(1, 1)
sellPulse.BackgroundTransparency = 1
sellPulse.Parent = sellZone
local pulseScale = Instance.new("UIScale")
pulseScale.Parent = sellPulse

local sellButton, sellHolder, _, sellApi = Theme.primaryButton(sellPulse, {
	Name = "SellButton",
	Text = "VERKAUFEN",
	Size = UDim2.fromScale(1, 1),
	TextSize = 28,
	Radius = Theme.Radius.L,
	Lip = 6,
})
-- Milchtüte links im Knopf (am Halter, damit der Text-Abstand sie nicht verschiebt)
local sellIcon = Theme.milkIcon(sellHolder, 34, UDim2.new(0, 30, 0.5, -3))
sellIcon.ZIndex = sellButton.ZIndex + 1
local sellPadding = Instance.new("UIPadding")
sellPadding.PaddingLeft = UDim.new(0, 44)
sellPadding.Parent = sellButton

local pulseTween = nil
local function updateSell()
	local hasMilk = (player:GetAttribute("Milk") or 0) > 0
	sellApi.SetDisabled(not hasMilk)
	if hasMilk and not pulseTween then
		pulseScale.Scale = 1
		pulseTween = TweenService:Create(
			pulseScale,
			TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Scale = 1.05 }
		)
		pulseTween:Play()
	elseif not hasMilk and pulseTween then
		pulseTween:Cancel()
		pulseTween = nil
		pulseScale.Scale = 1
	end
end
player:GetAttributeChangedSignal("Milk"):Connect(updateSell)
updateSell()

-- Wert der Milch über dem Knopf (besondere Milch-Sorten sind mehr wert, siehe CowData.MilkTypes)
local valueLabel = Theme.label(sellZone, {
	Name = "MilkValue",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 0, -6),
	Size = UDim2.fromOffset(0, 28),
	AutomaticSize = Enum.AutomaticSize.X,
	BackgroundTransparency = 0.1,
	BackgroundColor3 = Colors.Panel,
	TextXAlignment = Enum.TextXAlignment.Center,
	Font = Theme.BodyFont,
	TextSize = Theme.TextSize.Small + 1,
	TextColor3 = Colors.Gold,
	Text = "",
	Visible = false,
})
Theme.corner(valueLabel, 14)
Theme.border(valueLabel, Theme.Stroke.Thin, Colors.Line)
local valuePadding = Theme.padding(valueLabel, 0)
valuePadding.PaddingLeft = UDim.new(0, 12)
valuePadding.PaddingRight = UDim.new(0, 12)

local function updateMilkValue()
	local milk = player:GetAttribute("Milk") or 0
	local value = player:GetAttribute("MilkValue") or 0
	valueLabel.Visible = milk > 0
	-- mehr wert als normale Milch -> es ist besondere Milch dabei
	local special = value > milk * Config.MilkSellPrice
	valueLabel.Text = ("Wert: %s Coins%s"):format(CowData.FormatNumber(value), special and " ✨" or "")
end
player:GetAttributeChangedSignal("Milk"):Connect(updateMilkValue)
player:GetAttributeChangedSignal("MilkValue"):Connect(updateMilkValue)
updateMilkValue()

local sellCooldown = false
sellButton.Activated:Connect(function()
	if sellCooldown then
		return
	end
	sellCooldown = true
	Remotes.SellMilk:FireServer()
	task.delay(0.5, function()
		sellCooldown = false
	end)
end)

-- Damit das Tutorial den Knopf findet: Verweis direkt unter dem HUD
local sellRef = Instance.new("ObjectValue")
sellRef.Name = "SellButtonRef"
sellRef.Value = sellButton
sellRef.Parent = gui

------------------------------------------------------------------------
-- Oben Mitte: Meldungen
------------------------------------------------------------------------
Remotes.Notify.OnClientEvent:Connect(Theme.createNotifier(gui, { MaxToasts = 3, Time = 2.5 }))

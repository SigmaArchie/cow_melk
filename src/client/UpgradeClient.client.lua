-- UpgradeClient.client.lua
-- Cow Farm 2.0, Schritt 2: die Fenster HOF-UPGRADES und MUTATIONS-MASCHINE (nur Oberfläche).
-- Daten und Käufe kommen vom Server (Schnittstelle: ARBEIT.md "Schritt 2"):
--   GetUpgrades / BuyUpgrade, GetMutationInfo / RollMutation / ConfirmMutation
-- Öffnen: Remotes.OpenShop("Upgrades" | "Mutation"), UIBus.OpenPage(...), Taste U, HUD-Knopf HOF.
-- Gibt es die Remotes noch nicht, zeigen die Fenster Beispieldaten mit dem Hinweis "Vorschau".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CowData = require(Shared:WaitForChild("CowData"))
local MutationMachineBuilder = require(Shared:WaitForChild("MutationMachineBuilder"))
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local Theme = require(script.Parent:WaitForChild("Theme"))
local UIBus = require(script.Parent:WaitForChild("UIBus"))

local Colors = Theme.Colors
local player = Players.LocalPlayer
local fmt = CowData.FormatNumber

local gui = Theme.screenGui("UpgradeUI", 7)
gui.Parent = player:WaitForChild("PlayerGui")

------------------------------------------------------------------------
-- Daten holen (oder Vorschau-Daten, solange der Server-Teil fehlt)
------------------------------------------------------------------------
local PREVIEW_UPGRADES = {
	{
		Id = "Cart",
		Name = "Größere Schubkarre",
		Description = "Fasst mehr Mist",
		Level = 1,
		MaxLevel = 5,
		Cost = 50,
		Now = "25 Mist",
		Next = "50 Mist",
	},
	{
		Id = "Magnet",
		Name = "Starker Magnet",
		Description = "Zieht Mist aus weiterem Umkreis an",
		Level = 1,
		MaxLevel = 3,
		Cost = 120,
		Now = "4 Studs",
		Next = "8 Studs",
	},
	{
		Id = "Milking",
		Name = "Melk-Profi",
		Description = "Weniger Züge pro Eimer",
		Level = 1,
		MaxLevel = 3,
		Cost = 200,
		Now = "10 Züge",
		Next = "8 Züge",
	},
	{
		Id = "MilkCan",
		Name = "Größere Milchkanne",
		Description = "Mehr Milch bis zum Verkaufen",
		Level = 1,
		MaxLevel = 4,
		Cost = 150,
		Now = "200 L",
		Next = "1.000 L",
	},
	{
		Id = "Barn",
		Name = "Stall-Ausbau",
		Description = "Mehr Plätze für Kühe",
		Level = 1,
		MaxLevel = 6,
		Cost = 300,
		Now = "4 Boxen",
		Next = "6 Boxen",
	},
	{
		Id = "Turbo",
		Name = "Biogas-Turbo",
		Description = "Anlage macht schneller Strom",
		Level = 1,
		MaxLevel = 3,
		Cost = 400,
		Now = "1 Mist/s",
		Next = "3 Mist/s",
	},
	{
		Id = "Robot",
		Name = "Mist-Roboter",
		Description = "Sammelt Mist von selbst ein, auch offline",
		Level = 0,
		MaxLevel = 3,
		Cost = 1500,
		Now = "keiner",
		Next = "Stufe 1",
	},
	{
		Id = "Machine",
		Name = "Melkmaschine",
		Description = "Melkt Kühe von selbst, auch offline",
		Level = 0,
		MaxLevel = 3,
		Cost = 3000,
		Now = "keine",
		Next = "Stufe 1",
	},
	{
		Id = "Tank",
		Name = "Großer Gastank",
		Description = "Länger offline verdienen",
		Level = 1,
		MaxLevel = 4,
		Cost = 800,
		Now = "2 Std.",
		Next = "4 Std.",
	},
}

local PREVIEW_MUTATION = {
	Chances = {
		{ Id = "Gross", Name = "Groß", Chance = 25, Effect = "x1,5 Milch" },
		{ Id = "Golden", Name = "Golden", Chance = 15, Effect = "x2 Milch" },
		{ Id = "Duenger", Name = "Dünger-Kuh", Chance = 7, Effect = "doppelter Mist" },
		{ Id = "Regenbogen", Name = "Regenbogen", Chance = 2.5, Effect = "x3 Milch" },
		{ Id = "Blitz", Name = "Blitz", Chance = 0.5, Effect = "x5 Milch + doppelter Mist" },
	},
	Pity = 0,
	PityMax = 5,
	Cows = {
		{ Id = "p1", Name = "Trudi", Rarity = "Common", Cost = 500 },
		{ Id = "p2", Name = "Berta", Rarity = "Uncommon", Mutation = "Gross", Cost = 800 },
		{ Id = "p3", Name = "Lilly", Rarity = "Epic", Cost = 2500 },
	},
}

-- Farbe je Mutation (Anzeige)
local MUTATION_COLORS = {
	Gross = Color3.fromRGB(120, 200, 120),
	Golden = Color3.fromRGB(255, 198, 40),
	Duenger = Color3.fromRGB(150, 190, 70),
	Regenbogen = Color3.fromRGB(236, 104, 160),
	Blitz = Color3.fromRGB(120, 200, 255),
}

local function remote(name)
	return Remotes:FindFirstChild(name)
end

local function preview()
	return remote("GetUpgrades") == nil
end

local function invoke(name, ...)
	local r = remote(name)
	if not r then
		return nil
	end
	local results = table.pack(pcall(r.InvokeServer, r, ...))
	if not results[1] then
		warn("[UpgradeClient] " .. name .. " fehlgeschlagen: " .. tostring(results[2]))
		return nil
	end
	return table.unpack(results, 2, results.n)
end

local function power()
	return player:GetAttribute("Power") or 0
end

------------------------------------------------------------------------
-- Kleine Bausteine
------------------------------------------------------------------------
-- Kopfzeile in einem Fenster: Strom-Anzeige links, Hinweis rechts
local function powerBar(parent, hintText)
	local bar = Theme.panel(parent, {
		Name = "PowerBar",
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = Colors.Deep,
		Radius = 8,
		Outline = 2.5,
		OutlineColor = Colors.Outline,
	})
	local value = Theme.label(bar, {
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.fromScale(0.5, 1),
		TextSize = 22,
		TextColor3 = Colors.Gold,
		Text = "⚡ 0 Strom",
	})
	local hint = Theme.label(bar, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 0),
		Size = UDim2.new(0.5, -14, 1, 0),
		TextSize = 14,
		TextColor3 = Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = hintText,
		Outline = 1.5,
	})
	local function update()
		value.Text = ("⚡ %s Strom"):format(fmt(power()))
	end
	player:GetAttributeChangedSignal("Power"):Connect(update)
	update()
	return bar, hint
end

local function previewNote(parent)
	return Theme.tag(parent, {
		Name = "PreviewNote",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, -34),
		Color = Colors.Orange,
		Text = "Vorschau – Server kommt noch",
	})
end

local function statusLine(parent)
	return Theme.label(parent, {
		Name = "Status",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
	})
end

local function flash(label, text, color)
	label.Text = text
	label.TextColor3 = color or Colors.Text
	label.TextTransparency = 0
	task.delay(2.5, function()
		if label.Text == text then
			Theme.tween(label, { TextTransparency = 1 }, 0.4)
		end
	end)
end

------------------------------------------------------------------------
-- Fenster HOF-UPGRADES
------------------------------------------------------------------------
local upgradeWin = Theme.window(gui, {
	Name = "UpgradeWindow",
	Title = "HOF-UPGRADES",
	Color = Colors.Gold,
	Size = Vector2.new(780, 540),
})
local upgradeBody = upgradeWin.Body
powerBar(upgradeBody, "Strom bekommst du aus Mist in der Biogasanlage")
local upgradePreview = previewNote(upgradeBody)
local upgradeStatus = statusLine(upgradeBody)

local upgradeList = Instance.new("ScrollingFrame")
upgradeList.Name = "List"
upgradeList.Position = UDim2.fromOffset(0, 54)
upgradeList.Size = UDim2.new(1, 0, 1, -82)
upgradeList.BackgroundTransparency = 1
upgradeList.BorderSizePixel = 0
upgradeList.ScrollBarThickness = 8
upgradeList.ScrollBarImageColor3 = Colors.Outline
upgradeList.AutomaticCanvasSize = Enum.AutomaticSize.Y
upgradeList.CanvasSize = UDim2.new()
upgradeList.Parent = upgradeBody
local upgradeLayout = Instance.new("UIGridLayout")
upgradeLayout.CellSize = UDim2.new(0.5, -8, 0, 118)
upgradeLayout.CellPadding = UDim2.fromOffset(10, 10)
upgradeLayout.SortOrder = Enum.SortOrder.LayoutOrder
upgradeLayout.Parent = upgradeList
local upgradePad = Instance.new("UIPadding")
upgradePad.PaddingRight = UDim.new(0, 12)
upgradePad.Parent = upgradeList

local upgrades = {}
local refreshUpgrades -- unten

local function upgradeCard(order, item)
	local card = Theme.panel(upgradeList, {
		Name = item.Id,
		LayoutOrder = order,
		BackgroundColor3 = Colors.Card,
		Radius = 8,
		Outline = 2.5,
		OutlineColor = Colors.Outline,
	})
	Theme.label(card, {
		Position = UDim2.fromOffset(12, 8),
		Size = UDim2.new(1, -24, 0, 24),
		TextSize = 20,
		Text = item.Name,
	})
	Theme.label(card, {
		Position = UDim2.fromOffset(12, 32),
		Size = UDim2.new(1, -24, 0, 16),
		Font = Theme.TextFont,
		TextSize = 13,
		TextColor3 = Colors.SubText,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Text = item.Description,
		Outline = 0,
	})
	-- Stufen als kleine Kästchen
	local pips = Instance.new("Frame")
	pips.Position = UDim2.fromOffset(12, 54)
	pips.Size = UDim2.new(0.5, 0, 0, 12)
	pips.BackgroundTransparency = 1
	pips.Parent = card
	local pipLayout = Instance.new("UIListLayout")
	pipLayout.FillDirection = Enum.FillDirection.Horizontal
	pipLayout.Padding = UDim.new(0, 4)
	pipLayout.Parent = pips
	for i = 1, item.MaxLevel do
		local pip = Instance.new("Frame")
		pip.Size = UDim2.fromOffset(18, 12)
		pip.BackgroundColor3 = i <= item.Level and Colors.Gold or Colors.Deep
		pip.BorderSizePixel = 0
		pip.Parent = pips
		Theme.corner(pip, 3)
		Theme.border(pip, 1.5, Colors.Outline)
	end
	local maxed = item.Cost == nil
	Theme.label(card, {
		Position = UDim2.fromOffset(12, 72),
		Size = UDim2.new(0.55, 0, 0, 36),
		Font = Theme.BodyFont,
		TextSize = 14,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = maxed and ("Fertig ausgebaut: %s"):format(item.Now or "")
			or ("%s  →  %s"):format(item.Now or "", item.Next or ""),
		Outline = 1.5,
	})
	local face, _, _, api = Theme.button(card, {
		Name = "Buy",
		Text = maxed and "MAX" or ("⚡ %s"):format(fmt(item.Cost)),
		Color = maxed and Colors.Grey or Colors.Green,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -12),
		Size = UDim2.fromOffset(130, 44),
		TextSize = 20,
		Radius = 7,
	})
	local function updateAffordable()
		api.SetDisabled(maxed or power() < (item.Cost or 0))
	end
	updateAffordable()
	player:GetAttributeChangedSignal("Power"):Connect(updateAffordable)
	face.Activated:Connect(function()
		if maxed then
			return
		end
		if power() < item.Cost then
			flash(
				upgradeStatus,
				("Dir fehlen noch %s ⚡ – bring Mist zur Biogasanlage!"):format(fmt(item.Cost - power())),
				Colors.Orange
			)
			return
		end
		if preview() then
			flash(upgradeStatus, "Vorschau: Kaufen geht, sobald der Server-Teil da ist.", Colors.Orange)
			return
		end
		local ok, message = invoke("BuyUpgrade", item.Id)
		if ok then
			flash(upgradeStatus, ("%s verbessert!"):format(item.Name), Colors.Green)
			refreshUpgrades()
		else
			flash(upgradeStatus, message or "Kauf nicht möglich.", Colors.Red)
		end
	end)
	return card
end

function refreshUpgrades()
	local list = preview() and PREVIEW_UPGRADES or invoke("GetUpgrades") or {}
	upgradePreview.Visible = preview()
	for _, card in pairs(upgrades) do
		card:Destroy()
	end
	upgrades = {}
	for i, item in ipairs(list) do
		upgrades[item.Id] = upgradeCard(i, item)
	end
end

------------------------------------------------------------------------
-- Fenster MUTATIONS-MASCHINE
------------------------------------------------------------------------
local mutationWin = Theme.window(gui, {
	Name = "MutationWindow",
	Title = "MUTATIONS-MASCHINE",
	Color = Colors.Pink,
	Size = Vector2.new(780, 540),
})
local mutationBody = mutationWin.Body
powerBar(mutationBody, "Die Chancen sind immer gleich, egal welches Wetter")
local mutationPreview = previewNote(mutationBody)
local mutationStatus = statusLine(mutationBody)

-- links: Kühe zum Auswählen
local cowList = Instance.new("ScrollingFrame")
cowList.Name = "Cows"
cowList.Position = UDim2.fromOffset(0, 54)
cowList.Size = UDim2.new(0, 250, 1, -82)
cowList.BackgroundTransparency = 1
cowList.BorderSizePixel = 0
cowList.ScrollBarThickness = 6
cowList.AutomaticCanvasSize = Enum.AutomaticSize.Y
cowList.CanvasSize = UDim2.new()
cowList.Parent = mutationBody
local cowLayout = Instance.new("UIListLayout")
cowLayout.Padding = UDim.new(0, 8)
cowLayout.SortOrder = Enum.SortOrder.LayoutOrder
cowLayout.Parent = cowList

-- rechts: Chancen, Glück, Drehen, Ergebnis
local machine = Theme.panel(mutationBody, {
	Name = "Machine",
	Position = UDim2.fromOffset(264, 54),
	Size = UDim2.new(1, -264, 1, -82),
	BackgroundColor3 = Colors.Card,
	Radius = 8,
	Outline = 2.5,
	OutlineColor = Colors.Outline,
})
local selectedName = Theme.label(machine, {
	Position = UDim2.fromOffset(14, 8),
	Size = UDim2.new(1, -28, 0, 26),
	TextSize = 21,
	Text = "Wähle links eine Kuh",
})
local chanceBox = Instance.new("Frame")
chanceBox.Position = UDim2.fromOffset(14, 40)
chanceBox.Size = UDim2.new(1, -28, 0, 150)
chanceBox.BackgroundTransparency = 1
chanceBox.Parent = machine
local chanceLayout = Instance.new("UIListLayout")
chanceLayout.Padding = UDim.new(0, 2)
chanceLayout.SortOrder = Enum.SortOrder.LayoutOrder
chanceLayout.Parent = chanceBox

local pityBar = Theme.progressBar(machine, {
	Name = "Pity",
	Position = UDim2.fromOffset(14, 200),
	Size = UDim2.new(1, -28, 0, 18),
	Color = Colors.Gold,
	Text = "Pech-Schutz 0/5",
})

-- Anzeige des Ergebnisses (läuft beim Drehen durch die Namen)
local result = Theme.label(machine, {
	Name = "Result",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.new(0.5, 0, 0, 226),
	Size = UDim2.new(1, -28, 0, 36),
	TextSize = 28,
	TextXAlignment = Enum.TextXAlignment.Center,
	Text = "",
	Outline = 3,
})

local spinFace, _, _, spinApi = Theme.button(machine, {
	Name = "Spin",
	Text = "Kuh wählen",
	Color = Colors.Orange,
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.fromOffset(240, 52),
	TextSize = 24,
	Radius = 8,
})
local keepFace, keepHolder = Theme.button(machine, {
	Name = "Keep",
	Text = "Alte behalten",
	Color = Colors.Steel,
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(0.5, -6, 1, -12),
	Size = UDim2.fromOffset(160, 48),
	TextSize = 18,
	Radius = 8,
})
local replaceFace, replaceHolder = Theme.button(machine, {
	Name = "Replace",
	Text = "Neue nehmen",
	Color = Colors.Green,
	AnchorPoint = Vector2.new(0, 1),
	Position = UDim2.new(0.5, 6, 1, -12),
	Size = UDim2.fromOffset(160, 48),
	TextSize = 18,
	Radius = 8,
})
keepHolder.Visible = false
replaceHolder.Visible = false

local info = nil -- letzte Antwort von GetMutationInfo
local selected = nil -- gewählte Kuh (Eintrag aus info.Cows)
local spinning = false
local cowButtons = {}
local refreshMutation -- unten

local function mutationName(id)
	if not id then
		return nil
	end
	for _, chance in ipairs(info and info.Chances or PREVIEW_MUTATION.Chances) do
		if chance.Id == id then
			return chance.Name
		end
	end
	return id
end

local function updateSpinButton()
	if not selected then
		spinApi.SetText("Kuh wählen")
		spinApi.SetDisabled(true)
		return
	end
	spinApi.SetText(("Drehen  ⚡ %s"):format(fmt(selected.Cost or 0)))
	spinApi.SetDisabled(spinning or power() < (selected.Cost or 0))
end
player:GetAttributeChangedSignal("Power"):Connect(updateSpinButton)

local function selectCow(cow)
	selected = cow
	for id, button in pairs(cowButtons) do
		local stroke = button:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = id == cow.Id and Colors.Gold or Colors.Outline
			stroke.Thickness = id == cow.Id and 3.5 or 2.5
		end
	end
	local current = mutationName(cow.Mutation)
	selectedName.Text = current and ("%s  (jetzt: %s)"):format(cow.Name, current) or cow.Name
	result.Text = ""
	updateSpinButton()
end

local function buildChances()
	for _, child in ipairs(chanceBox:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local nothing = 100
	for i, chance in ipairs(info.Chances) do
		nothing -= chance.Chance
		local row = Theme.label(chanceBox, {
			LayoutOrder = i,
			Size = UDim2.new(1, 0, 0, 22),
			Font = Theme.BodyFont,
			TextSize = 16,
			TextColor3 = MUTATION_COLORS[chance.Id] or Colors.Text,
			RichText = true,
			Text = ('%s  –  %s %%   <font color="#F4D6B0">%s</font>'):format(
				chance.Name,
				tostring(chance.Chance):gsub("%.", ","),
				chance.Effect
			),
			Outline = 1.5,
		})
		row.Name = chance.Id
	end
	Theme.label(chanceBox, {
		LayoutOrder = 0,
		Size = UDim2.new(1, 0, 0, 22),
		Font = Theme.BodyFont,
		TextSize = 16,
		TextColor3 = Colors.SubText,
		Text = ("Niete  –  %s %%"):format(tostring(math.floor(nothing * 10 + 0.5) / 10):gsub("%.", ",")),
		Outline = 1.5,
	})
end

local function buildCows()
	for _, button in pairs(cowButtons) do
		button:Destroy()
	end
	cowButtons = {}
	for i, cow in ipairs(info.Cows) do
		local rarity = CowData.Rarities[cow.Rarity]
		local face = Instance.new("TextButton")
		face.Name = cow.Id
		face.LayoutOrder = i
		face.AutoButtonColor = false
		face.Size = UDim2.new(1, -10, 0, 56)
		face.BackgroundColor3 = Colors.PanelLight
		face.Text = ""
		face.Parent = cowList
		Theme.corner(face, 8)
		Theme.border(face, 2.5, Colors.Outline)
		Theme.cowIcon(
			face,
			38,
			UDim2.fromOffset(28, 28),
			rarity and rarity.Color or Color3.new(1, 1, 1),
			rarity and rarity.SpotColor
		)
		Theme.label(face, {
			Position = UDim2.fromOffset(54, 6),
			Size = UDim2.new(1, -60, 0, 22),
			TextSize = 18,
			Text = cow.Name,
		})
		local mutation = mutationName(cow.Mutation)
		Theme.label(face, {
			Position = UDim2.fromOffset(54, 30),
			Size = UDim2.new(1, -60, 0, 18),
			Font = Theme.BodyFont,
			TextSize = 13,
			TextColor3 = mutation and (MUTATION_COLORS[cow.Mutation] or Colors.Gold) or Colors.SubText,
			Text = mutation and ("Mutation: %s"):format(mutation) or "keine Mutation",
			Outline = 1.5,
		})
		face.Activated:Connect(function()
			if not spinning then
				selectCow(cow)
			end
		end)
		cowButtons[cow.Id] = face
	end
end

local function showChoice(visible)
	keepHolder.Visible = visible
	replaceHolder.Visible = visible
	spinFace.Parent.Visible = not visible
end

-- Walze: läuft durch die Namen und bleibt beim Ergebnis stehen
local function spinAnimation(finalText, finalColor)
	local names = { "Niete" }
	for _, chance in ipairs(info.Chances) do
		table.insert(names, chance.Name)
	end
	local delayTime = 0.04
	for i = 1, 22 do
		result.Text = names[(i % #names) + 1]
		result.TextColor3 = Colors.SubText
		task.wait(delayTime)
		delayTime *= 1.12
	end
	result.Text = finalText
	result.TextColor3 = finalColor
	local scale = result:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = result
	scale.Scale = 1.4
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 }):Play()
end

-- die Mutations-Maschine, die am nächsten beim Spieler steht (höchstens 80 Studs weg)
local function nearestMachine()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	local best, bestDistance = nil, 80
	for _, item in ipairs(workspace:GetDescendants()) do
		if item.Name == "MutationMachine" and item:IsA("Model") then
			local distance = (item:GetPivot().Position - root.Position).Magnitude
			if distance < bestDistance then
				best, bestDistance = item, distance
			end
		end
	end
	return best
end

local function previewRoll()
	local roll = math.random() * 100
	local sum = 0
	for _, chance in ipairs(info.Chances) do
		sum += chance.Chance
		if roll < sum then
			return chance.Id
		end
	end
	return nil
end

spinFace.Activated:Connect(function()
	if spinning or not selected then
		return
	end
	if power() < (selected.Cost or 0) then
		flash(mutationStatus, ("Dir fehlen noch %s ⚡"):format(fmt((selected.Cost or 0) - power())), Colors.Orange)
		return
	end
	spinning = true
	spinApi.SetDisabled(true)
	local ok, answer
	if preview() then
		ok, answer =
			true, { Mutation = previewRoll(), Previous = selected.Mutation, NeedsChoice = selected.Mutation ~= nil }
	else
		ok, answer = invoke("RollMutation", selected.Id)
	end
	if not ok then
		spinning = false
		updateSpinButton()
		flash(mutationStatus, (type(answer) == "string" and answer) or "Geht gerade nicht.", Colors.Red)
		return
	end
	local name = mutationName(answer.Mutation)
	local machineModel = nearestMachine()
	if machineModel then
		MutationMachineBuilder.Flash(machineModel, nil) -- rattert los
	end
	spinAnimation(
		name and (name .. "!") or "Niete …",
		name and (MUTATION_COLORS[answer.Mutation] or Colors.Gold) or Colors.SubText
	)
	if machineModel then
		-- leuchtet in der Farbe des Ergebnisses (Niete: grau)
		MutationMachineBuilder.Flash(machineModel, MUTATION_COLORS[answer.Mutation] or Color3.fromRGB(150, 150, 150))
	end
	if answer.Mutation and answer.NeedsChoice and answer.Previous then
		flash(
			mutationStatus,
			("Deine Kuh hat schon %s. Behalten oder ersetzen?"):format(mutationName(answer.Previous)),
			Colors.Text
		)
		showChoice(true)
		return -- spinning bleibt, bis gewählt ist
	end
	spinning = false
	if preview() then
		flash(mutationStatus, "Vorschau: Das Ergebnis wird noch nicht gespeichert.", Colors.Orange)
	end
	refreshMutation()
end)

local function choose(keepNew)
	if selected and not preview() then
		invoke("ConfirmMutation", selected.Id, keepNew)
	end
	showChoice(false)
	spinning = false
	refreshMutation()
end
keepFace.Activated:Connect(function()
	choose(false)
end)
replaceFace.Activated:Connect(function()
	choose(true)
end)

function refreshMutation()
	info = preview() and PREVIEW_MUTATION or invoke("GetMutationInfo") or PREVIEW_MUTATION
	mutationPreview.Visible = preview()
	buildChances()
	buildCows()
	local pity, pityMax = info.Pity or 0, info.PityMax or 5
	pityBar.SetRatio(pity / pityMax)
	pityBar.SetText(("Pech-Schutz %d/%d – danach mindestens „Groß“"):format(pity, pityMax))
	-- Auswahl behalten (mit frischen Daten)
	local keep = selected and selected.Id
	selected = nil
	for _, cow in ipairs(info.Cows) do
		if cow.Id == keep then
			selectCow(cow)
		end
	end
	updateSpinButton()
end

------------------------------------------------------------------------
-- Öffnen
------------------------------------------------------------------------
local function open(page)
	if page == "Upgrades" then
		refreshUpgrades()
		upgradeWin:Open()
	elseif page == "Mutation" then
		showChoice(false)
		spinning = false
		refreshMutation()
		mutationWin:Open()
	end
end

Remotes.OpenShop.OnClientEvent:Connect(open)
UIBus.OpenPage.Event:Connect(open)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.U then
		if upgradeWin:IsOpen() then
			upgradeWin:Close()
		else
			open("Upgrades")
		end
	end
end)

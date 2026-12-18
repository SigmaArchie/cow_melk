-- AUTOMATISCH ERZEUGT von tools/make_machine.py – nicht von Hand ändern.
-- Größe (Size) und Mittelpunkt (Center, relativ zur Boden-Mitte der Maschine) jedes Teils
-- aus assets/MachineParts.rbxmx.
return {
	Parts = {
		Maschine_Gehaeuse = {
			Size = Vector3.new(4.0000, 2.9950, 3.1400),
			Center = Vector3.new(0.0000, 1.4975, -0.0200),
		},
		Maschine_Glas = { Size = Vector3.new(2.0000, 3.2000, 2.0000), Center = Vector3.new(0.0000, 4.6000, 0.2000) },
		Maschine_Fluessigkeit = {
			Size = Vector3.new(1.7000, 2.8200, 1.7000),
			Center = Vector3.new(0.0000, 4.4600, 0.2000),
		},
		Maschine_Spule = { Size = Vector3.new(2.4331, 3.2500, 2.3000), Center = Vector3.new(0.0000, 4.6250, 0.2000) },
		Maschine_Antenne = { Size = Vector3.new(0.4400, 1.6200, 0.4400), Center = Vector3.new(0.0000, 7.0100, 0.2000) },
		Maschine_Hebel = { Size = Vector3.new(0.5025, 1.4451, 0.5000), Center = Vector3.new(-2.2513, 2.2225, -0.3000) },
		Maschine_Knauf = { Size = Vector3.new(0.4000, 0.4000, 0.4000), Center = Vector3.new(-2.4400, 2.9500, -0.3000) },
		Maschine_Lampen = { Size = Vector3.new(2.1200, 0.3200, 0.3200), Center = Vector3.new(0.0000, 1.0500, -1.6200) },
		Maschine_Schild = { Size = Vector3.new(2.8000, 0.7000, 0.1200), Center = Vector3.new(0.0000, 1.9500, -1.6200) },
		Maschine_Rohr = { Size = Vector3.new(0.8200, 1.8300, 0.5600), Center = Vector3.new(2.2100, 0.9150, 0.4000) },
	},
	Order = {
		"Maschine_Gehaeuse",
		"Maschine_Glas",
		"Maschine_Fluessigkeit",
		"Maschine_Spule",
		"Maschine_Antenne",
		"Maschine_Hebel",
		"Maschine_Knauf",
		"Maschine_Lampen",
		"Maschine_Schild",
		"Maschine_Rohr",
	},
	Interact = Vector3.new(0.0000, 1.5000, -2.7000), -- vor dem Schild: dort steht der ProximityPrompt
}

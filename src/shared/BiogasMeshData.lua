-- AUTOMATISCH ERZEUGT von tools/make_biogas.py – nicht von Hand ändern.
-- Größe (Size) und Mittelpunkt (Center, relativ zur Boden-Mitte des Modells) jedes Teils
-- aus assets/BiogasParts.rbxmx. Models = welche Teile zu welchem Modell gehören.
return {
	Parts = {
		Biogas_Dach = { Size = Vector3.new(4.6596, 1.3359, 3.8000), Center = Vector3.new(5.2000, 3.8000, 2.2000) },
		Biogas_Haus = { Size = Vector3.new(4.0600, 3.2000, 3.3000), Center = Vector3.new(5.2000, 1.6000, 2.1800) },
		Biogas_Kuppel = { Size = Vector3.new(8.7000, 2.6087, 8.7000), Center = Vector3.new(-2.6000, 4.8456, 1.6000) },
		Biogas_Rohre = { Size = Vector3.new(4.7434, 5.6000, 7.9150), Center = Vector3.new(1.7683, 2.8000, -0.2175) },
		Biogas_Schild = { Size = Vector3.new(3.0000, 0.8000, 0.1500), Center = Vector3.new(5.2000, 3.0000, 0.5000) },
		Biogas_Tank = { Size = Vector3.new(9.0600, 4.2000, 9.1200), Center = Vector3.new(-2.6000, 2.1000, 1.5700) },
		Biogas_Trichter = { Size = Vector3.new(2.1213, 2.3500, 2.1213), Center = Vector3.new(1.2000, 1.1750, -4.6000) },
		Fladen_Mist = { Size = Vector3.new(1.6000, 0.8200, 1.5200), Center = Vector3.new(0.0000, 0.4100, 0.0000) },
		Karre_Gestell = { Size = Vector3.new(1.4312, 1.0954, 4.0853), Center = Vector3.new(0.0000, 0.5527, 0.4427) },
		Karre_Mist = { Size = Vector3.new(1.2000, 0.5812, 1.9000), Center = Vector3.new(0.0000, 0.9906, 0.0000) },
		Karre_Rad = { Size = Vector3.new(0.2283, 0.9000, 0.9000), Center = Vector3.new(0.0000, 0.4500, -1.5500) },
		Karre_Wanne = { Size = Vector3.new(1.3258, 0.9000, 2.0329), Center = Vector3.new(0.0000, 1.0000, 0.0000) },
	},
	Models = {
		Anlage = {
			"Biogas_Tank",
			"Biogas_Kuppel",
			"Biogas_Haus",
			"Biogas_Dach",
			"Biogas_Rohre",
			"Biogas_Trichter",
			"Biogas_Schild",
		},
		Fladen = { "Fladen_Mist" },
		Schubkarre = { "Karre_Wanne", "Karre_Gestell", "Karre_Rad", "Karre_Mist" },
	},
	Hopper = Vector3.new(1.2000, 2.3000, -4.6000), -- Mitte des Einfüll-Trichters (DepositPoint)
}

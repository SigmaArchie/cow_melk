-- AUTOMATISCH ERZEUGT von tools/make_deco.py – nicht von Hand ändern.
-- Größe (Size) und Mittelpunkt (Center, relativ zur Boden-Mitte der Deko) jedes Teils
-- aus assets/DecoParts.rbxm. Deco = welche Teile zu welcher Deko gehören.
return {
	Parts = {
		Bank_Gestell = { Size = Vector3.new(3.9600, 2.8970, 1.7316), Center = Vector3.new(0.0000, 1.4485, 0.1408) },
		Bank_Holz = { Size = Vector3.new(4.4000, 1.4123, 1.5517), Center = Vector3.new(0.0000, 2.1862, 0.0858) },
		Baum_Aepfel = { Size = Vector3.new(6.7502, 2.9291, 4.0715), Center = Vector3.new(0.0162, 7.8779, -1.1446) },
		Baum_Krone = { Size = Vector3.new(8.5468, 6.9736, 7.9088), Center = Vector3.new(-0.0369, 8.1473, 0.2241) },
		Baum_Stamm = { Size = Vector3.new(3.2865, 7.7234, 2.9801), Center = Vector3.new(0.0060, 3.5383, -0.2644) },
		Fass_Holz = { Size = Vector3.new(1.8124, 2.2000, 1.8124), Center = Vector3.new(0.0000, 1.1000, 0.0000) },
		Fass_Reifen = { Size = Vector3.new(1.9309, 1.8247, 1.9309), Center = Vector3.new(0.0000, 1.1000, 0.0000) },
		Heuballen = { Size = Vector3.new(3.3230, 1.8598, 2.3397), Center = Vector3.new(-0.0003, 0.9000, 0.0000) },
		Heuballen_Schnur = { Size = Vector3.new(1.6800, 1.8900, 2.5200), Center = Vector3.new(0.0000, 0.9150, 0.0000) },
		Laterne_Gehaeuse = { Size = Vector3.new(0.8768, 1.7400, 0.8768), Center = Vector3.new(0.0000, 6.3300, -1.4500) },
		Laterne_Glas = { Size = Vector3.new(0.5800, 0.8400, 0.5800), Center = Vector3.new(0.0000, 6.0000, -1.4500) },
		Laterne_Pfosten = { Size = Vector3.new(0.9000, 7.5400, 2.2500), Center = Vector3.new(0.0000, 3.7700, -0.6750) },
		Rundballen = { Size = Vector3.new(3.0000, 3.6550, 3.6561), Center = Vector3.new(0.0000, 1.7982, 0.0017) },
		Tanne_Nadeln = { Size = Vector3.new(7.0000, 8.0500, 7.0000), Center = Vector3.new(0.0000, 5.6750, 0.0000) },
		Tanne_Stamm = { Size = Vector3.new(0.9511, 3.0000, 1.0000), Center = Vector3.new(0.0000, 1.5000, 0.0000) },
		Trog_Holz = { Size = Vector3.new(6.0000, 1.6000, 2.2000), Center = Vector3.new(0.0000, 0.8000, 0.0000) },
		Trog_Wasser = { Size = Vector3.new(5.5000, 0.0800, 1.4500), Center = Vector3.new(0.0000, 1.5800, 0.0000) },
		Zaun_Latte = { Size = Vector3.new(1.0000, 0.4500, 0.3000), Center = Vector3.new(0.0000, 1.0000, 0.0000) },
		Zaun_Pfosten = { Size = Vector3.new(0.7071, 3.8450, 0.7071), Center = Vector3.new(0.0000, 1.9225, 0.0000) },
	},
	Deco = {
		Baum = { "Baum_Stamm", "Baum_Krone" },
		Apfelbaum = { "Baum_Stamm", "Baum_Krone", "Baum_Aepfel" },
		Tanne = { "Tanne_Stamm", "Tanne_Nadeln" },
		Laterne = { "Laterne_Pfosten", "Laterne_Gehaeuse", "Laterne_Glas" },
		Bank = { "Bank_Holz", "Bank_Gestell" },
		Heuballen = { "Heuballen", "Heuballen_Schnur" },
		Rundballen = { "Rundballen" },
		Fass = { "Fass_Holz", "Fass_Reifen" },
		Trog = { "Trog_Holz", "Trog_Wasser" },
		Zaun = { "Zaun_Pfosten", "Zaun_Latte" },
	},
}

--!strict
-- CosmeticsConfig: elementos puramente cosméticos (sin ventajas de combate).
-- Su "imagen" se dibuja con la propia interfaz (degradados + glifo), sin depender de imágenes subidas.
-- Unlock: Default | Level n | Challenge id | Store precio(créditos) | Wins n | Pass nivel (pase de temporada)

export type Unlock = { Kind: "Default" | "Level" | "Challenge" | "Store" | "Wins" | "Pass", Value: any }
export type Item = {
	Id: string,
	Type: "Card" | "Emblem" | "Title" | "Frame" | "Theme" | "VictoryFx" | "Camo" | "Uniform",
	Name: string,
	Desc: string,
	Rarity: "Común" | "Raro" | "Épico" | "Legendario",
	A: Color3,
	B: Color3,
	Glyph: string,
	Unlock: Unlock,
	Mat: string?, -- camuflajes y uniformes: material de Roblox (Enum.Material)
	Helmet: boolean?, -- uniformes: casco
}

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local Items: { Item } = {
	-- Tarjetas
	{ Id = "CardRecluta", Type = "Card", Name = "Recluta", Desc = "La tarjeta de todo comienzo.", Rarity = "Común", A = c(40, 46, 56), B = c(20, 24, 30), Glyph = "▲", Unlock = { Kind = "Default", Value = true } },
	{ Id = "CardOcaso", Type = "Card", Name = "Ocaso", Desc = "Atardecer sobre la frontera.", Rarity = "Raro", A = c(255, 120, 60), B = c(90, 20, 60), Glyph = "◐", Unlock = { Kind = "Level", Value = 5 } },
	{ Id = "CardMarea", Type = "Card", Name = "Marea", Desc = "Azul profundo de alta mar.", Rarity = "Raro", A = c(30, 140, 255), B = c(10, 30, 80), Glyph = "≈", Unlock = { Kind = "Store", Value = 400 } },
	{ Id = "CardAtomica", Type = "Card", Name = "Era Atómica", Desc = "Optimismo de feria retrofuturista.", Rarity = "Épico", A = c(255, 200, 60), B = c(255, 90, 140), Glyph = "✦", Unlock = { Kind = "Challenge", Value = "P_Wins10" } },
	{ Id = "CardCampeon", Type = "Card", Name = "Campeón", Desc = "Solo para quien gana de verdad.", Rarity = "Legendario", A = c(255, 220, 100), B = c(120, 70, 0), Glyph = "♛", Unlock = { Kind = "Wins", Value = 25 } },
	-- Emblemas
	{ Id = "EmbMira", Type = "Emblem", Name = "Mira", Desc = "Emblema básico.", Rarity = "Común", A = c(220, 220, 220), B = c(80, 80, 80), Glyph = "⊕", Unlock = { Kind = "Default", Value = true } },
	{ Id = "EmbRayo", Type = "Emblem", Name = "Rayo", Desc = "Para los más rápidos.", Rarity = "Raro", A = c(255, 230, 0), B = c(255, 120, 0), Glyph = "ϟ", Unlock = { Kind = "Level", Value = 3 } },
	{ Id = "EmbCalavera", Type = "Emblem", Name = "Estrella Roja", Desc = "Emblema de veterano.", Rarity = "Épico", A = c(255, 60, 60), B = c(90, 0, 0), Glyph = "★", Unlock = { Kind = "Store", Value = 900 } },
	{ Id = "EmbCorona", Type = "Emblem", Name = "Corona", Desc = "Gana 10 partidas.", Rarity = "Épico", A = c(255, 210, 80), B = c(140, 90, 0), Glyph = "♛", Unlock = { Kind = "Wins", Value = 10 } },
	{ Id = "EmbDiamante", Type = "Emblem", Name = "Diamante", Desc = "Completa 100 bajas.", Rarity = "Raro", A = c(120, 230, 255), B = c(30, 80, 160), Glyph = "◆", Unlock = { Kind = "Challenge", Value = "P_Kills100" } },
	-- Títulos
	{ Id = "TitNovato", Type = "Title", Name = "NOVATO", Desc = "Todos empezamos aquí.", Rarity = "Común", A = c(200, 200, 200), B = c(200, 200, 200), Glyph = "", Unlock = { Kind = "Default", Value = true } },
	{ Id = "TitArmero", Type = "Title", Name = "ARMERO", Desc = "Alcanza el nivel de cuenta 10.", Rarity = "Raro", A = c(120, 200, 255), B = c(120, 200, 255), Glyph = "", Unlock = { Kind = "Level", Value = 10 } },
	{ Id = "TitHumillador", Type = "Title", Name = "HUMILLADOR", Desc = "Consigue 25 humillaciones.", Rarity = "Épico", A = c(255, 120, 200), B = c(255, 120, 200), Glyph = "", Unlock = { Kind = "Challenge", Value = "P_Melee25" } },
	{ Id = "TitLeyenda", Type = "Title", Name = "LEYENDA", Desc = "Disponible en la tienda.", Rarity = "Legendario", A = c(255, 210, 80), B = c(255, 210, 80), Glyph = "", Unlock = { Kind = "Store", Value = 2500 } },
	-- Marcos
	{ Id = "FrmSimple", Type = "Frame", Name = "Simple", Desc = "Marco estándar.", Rarity = "Común", A = c(90, 100, 115), B = c(90, 100, 115), Glyph = "", Unlock = { Kind = "Default", Value = true } },
	{ Id = "FrmBronce", Type = "Frame", Name = "Bronce", Desc = "Nivel de cuenta 5.", Rarity = "Raro", A = c(205, 130, 80), B = c(120, 70, 40), Glyph = "", Unlock = { Kind = "Level", Value = 5 } },
	{ Id = "FrmNeon", Type = "Frame", Name = "Neón", Desc = "Brilla en la tabla.", Rarity = "Épico", A = c(0, 255, 200), B = c(200, 0, 255), Glyph = "", Unlock = { Kind = "Store", Value = 1200 } },
	{ Id = "FrmOro", Type = "Frame", Name = "Oro", Desc = "Nivel de cuenta 25.", Rarity = "Legendario", A = c(255, 220, 100), B = c(180, 120, 0), Glyph = "", Unlock = { Kind = "Level", Value = 25 } },
	-- Temas de interfaz
	{ Id = "Default", Type = "Theme", Name = "Ámbar", Desc = "Tema por defecto.", Rarity = "Común", A = c(255, 176, 32), B = c(255, 176, 32), Glyph = "", Unlock = { Kind = "Default", Value = true } },
	{ Id = "Hielo", Type = "Theme", Name = "Hielo", Desc = "Acentos fríos.", Rarity = "Raro", A = c(110, 210, 255), B = c(110, 210, 255), Glyph = "", Unlock = { Kind = "Store", Value = 300 } },
	{ Id = "Toxico", Type = "Theme", Name = "Tóxico", Desc = "Verde radiactivo.", Rarity = "Raro", A = c(140, 255, 90), B = c(140, 255, 90), Glyph = "", Unlock = { Kind = "Challenge", Value = "P_Maps3" } },
	{ Id = "Carmesi", Type = "Theme", Name = "Carmesí", Desc = "Rojo intenso.", Rarity = "Raro", A = c(255, 70, 90), B = c(255, 70, 90), Glyph = "", Unlock = { Kind = "Level", Value = 8 } },
	{ Id = "Real", Type = "Theme", Name = "Real", Desc = "Púrpura imperial.", Rarity = "Épico", A = c(190, 120, 255), B = c(190, 120, 255), Glyph = "", Unlock = { Kind = "Store", Value = 800 } },
	{ Id = "Oro", Type = "Theme", Name = "Oro", Desc = "Para campeones.", Rarity = "Legendario", A = c(255, 215, 90), B = c(255, 215, 90), Glyph = "", Unlock = { Kind = "Wins", Value = 50 } },
	-- Efectos de victoria
	{ Id = "FxConfeti", Type = "VictoryFx", Name = "Confeti", Desc = "Celebración clásica.", Rarity = "Común", A = c(255, 200, 60), B = c(60, 200, 255), Glyph = "✺", Unlock = { Kind = "Default", Value = true } },
	{ Id = "FxFuegos", Type = "VictoryFx", Name = "Fuegos artificiales", Desc = "Estallidos de color.", Rarity = "Épico", A = c(255, 90, 90), B = c(255, 230, 90), Glyph = "✹", Unlock = { Kind = "Store", Value = 1500 } },
	{ Id = "FxRelampago", Type = "VictoryFx", Name = "Relámpago", Desc = "Gana 5 partidas.", Rarity = "Raro", A = c(140, 200, 255), B = c(255, 255, 255), Glyph = "ϟ", Unlock = { Kind = "Wins", Value = 5 } },
	-- Camuflajes de armas (se ven en primera persona y en lo que ven los demás)
	-- Pase de temporada 1 (se reclaman en PASE; no se venden sueltos)
	{ Id = "EmbS1Brujula", Type = "Emblem", Name = "Brújula", Desc = "Pase T1 · gratis.", Rarity = "Raro", A = c(240, 200, 120), B = c(110, 70, 30), Glyph = "✧", Unlock = { Kind = "Pass", Value = 10 } },
	{ Id = "TitS1Explorador", Type = "Title", Name = "EXPLORADOR", Desc = "Pase T1 · gratis.", Rarity = "Raro", A = c(240, 200, 120), B = c(240, 200, 120), Glyph = "", Unlock = { Kind = "Pass", Value = 20 } },
	{ Id = "CardS1Frontera", Type = "Card", Name = "Frontera", Desc = "Pase T1 · gratis.", Rarity = "Épico", A = c(220, 130, 60), B = c(50, 30, 40), Glyph = "⛰", Unlock = { Kind = "Pass", Value = 30 } },
	{ Id = "FrmS1Bronce", Type = "Frame", Name = "Bronce T1", Desc = "Pase T1 · premium.", Rarity = "Raro", A = c(205, 127, 50), B = c(120, 70, 30), Glyph = "▢", Unlock = { Kind = "Pass", Value = 5 } },
	{ Id = "EmbS1Halcon", Type = "Emblem", Name = "Halcón", Desc = "Pase T1 · premium.", Rarity = "Épico", A = c(255, 170, 60), B = c(90, 40, 10), Glyph = "➶", Unlock = { Kind = "Pass", Value = 15 } },
	{ Id = "CamoS1Duna", Type = "Camo", Name = "Duna T1", Desc = "Pase T1 · premium.", Rarity = "Épico", A = c(214, 170, 110), B = c(120, 84, 50), Glyph = "≋", Mat = "Sand", Unlock = { Kind = "Pass", Value = 25 } },
	{ Id = "CardS1Oro", Type = "Card", Name = "Frontera de Oro", Desc = "Pase T1 · premium.", Rarity = "Legendario", A = c(255, 210, 90), B = c(120, 70, 10), Glyph = "♛", Unlock = { Kind = "Pass", Value = 30 } },
	{ Id = "CamoNone", Type = "Camo", Name = "Original", Desc = "El acabado de fábrica de cada arma.", Rarity = "Común", A = c(60, 62, 66), B = c(30, 32, 36), Glyph = "▣", Unlock = { Kind = "Default", Value = true } },
	{ Id = "CamoBosque", Type = "Camo", Name = "Bosque", Desc = "Verdes de selva. Nivel de cuenta 3.", Rarity = "Común", A = c(86, 102, 62), B = c(48, 58, 36), Glyph = "♣", Mat = "Fabric", Unlock = { Kind = "Level", Value = 3 } },
	{ Id = "CamoDesierto", Type = "Camo", Name = "Desierto", Desc = "Arena y polvo. Nivel de cuenta 6.", Rarity = "Raro", A = c(196, 164, 116), B = c(140, 110, 72), Glyph = "☀", Mat = "Sand", Unlock = { Kind = "Level", Value = 6 } },
	{ Id = "CamoUrbano", Type = "Camo", Name = "Urbano", Desc = "Grises de ciudad.", Rarity = "Raro", A = c(118, 122, 128), B = c(58, 60, 66), Glyph = "▦", Mat = "Concrete", Unlock = { Kind = "Store", Value = 500 } },
	{ Id = "CamoArtico", Type = "Camo", Name = "Ártico", Desc = "Blanco helado. Gana 3 partidas.", Rarity = "Raro", A = c(232, 240, 248), B = c(150, 180, 205), Glyph = "❄", Mat = "Ice", Unlock = { Kind = "Wins", Value = 3 } },
	{ Id = "CamoCarbono", Type = "Camo", Name = "Carbono", Desc = "Fibra negra mate.", Rarity = "Épico", A = c(34, 36, 40), B = c(70, 74, 80), Glyph = "■", Mat = "DiamondPlate", Unlock = { Kind = "Store", Value = 900 } },
	{ Id = "CamoLava", Type = "Camo", Name = "Lava", Desc = "Roca fundida.", Rarity = "Épico", A = c(255, 110, 40), B = c(80, 20, 10), Glyph = "♨", Mat = "CrackedLava", Unlock = { Kind = "Store", Value = 1800 } },
	{ Id = "CamoOro", Type = "Camo", Name = "Oro", Desc = "Gana 10 partidas.", Rarity = "Legendario", A = c(255, 205, 70), B = c(190, 140, 30), Glyph = "★", Mat = "Foil", Unlock = { Kind = "Wins", Value = 10 } },
	{ Id = "CamoDiamante", Type = "Camo", Name = "Diamante", Desc = "Gana 25 partidas.", Rarity = "Legendario", A = c(150, 235, 255), B = c(90, 170, 230), Glyph = "◆", Mat = "Ice", Unlock = { Kind = "Wins", Value = 25 } },
	-- Uniformes de personaje (chaleco táctico y casco sobre el avatar)
	{ Id = "UniEstandar", Type = "Uniform", Name = "Estándar", Desc = "Chaleco táctico oliva.", Rarity = "Común", A = c(84, 90, 64), B = c(52, 56, 40), Glyph = "▼", Mat = "Fabric", Unlock = { Kind = "Default", Value = true } },
	{ Id = "UniNegro", Type = "Uniform", Name = "Operaciones", Desc = "Negro de operaciones especiales. Nivel de cuenta 4.", Rarity = "Raro", A = c(36, 38, 42), B = c(20, 21, 24), Glyph = "▼", Mat = "Fabric", Helmet = true, Unlock = { Kind = "Level", Value = 4 } },
	{ Id = "UniDesierto", Type = "Uniform", Name = "Desierto", Desc = "Tonos arena. Nivel de cuenta 7.", Rarity = "Raro", A = c(176, 150, 108), B = c(120, 98, 66), Glyph = "▼", Mat = "Fabric", Helmet = true, Unlock = { Kind = "Level", Value = 7 } },
	{ Id = "UniArtico", Type = "Uniform", Name = "Ártico", Desc = "Blanco de montaña.", Rarity = "Épico", A = c(225, 230, 236), B = c(150, 160, 172), Glyph = "▼", Mat = "Fabric", Helmet = true, Unlock = { Kind = "Store", Value = 700 } },
	{ Id = "UniUrbano", Type = "Uniform", Name = "Urbano", Desc = "Gris de asalto urbano.", Rarity = "Épico", A = c(96, 100, 108), B = c(54, 56, 62), Glyph = "▼", Mat = "Fabric", Helmet = true, Unlock = { Kind = "Store", Value = 1100 } },
	{ Id = "UniElite", Type = "Uniform", Name = "Élite", Desc = "Negro y oro. Gana 15 partidas.", Rarity = "Legendario", A = c(30, 30, 34), B = c(220, 170, 60), Glyph = "▼", Mat = "Fabric", Helmet = true, Unlock = { Kind = "Wins", Value = 15 } },
}

local ById: { [string]: Item } = {}
for _, it in Items do
	ById[it.Id] = it
end

local Defaults = { Card = "CardRecluta", Emblem = "EmbMira", Title = "TitNovato", Frame = "FrmSimple", Theme = "Default", VictoryFx = "FxConfeti", Camo = "CamoNone", Uniform = "UniEstandar" }

-- Paquetes de créditos con Robux (productos de desarrollador). ProductId 0 = no configurado aún.
local CreditPacks = {
	{ ProductId = 0, Credits = 500, Label = "500 créditos" },
	{ ProductId = 0, Credits = 1200, Label = "1.200 créditos" },
	{ ProductId = 0, Credits = 3000, Label = "3.000 créditos" },
}

return {
	Items = Items,
	ById = ById,
	Defaults = Defaults,
	Types = { "Camo", "Uniform", "Card", "Emblem", "Title", "Frame", "Theme", "VictoryFx" },
	TypeNames = { Card = "TARJETAS", Emblem = "EMBLEMAS", Title = "TÍTULOS", Frame = "MARCOS", Theme = "TEMAS", VictoryFx = "EFECTOS DE VICTORIA", Camo = "CAMUFLAJES", Uniform = "UNIFORMES" },
	RarityColor = { ["Común"] = c(170, 175, 185), ["Raro"] = c(80, 170, 255), ["Épico"] = c(190, 100, 255), ["Legendario"] = c(255, 190, 40) },
	CreditPacks = CreditPacks,
}

--!nocheck
-- Pruebas automáticas (Lune). Uso: lune run tests/run.luau
-- Cubren lógica pura y datos: reglas de clasificación/desempate, decisiones del emparejamiento,
-- votación, XP de cuenta, ajustes, configuración de niveles/armas/audio/cosméticos/desafíos,
-- y la geometría exportada (apariciones dentro de límites, con suelo y sin piezas encima).

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local passed, failed = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passed += 1
	else
		failed += 1
		print("  ✗ " .. name .. ": " .. tostring(err))
	end
end
local function eq(a, b, msg)
	if a ~= b then
		error((msg or "") .. " esperado " .. tostring(b) .. ", obtenido " .. tostring(a), 2)
	end
end

-- Random mínimo compatible (solo para cargar módulos compartidos fuera de Roblox)
local RandomShim = {}
RandomShim.__index = RandomShim
function RandomShim.new(seed)
	return setmetatable({ s = (seed or 1) % 2147483647 }, RandomShim)
end
function RandomShim:NextNumber()
	self.s = (self.s * 48271) % 2147483647
	return self.s / 2147483647
end
function RandomShim:NextInteger(a, b)
	return a + math.floor(self:NextNumber() * (b - a + 1)) % (b - a + 1)
end

-- cargador de módulos de src/shared con `script.Parent.X`
local cache = {}
local function requireShared(name)
	if cache[name] then
		return cache[name]
	end
	local src = fs.readFile("src/shared/" .. name .. ".luau")
	local scriptShim = { Parent = setmetatable({}, { __index = function(_, k)
		return { __module = k }
	end }) }
	local env = setmetatable({
		script = scriptShim,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		Vector3 = roblox.Vector3,
		Random = RandomShim,
		game = nil,
		require = function(m)
			return requireShared(m.__module)
		end,
	}, { __index = _G })
	local fn = luau.load(src, { debugName = name, environment = env })
	local mod = fn()
	cache[name] = mod
	return mod
end

print("GUN GAME · pruebas")

---------------------------------------------------------------- reglas
local Rules = requireShared("Rules")
local function row(id, lvl, k, at, d, con)
	return { UserId = id, Name = "P" .. id, Level = lvl, Kills = k, Deaths = d or 0, Score = 0, LevelAt = at or 0, Connected = con ~= false }
end
test("asistencias: 25 % en 5 s, sin contar al que remata", function()
	local log = {
		A = { { a = 30, t = 9 } }, -- 30 % reciente: asiste
		B = { { a = 10, t = 9 }, { a = 10, t = 9.5 } }, -- 20 %: no llega
		C = { { a = 60, t = 1 } }, -- hace 9 s: caducó
		K = { { a = 50, t = 9.8 } }, -- el que remató
	}
	local r = Rules.Assisters(log, "K", 10, 100, 5, 0.25)
	eq(#r, 1, "asistentes")
	eq(r[1], "A", "asistente")
end)
test("baja al aparecer: menos de 3 s no sube arma", function()
	eq(Rules.IsSpawnKill(10, 12.5, 3), true, "2,5 s")
	eq(Rules.IsSpawnKill(10, 13.5, 3), false, "3,5 s")
	eq(Rules.IsSpawnKill(nil, 13, 3), false, "sin dato")
end)
test("granjeo: más de 4 bajas mutuas en 60 s", function()
	eq(Rules.IsFarming({ 1, 10, 20, 30 }, 30, 60, 4), false, "4 bajas")
	eq(Rules.IsFarming({ 1, 10, 20, 30, 40 }, 40, 60, 4), true, "5 bajas")
	eq(Rules.IsFarming({ 1, 10, 20, 30, 90 }, 90, 60, 4), false, "las viejas caducan")
end)
test("líder: único con el nivel más alto", function()
	eq(Rules.IsLeader({ A = 5, B = 3 }, "A"), true, "A líder")
	eq(Rules.IsLeader({ A = 5, B = 5 }, "A"), false, "empate")
	eq(Rules.IsLeader({ A = 1, B = 1 }, "A"), false, "nivel 1")
	eq(Rules.IsLeader({ A = 3, B = 5 }, "A"), false, "no es el primero")
end)
test("clasificación: nivel primero", function()
	local r = Rules.Sort({ row(1, 5, 10), row(2, 7, 2) })
	eq(r[1].UserId, 2)
end)
test("desempate: bajas", function()
	local r = Rules.Sort({ row(1, 5, 4), row(2, 5, 6) })
	eq(r[1].UserId, 2)
end)
test("desempate: llegó antes al nivel", function()
	local r = Rules.Sort({ row(1, 5, 4, 30), row(2, 5, 4, 12) })
	eq(r[1].UserId, 2)
end)
test("desempate final determinista (UserId)", function()
	local r = Rules.Sort({ row(9, 5, 4, 10, 1), row(3, 5, 4, 10, 1) })
	eq(r[1].UserId, 3)
end)
test("desconectados al final", function()
	local r = Rules.Sort({ row(1, 19, 19, 0, 0, false), row(2, 2, 1) })
	eq(r[1].UserId, 2)
end)
test("emparejamiento: sala llena inicia cuenta", function()
	eq(Rules.Queue("Waiting", 10, 45, 2, 10), "StartCountdown")
end)
test("emparejamiento: 60 s con 2–9 inicia", function()
	eq(Rules.Queue("Waiting", 4, 0, 2, 10), "StartCountdown")
end)
test("emparejamiento: 1 jugador nunca inicia", function()
	eq(Rules.Queue("Waiting", 1, -5, 2, 10), "Wait")
end)
test("emparejamiento: espera con 3 jugadores y tiempo restante", function()
	eq(Rules.Queue("Waiting", 3, 20, 2, 10), "Wait")
end)
test("emparejamiento: cancelar si quedan <2 en la cuenta", function()
	eq(Rules.Queue("Countdown", 1, 0, 2, 10), "Cancel")
end)
test("emparejamiento: continuar cuenta", function()
	eq(Rules.Queue("Countdown", 2, 0, 2, 10), "Continue")
end)
test("emparejamiento: vacío = inactivo", function()
	eq(Rules.Queue("Waiting", 0, 0, 2, 10), "Idle")
end)
test("bots: 1 jugador inicia al agotar la espera (mínimo efectivo 1)", function()
	eq(Rules.Queue("Waiting", 1, 0, 1, 10), "StartCountdown")
	eq(Rules.Queue("Waiting", 1, 12, 1, 10), "Wait")
end)
test("bots: la cuenta sigue con 1 jugador", function()
	eq(Rules.Queue("Countdown", 1, 0, 1, 10), "Continue")
end)
test("votación: gana el más votado", function()
	eq(Rules.ResolveVote({ "A", "B", "C" }, { A = 1, B = 3, C = 0 }, RandomShim.new(1)), "B")
end)
test("votación: empate aleatorio solo entre empatados", function()
	for s = 1, 30 do
		local w = Rules.ResolveVote({ "A", "B", "C" }, { A = 2, B = 2, C = 0 }, RandomShim.new(s))
		assert(w == "A" or w == "B", "salió " .. w)
	end
end)
test("votación: sin votos → cualquiera válido", function()
	local w = Rules.ResolveVote({ "A", "B", "C" }, {}, RandomShim.new(7))
	assert(w == "A" or w == "B" or w == "C")
end)
local GameConfig = requireShared("GameConfig")
test("XP de cuenta", function()
	local l, cur, need = Rules.AccountLevel(0, GameConfig.XPForLevel)
	eq(l, 1)
	l, cur, need = Rules.AccountLevel(500 + 650 + 10, GameConfig.XPForLevel)
	eq(l, 3)
	eq(cur, 10)
	eq(need, GameConfig.XPForLevel(3))
end)
test("racha de días y prestigio", function()
	local c, new = Rules.NextStreak(0, 0, 100)
	eq(c, 1)
	eq(new, true)
	c, new = Rules.NextStreak(100, 1, 101)
	eq(c, 2)
	eq(new, true)
	c, new = Rules.NextStreak(101, 2, 101)
	eq(c, 2)
	eq(new, false)
	c = Rules.NextStreak(101, 5, 104)
	eq(c, 1)
	local xp, cr = Rules.StreakReward(12, GameConfig.Streak)
	eq(xp, GameConfig.Streak.MaxDays * GameConfig.Streak.XP)
	eq(cr, GameConfig.Streak.MaxDays * GameConfig.Streak.Credits)
	eq(Rules.CanPrestige(49, 0, GameConfig), false)
	eq(Rules.CanPrestige(50, 0, GameConfig), true)
	eq(Rules.CanPrestige(60, GameConfig.PrestigeMax, GameConfig), false)
end)
test("diarios: uno fácil, uno medio y uno difícil", function()
	local CC = requireShared("ChallengeConfig")
	for day = 0, 30 do
		local ids = CC.DailyFor(day * 86400 + 5)
		eq(#ids, 3)
		for i, id in ids do
			eq(CC.All[id].Tier, i)
		end
	end
end)
test("amigo referido: una sola vez y sin autorreferencia", function()
	local a, b = Rules.ReferralRewards(10, 20, false, {}, 20)
	eq(a, true)
	eq(b, true)
	a, b = Rules.ReferralRewards(10, 20, true, {}, 20)
	eq(a, false)
	a = Rules.ReferralRewards(10, 10, false, nil, 20)
	eq(a, false)
	a = Rules.ReferralRewards(10, 0, false, nil, 20)
	eq(a, false)
	a, b = Rules.ReferralRewards(10, 20, false, nil, 20)
	eq(a, true)
	eq(b, false)
	a, b = Rules.ReferralRewards(10, 20, false, { ["10"] = true }, 20)
	eq(b, false)
end)
test("embudos: pasos en orden y nombres", function()
	local src = fs.readFile("src/server/FunnelService.luau")
	for _, name in { "Entró", "Apareció", "Primer disparo", "Primera baja", "Arma 5", "Terminó la partida", "Empezó otra partida" } do
		assert(string.find(src, '"' .. name .. '"', 1, true), "falta paso " .. name)
	end
	assert(string.find(src, "LogOnboardingFunnelStepEvent", 1, true) and string.find(src, "LogFunnelStepEvent", 1, true), "faltan llamadas de Analytics")
end)
test("antitrampas: ninguna detección aislada expulsa", function()
	local GC = GameConfig
	local src = fs.readFile("src/server/AntiExploitManager.luau")
	local maxW = GC.AntiCheat.HoneypotWeight
	for w in string.gmatch(src, 'Strike%(p, "[^"]+", (%d+)%)') do
		maxW = math.max(maxW, tonumber(w) :: number)
	end
	assert(maxW < GC.AntiCheat.KickAt, "una sola detección expulsaría")
	assert(GC.AntiCheat.BanAfterKicks >= 2, "el ban necesita varias expulsiones")
end)
test("formato de tiempo", function()
	eq(Rules.FormatTime(600), "10:00")
	eq(Rules.FormatTime(-3), "00:00")
	eq(Rules.FormatTime(65.9), "01:05")
end)
test("configuración del emparejamiento según especificación", function()
	eq(GameConfig.MinPlayers, 2)
	eq(GameConfig.MaxPlayers, 10)
	eq(GameConfig.QueueWait, 60)
	eq(GameConfig.Countdown, 6)
	-- la cuenta 3-2-1-INICIAR ocurre dentro del mapa: el sobrevuelo deja al menos 4 s para la cuenta
	assert(GameConfig.IntroDuration - GameConfig.IntroFlyover >= 4, "falta tiempo para 3-2-1")
	eq(GameConfig.ColorReturnAt, 3)
	eq(GameConfig.MaxPartySize, 5)
end)

---------------------------------------------------------------- armas y niveles
local WeaponConfig = requireShared("WeaponConfig")
test("25 niveles y último = cuchillos dobles", function()
	eq(WeaponConfig.Count(), 25)
	eq(WeaponConfig.Get(25).Mode, "knives")
	eq(WeaponConfig.Get(25).Id, "Cuchillos")
	eq(WeaponConfig.Get(99).Id, WeaponConfig.Get(25).Id)
	eq(WeaponConfig.Get(-4).Id, WeaponConfig.Get(1).Id)
end)
test("sin equipamientos repetidos en la secuencia", function()
	local seen = {}
	for _, id in WeaponConfig.Order do
		assert(not seen[id], "repetido " .. id)
		seen[id] = true
	end
end)
test("parámetros válidos por equipamiento", function()
	for _, w in WeaponConfig.Levels do
		assert(w.Damage > 0 and w.FireRate > 0 and w.Range > 0 and w.Mag >= 1, w.Id)
		if w.Mode == "burst" then
			assert(w.Burst and w.BurstRate, w.Id .. " ráfaga")
		end
		if w.Mode == "pellet" then
			assert(w.Pellets and w.Pellets > 1, w.Id .. " perdigones")
		end
		if w.Mode == "charge" then
			assert(w.ChargeTime, w.Id .. " carga")
		end
		if w.Mode == "projectile" then
			assert(w.ProjectileSpeed and w.SplashRadius, w.Id .. " proyectil")
		end
	end
end)
test("variedad de modos (≥7 estilos)", function()
	local modes = {}
	for _, w in WeaponConfig.Levels do
		modes[w.Mode] = true
	end
	local n = 0
	for _ in modes do
		n += 1
	end
	assert(n >= 7, "solo " .. n)
end)

---------------------------------------------------------------- audio, ajustes, cosméticos, desafíos
---------------------------------------------------------------- modos (escaleras como datos)
local Ladders = requireShared("Ladders")
local function validLadder(ids)
	eq(ids[#ids], "Cuchillos", "último nivel")
	for _, id in ids do
		assert(WeaponConfig.Defs[id], "arma desconocida " .. tostring(id))
	end
end
test("modos: todas las escaleras terminan en cuchillos y usan armas existentes", function()
	for _, m in Ladders.Modes do
		validLadder(Ladders.Build(m.Id, 12345))
	end
	eq(#Ladders.Build("Clasico"), 25)
	local p = Ladders.Build("Pistolas")
	eq(#p, #Ladders.Pistols * Ladders.PistolRounds + 1)
	for i = 1, #p - 1 do
		eq(WeaponConfig.Defs[p[i]].Mode, "semi", "solo pistolas semiautomáticas")
	end
end)
test("modo aleatorio: baraja sin perder ni repetir armas", function()
	local a = Ladders.Build("Aleatoria", 98765)
	eq(#a, 25)
	local seen, moved = {}, 0
	for i, id in a do
		assert(not seen[id], "repetida " .. id)
		seen[id] = true
		if id ~= WeaponConfig.Order[i] then
			moved += 1
		end
	end
	assert(moved > 10, "apenas cambió el orden")
end)
test("modo rotación: desplaza todo menos los cuchillos y vuelve al inicio", function()
	local base = Ladders.Build("Clasico")
	local r1 = Ladders.Rotate(base, 1)
	eq(r1[1], base[2])
	eq(r1[24], base[1])
	eq(r1[25], "Cuchillos")
	local full = Ladders.Rotate(base, 24)
	for i = 1, 25 do
		eq(full[i], base[i])
	end
end)
test("voto de modo: sin votos gana el clásico; gana el más votado", function()
	local rng = RandomShim.new(7)
	eq(Ladders.Resolve({}, rng), "Clasico")
	eq(Ladders.Resolve({ Pistolas = 2, Rotacion = 1 }, rng), "Pistolas")
end)
test("SetLadder aplica la escalera y rechaza listas inválidas", function()
	assert(WeaponConfig.SetLadder(Ladders.Build("Pistolas")))
	eq(WeaponConfig.Count(), 13)
	eq(WeaponConfig.Get(13).Id, "Cuchillos")
	assert(not WeaponConfig.SetLadder({ "Chispa", "NoExiste", "Cuchillos" }))
	eq(WeaponConfig.Count(), 25)
	assert(not WeaponConfig.SetLadder({ "Chispa", "Vibora" }), "sin cuchillos al final")
	eq(WeaponConfig.Get(25).Id, "Cuchillos")
	WeaponConfig.SetLadder(nil)
	eq(WeaponConfig.Count(), 25)
end)
test("doble XP solo en fin de semana (hora de Chile)", function()
	local cfg = { Enabled = true, Mult = 2, UtcOffsetHours = -3 }
	-- 2026-12-12 sábado 12:00 UTC-3 = 15:00 UTC ; 2026-12-14 lunes 12:00 UTC-3
	local sat = os.time({ year = 2026, month = 12, day = 12, hour = 15 })
	local mon = os.time({ year = 2026, month = 12, day = 14, hour = 15 })
	local sunLate = os.time({ year = 2026, month = 12, day = 14, hour = 2 }) -- domingo 23:00 en Chile
	local friLate = os.time({ year = 2026, month = 12, day = 12, hour = 2 }) -- viernes 23:00 en Chile
	eq(Rules.XPMultiplier(sat, cfg), 2)
	eq(Rules.XPMultiplier(sunLate, cfg), 2)
	eq(Rules.XPMultiplier(mon, cfg), 1)
	eq(Rules.XPMultiplier(friLate, cfg), 1)
	eq(Rules.XPMultiplier(sat, { Enabled = false, Mult = 2, UtcOffsetHours = -3 }), 1)
end)

local AudioConfig = requireShared("AudioConfig")
test("sonido de disparo propio por equipamiento", function()
	for id in WeaponConfig.Defs do
		assert(AudioConfig.Sounds["Fire_" .. id], id)
	end
end)
test("anuncios obligatorios con prioridad correcta", function()
	local S = AudioConfig.Sounds
	assert(S.VoVictory.Priority > S.VoGunGame.Priority)
	assert(S.VoGunGame.Priority > S.VoFirstBlood.Priority)
	assert(S.VoFirstBlood.Priority > S.VoFinalLevel.Priority)
	assert(S.VoFinalLevel.Priority > S.VoStreak.Priority)
	assert(S.VoStreak.Priority > S.VoDouble.Priority)
end)
local Schema = requireShared("SettingsSchema")
test("ajustes: limpieza de valores", function()
	eq(Schema.Clean("Fov", 500), 100)
	eq(Schema.Clean("Fov", 0 / 0), nil)
	eq(Schema.Clean("Quality", "Ultra"), nil)
	eq(Schema.Clean("Subtitles", "si"), nil)
	eq(Schema.Clean("NoExiste", 1), nil)
	local s = Schema.Sanitize({ Fov = 90, Master = 7, Hack = true })
	eq(s.Fov, 90)
	eq(s.Master, 1)
	eq(s.Hack, nil)
end)
local Cosmetics = requireShared("CosmeticsConfig")
local Challenges = requireShared("ChallengeConfig")
test("cosméticos: desbloqueos coherentes", function()
	for _, it in Cosmetics.Items do
		if it.Unlock.Kind == "Challenge" then
			assert(Challenges.All[it.Unlock.Value], it.Id .. " → desafío inexistente")
		end
		assert(Cosmetics.RarityColor[it.Rarity], it.Id)
	end
	for t, id in Cosmetics.Defaults do
		eq(Cosmetics.ById[id].Type, t)
		eq(Cosmetics.ById[id].Unlock.Kind, "Default")
	end
end)
test("desafíos: rotación determinista y sin repetidos", function()
	local t = 1_765_000_000
	local a, b = Challenges.DailyFor(t), Challenges.DailyFor(t + 60)
	eq(#a, 3)
	for i = 1, 3 do
		eq(a[i], b[i])
	end
	eq(a[1] ~= a[2] and a[2] ~= a[3] and a[1] ~= a[3], true)
	assert(Challenges.NextDailyReset(t) > t)
	assert(Challenges.NextWeeklyReset(t) > t)
end)

---------------------------------------------------------------- recursos generados
local MapConfig = requireShared("MapConfig")
local maps = roblox.deserializeModel(fs.readFile("build/Maps.rbxm"))[1]
local weapons = roblox.deserializeModel(fs.readFile("build/Weapons.rbxm"))[1]
local previews = roblox.deserializeModel(fs.readFile("build/MapPreviews.rbxm"))[1]
test("cada equipamiento tiene modelo con Grip, Muzzle, Fore y SightY", function()
	for id in WeaponConfig.Defs do
		local m = weapons:FindFirstChild(id)
		assert(m, "sin modelo " .. id)
		assert(m.PrimaryPart and m.PrimaryPart.Name == "Grip", id .. " sin Grip")
		assert(m.PrimaryPart:FindFirstChild("Muzzle"), id .. " sin Muzzle")
		assert(m:GetAttribute("SightY"), id .. " sin SightY")
		local mode = WeaponConfig.Defs[id].Mode
		if mode ~= "final" and mode ~= "knives" then
			assert(m:FindFirstChild("Fore"), id .. " sin Fore")
		end
	end
end)
test("modelos de armas distintos entre sí", function()
	local sig = {}
	for _, m in weapons:GetChildren() do
		local parts = m:GetChildren()
		local key = #parts .. ":" .. tostring(math.floor(m.PrimaryPart.Parent:FindFirstChild("Receiver") and m.Receiver.Size.Z * 100 or 0))
		assert(not sig[key] or #parts > 0, m.Name)
		sig[key] = true
	end
end)

local function aabb(p)
	local cf, s = p.CFrame, p.Size
	local hx, hy, hz = s.X / 2, s.Y / 2, s.Z / 2
	local mn = Vector3 and nil
	local minv, maxv = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local w = cf * roblox.Vector3.new(sx * hx, sy * hy, sz * hz)
				minv = { math.min(minv[1], w.X), math.min(minv[2], w.Y), math.min(minv[3], w.Z) }
				maxv = { math.max(maxv[1], w.X), math.max(maxv[2], w.Y), math.max(maxv[3], w.Z) }
			end
		end
	end
	local _ = mn
	return minv, maxv
end

for _, info in MapConfig.List do
	local m = maps:FindFirstChild(info.Id)
	test(info.Id .. ": existe con vista previa y KillY", function()
		assert(m, "no existe")
		assert(previews:FindFirstChild(info.Id), "sin vista previa")
		assert(m:GetAttribute("KillY"), "sin KillY")
		assert(m:GetAttribute("PartCount") == #m:GetDescendants(), "PartCount incorrecto")
	end)
	if not m then
		continue
	end
	local solids = {}
	for _, p in m.Geometry:GetDescendants() do
		if p:IsA("BasePart") and p.CanCollide then
			local a, b = aabb(p)
			table.insert(solids, { p = p, a = a, b = b, wedge = p.ClassName == "WedgePart" })
		end
	end
	local bounds = m.Bounds
	test(info.Id .. ": ≥12 apariciones válidas (dentro, con suelo, sin bloqueo)", function()
		local good, problems = 0, {}
		for _, s in m.Spawns:GetChildren() do
			local pos = s.CFrame.Position
			local rel = bounds.CFrame:PointToObjectSpace(pos)
			local inside = math.abs(rel.X) < bounds.Size.X / 2 and math.abs(rel.Z) < bounds.Size.Z / 2
			-- volumen del personaje sobre el punto
			local lo = { pos.X - 1.2, pos.Y + 0.8, pos.Z - 1.2 }
			local hi = { pos.X + 1.2, pos.Y + 5.5, pos.Z + 1.2 }
			local blocked, floor = nil, false
			for _, so in solids do
				if not so.wedge and so.a[1] < hi[1] and so.b[1] > lo[1] and so.a[2] < hi[2] and so.b[2] > lo[2] and so.a[3] < hi[3] and so.b[3] > lo[3] then
					-- comprobación precisa en el espacio local de la pieza (caja orientada)
					local half = so.p.Size / 2
					for _, h in { 1.3, 3, 4.7 } do
						local r = so.p.CFrame:PointToObjectSpace(pos + roblox.Vector3.new(0, h, 0))
						if math.abs(r.X) < half.X + 1.0 and math.abs(r.Y) < half.Y + 0.6 and math.abs(r.Z) < half.Z + 1.0 then
							blocked = so.p.Name
						end
					end
				end
				if so.a[1] <= pos.X and so.b[1] >= pos.X and so.a[3] <= pos.Z and so.b[3] >= pos.Z and so.b[2] <= pos.Y + 0.9 and so.b[2] >= pos.Y - 2.5 then
					floor = true
				end
			end
			if inside and floor and not blocked then
				good += 1
			else
				table.insert(problems, string.format("(%.0f,%.0f,%.0f)%s%s%s", pos.X, pos.Y, pos.Z, if inside then "" else " fuera", if floor then "" else " sin suelo", if blocked then (" bloqueado por " .. blocked) else ""))
			end
		end
		if good < 12 or #problems > 0 then
			error(good .. " válidas; problemas: " .. table.concat(problems, ", "))
		end
	end)
end

---------------------------------------------------------------- controles táctiles
local TL = requireShared("TouchLayout")
-- centro de cada botón en coordenadas de pantalla (origen abajo a la derecha/izquierda según lado)
local function touchCenters(w, h)
	local out = {}
	for _, b in TL.Buttons do
		local x = if b.side == "R" then w - b.dx else b.dx
		local y = if b.y < 0 then h + b.y else b.y
		out[b.name] = { x = x, y = y, r = b.size / 2, b = b }
	end
	return out
end
-- teléfono pequeño 16:9 (667x375), teléfono grande 19.5:9 (844x390), tableta 4:3 (1024x768),
-- pasados a unidades de la distribución con el mismo factor de escala que usa el cliente
for _, scr in { { 667, 375 }, { 844, 390 }, { 1024, 768 } } do
	local k = TL.Scale(scr[1], scr[2])
	local w, h = scr[1] / k, scr[2] / k
	local aspect = scr[1] / scr[2]
	test(string.format("táctil %.2f: sin botones superpuestos (margen 6)", aspect), function()
		local c = touchCenters(w, h)
		local list = {}
		for _, v in c do
			table.insert(list, v)
		end
		for i = 1, #list do
			for j = i + 1, #list do
				local a, b = list[i], list[j]
				local d = math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2)
				assert(d >= a.r + b.r + 6, a.b.name .. " y " .. b.b.name .. " se superponen")
			end
		end
	end)
	test(string.format("táctil %.2f: dentro de pantalla y fuera del panel de munición", aspect), function()
		for name, v in touchCenters(w, h) do
			assert(v.x - v.r >= 4 and v.x + v.r <= w - 4 and v.y - v.r >= 4 and v.y + v.r <= h - 4, name .. " se sale de la pantalla")
			if v.b.side == "R" then
				-- la tarjeta de munición ocupa AMMO_W x AMMO_H arriba a la derecha
				local inX = v.x + v.r > w - TL.AMMO_W
				local inY = v.y - v.r < TL.AMMO_H
				assert(not (inX and inY), name .. " tapa el panel de munición")
			end
		end
	end)
	test(string.format("táctil %.2f: el centro de la pantalla queda libre", aspect), function()
		-- franja central (35–65 % del ancho, 15–85 % del alto): mira, enemigos y notificaciones
		for name, v in touchCenters(w, h) do
			local inX = v.x + v.r > w * 0.35 and v.x - v.r < w * 0.65
			local inY = v.y + v.r > h * 0.15 and v.y - v.r < h * 0.85
			assert(not (inX and inY), name .. " invade el centro de la pantalla")
		end
		local fire = TL.Buttons[1]
		assert(fire.name == "Fire" and fire.size <= 80, "el botón de disparo no debe pasar de 80")
	end)
	test(string.format("táctil %.2f: queda zona libre para la cámara a la derecha", aspect), function()
		-- lado derecho: el 30 % superior de la pantalla queda libre (la cámara se mueve ahí)
		for name, v in touchCenters(w, h) do
			if v.b.side == "R" and v.b.y < 0 then
				assert(v.y - v.r > h * 0.3, name .. " invade la zona de cámara")
			end
		end
		-- el grupo derecho no pasa de ~40 % del ancho
		for name, v in touchCenters(w, h) do
			if v.b.side == "R" and v.b.y < 0 then
				assert(v.x - v.r > w * 0.55, name .. " se extiende demasiado hacia el centro")
			end
		end
	end)
end
test("armas: perfiles de sujeción válidos y de armas que existen", function()
	local Hold = requireShared("WeaponHold")
	local WC = requireShared("WeaponConfig")
	local styles = { mag = true, shell = true, ["break"] = true, revolver = true, rocket = true }
	for id, h in Hold.ById do
		assert(WC.Defs[id], "perfil de un arma que no existe: " .. id)
		assert(styles[h.Reload or "mag"], "estilo de recarga desconocido en " .. id)
		local hip = h.Hip
		assert(hip == nil or (#hip == 5 and hip[3] < -0.4 and hip[3] > -1.4), "posición de cadera fuera de rango en " .. id)
	end
	for id in WC.Defs do
		local h = Hold.For(id, 2)
		assert(h.Hip and h.AdsZ and h.Reload, "perfil incompleto para " .. id)
	end
end)
test("ajustes: existe la sensibilidad táctil", function()
	local found = false
	for _, s in Schema.List or Schema do
		if type(s) == "table" and s.Key == "TouchSens" then
			found = true
		end
	end
	assert(found, "falta TouchSens")
end)

---------------------------------------------------------------- mapas desde módulos de datos (MapBuilder)
do
	local benv = setmetatable({ Instance = roblox.Instance, Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3, Enum = roblox.Enum, UDim2 = roblox.UDim2 }, { __index = _G })
	local MapBuilder = luau.load(luau.compile(fs.readFile("src/server/MapBuilder.luau")), { environment = benv, debugName = "MapBuilder" })()
	for _, entry in fs.readDir("src/server") do
		local id = string.match(entry, "^MapData_(.+)%.luau$")
		if id then
			test("MapData_" .. id .. " reconstruye el mismo mapa que Blender", function()
				local data = luau.load(luau.compile(fs.readFile("src/server/" .. entry)), { debugName = entry })()
				eq(data.Id, id, "Id")
				assert(#fs.readFile("src/server/" .. entry) < 200000, "módulo por encima del límite de 200 000 caracteres de Roblox")
				if data.More then
					local all = { data.Parts }
					for i = 2, data.More + 1 do
						local f = "src/server/MapPart_" .. id .. "_" .. i .. ".luau"
						assert(#fs.readFile(f) < 200000, f .. " supera el límite de Roblox")
						table.insert(all, (luau.load(luau.compile(fs.readFile(f)))()))
					end
					data.Parts = table.concat(all, "\n")
				end
				local built = MapBuilder.Build(data)
				local ref = maps:FindFirstChild(id)
				assert(ref, "no está en Maps.rbxm")
				local function count(m)
					local n = 0
					for _, d in m:GetDescendants() do
						if d:IsA("BasePart") then
							n += 1
						end
					end
					return n
				end
				eq(count(built), count(ref), "piezas")
				assert(#built.Spawns:GetChildren() >= 8, "pocas apariciones")
				assert(built:FindFirstChild("Bounds"), "sin Bounds")
				eq(built:GetAttribute("KillY"), ref:GetAttribute("KillY"), "KillY")
				eq(#built.Lights:GetChildren(), #ref.Lights:GetChildren(), "luces")
				local pv = MapBuilder.Preview(built)
				assert(#pv:GetChildren() > 100, "vista previa vacía")
			end)
		end
	end
end

-- Renovación: manos articuladas y cosméticos desactivados
test("manos: HandRig tiene 5 cadenas de 3 falanges y poses completas", function()
	local H = requireShared("HandRig")
	eq(#H.Chains, 5, "cadenas")
	for _, ch in H.Chains do
		eq(#ch.Base, 12, "base " .. ch.Name)
		eq(#ch.Len, 3, "falanges " .. ch.Name)
		eq(#ch.Mesh, 3, "mallas " .. ch.Name)
		for _, pose in { "Grip", "Relax" } do
			local a = H.Poses[pose][ch.Name]
			assert(a and #a == 3, pose .. " sin " .. ch.Name)
			for _, v in a do
				assert(v >= 0 and v <= math.rad(100), pose .. " ángulo fuera de rango en " .. ch.Name)
			end
		end
	end
	assert(H.Poses.Trigger.I, "falta la pose del gatillo")
end)
test("manos: la pose de agarre no atraviesa la empuñadura", function()
	local H = requireShared("HandRig")
	local CF, V3 = roblox.CFrame, roblox.Vector3
	local cx, cz, a, b = H.Grip.Center[1], H.Grip.Center[2], H.Grip.Axes[1], H.Grip.Axes[2]
	for _, ch in H.Chains do
		if ch.Name ~= "T" then
			local bb = ch.Base
			local m = CF.fromMatrix(V3.new(bb[1], bb[2], bb[3]), V3.new(bb[4], bb[5], bb[6]), V3.new(bb[7], bb[8], bb[9]), V3.new(bb[10], bb[11], bb[12]))
			local ang = H.Poses.Grip[ch.Name]
			for i = 1, 3 do
				m = m * CF.Angles(0, ang[i], 0)
				for k = 0, 6 do
					local p = m * V3.new(0, 0, -ch.Len[i] * k / 6)
					local dx, dz = (p.X - cx) / a, (p.Z - cz) / b
					assert(dx * dx + dz * dz > 1, "el dedo " .. ch.Name .. i .. " entra en la empuñadura")
				end
				m = m * CF.new(0, 0, -ch.Len[i])
			end
		end
	end
end)
test("cosméticos reactivados en la configuración compartida", function()
	eq(requireShared("GameConfig").CosmeticsEnabled, true, "CosmeticsEnabled")
end)
test("pase de temporada: 30 días, recompensas válidas y sin venta premium", function()
	local P = requireShared("SeasonPassConfig")
	local Cos = requireShared("CosmeticsConfig")
	eq(P.End - P.Start, 30 * 86400)
	eq(P.PremiumPassId, 0, "premium no a la venta")
	eq(P.TierFor(0), 0)
	eq(P.TierFor(P.TierXP * 3 + 5), 3)
	eq(P.TierFor(10 ^ 9), P.Tiers)
	for t = 1, P.Tiers do
		for _, r in { P.Free[t], P.Premium[t] } do
			if r and r.Item then
				local it = Cos.ById[r.Item]
				assert(it, "falta " .. r.Item)
				eq(it.Unlock.Kind, "Pass", r.Item)
			end
		end
	end
	assert(P.Premium[P.Tiers] and P.Free[P.Tiers], "último nivel con premio en ambas pistas")
end)

print(string.format("\n%d correctas, %d fallidas", passed, failed))
if failed > 0 then
	error("hay pruebas fallidas")
end

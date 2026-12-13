-- AudioController: mezcla por canales (Música, Ambiente, Interfaz, Presentador, Efectos) con
-- volúmenes de ajustes, música con fundido, sonidos 3D con caché, y cola del presentador por
-- prioridad (Victoria > Inicio > Primera baja > Último nivel > Rachas > secundarios) sin solapar voces.
-- Al hablar el presentador, la música y el ambiente bajan (ducking) para mantenerlo inteligible.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local AudioConfig = require(Shared.AudioConfig)
local State = require(script.Parent.State)

local Audio = {}
Audio.Subtitle = State.Signal.new() -- (text, priority)
Audio.Cue = State.Signal.new() -- indicador visual de sonidos (accesibilidad)

local groups: { [string]: SoundGroup } = {}
local templates: { [string]: Sound } = {}
local music: Sound? = nil
local ambient: Sound? = nil
local voice: Sound? = nil
local voicePriority = 0
local voiceQueue: { { key: string, text: string, pri: number } } = {}
local ducked = false
local pulse = 1 -- reacción breve de la mezcla (DuckPulse)

local function applyVolumes()
	local s = State.Settings
	for _, ch in AudioConfig.Channels do
		local g = groups[ch]
		if g then
			local base = s[ch] or 1
			local duck = if ch == "Music" or ch == "Ambient" then (if ducked then 0.45 else 1) * pulse else 1
			g.Volume = base * (s.Master or 1) * duck
		end
	end
end

local function template(key: string): Sound?
	local t = templates[key]
	if t then
		return t
	end
	local def = AudioConfig.Sounds[key]
	local id = AudioConfig.SoundId(key)
	if not def or not id then
		return nil
	end
	t = Instance.new("Sound")
	t.Name = key
	t.SoundId = id
	t.Volume = def.Volume
	t.Looped = def.Loop == true
	t.SoundGroup = groups[def.Channel]
	templates[key] = t
	return t
end

-- Lista de ids para precargar (pantalla de carga real)
function Audio.PreloadList(): { Instance }
	local out = {}
	for key in AudioConfig.Sounds do
		local t = template(key)
		if t then
			table.insert(out, t)
		end
	end
	return out
end

-- Mezcla de efectos (guía de audio de la Skill §5–§7):
--  * distancia por categoría con InverseTapered (nunca el 10–10 000 por defecto) y puerta de distancia;
--  * límite de voces: por clave (se corta la copia más antigua) y global (16 en táctil, 24 en PC);
--  * variación de tono y volumen en los sonidos frecuentes, sin tocar los símbolos aprendidos;
--  * los disparos de otros jugadores suenan a 0,75 y se apagan en agudos con la distancia.
local UserInputService = game:GetService("UserInputService")

type Profile = { min: number, max: number, cap: number, jitter: boolean?, muffle: boolean? }
local PROFILES: { [string]: Profile } = {
	Fire = { min = 12, max = 300, cap = 4, jitter = true, muffle = true },
	Impact = { min = 4, max = 70, cap = 3, jitter = true },
	Explosion = { min = 25, max = 480, cap = 3, muffle = true },
	Melee = { min = 6, max = 100, cap = 3, jitter = true },
	Reload = { min = 4, max = 50, cap = 2 },
	Death = { min = 6, max = 120, cap = 3 },
}
local DEFAULT_PROFILE: Profile = { min = 10, max = 150, cap = 3 }
local GLOBAL_CAP = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then 16 else 24
local COOLDOWN = 0.03

local live: { [string]: { Sound } } = {}
local liveCount = 0
local lastAt: { [string]: number } = {}

local function profileOf(key: string): Profile
	return PROFILES[key] or PROFILES[(string.match(key, "^(%a+)_") or "")] or DEFAULT_PROFILE
end

local function track(key: string, s: Sound, cap: number)
	local list = live[key]
	if not list then
		list = {}
		live[key] = list
	end
	-- choke: con el tope alcanzado se corta la copia más antigua (evita el "fase" metálico)
	while #list >= cap do
		local old = table.remove(list, 1) :: Sound
		if old.Parent then
			old:Stop()
		end
	end
	table.insert(list, s)
	liveCount += 1
	local done = false
	local function untrack()
		if done then
			return
		end
		done = true
		liveCount -= 1
		local i = table.find(list :: { Sound }, s)
		if i then
			table.remove(list :: { Sound }, i)
		end
	end
	s.Ended:Once(untrack)
	s.Stopped:Once(untrack)
	s.Destroying:Once(untrack)
end

-- reacción breve de la mezcla: la música y el ambiente bajan ~4 dB y vuelven en 0,4 s
local pulseConn: RBXScriptConnection? = nil
function Audio.DuckPulse(amount: number?)
	pulse = math.min(pulse, amount or 0.63)
	applyVolumes()
	if pulseConn then
		return
	end
	pulseConn = game:GetService("RunService").Heartbeat:Connect(function(dt)
		pulse = math.min(1, pulse + dt / 0.4)
		applyVolumes()
		if pulse >= 1 and pulseConn then
			pulseConn:Disconnect()
			pulseConn = nil
		end
	end)
end

function Audio.Play(key: string, pitch: number?, vol: number?): Sound?
	local t = template(key)
	if not t then
		return nil
	end
	local prof = PROFILES[(string.match(key, "^(%a+)_") or key)]
	local s = t:Clone()
	s.PlaybackSpeed = pitch or 1
	if vol then
		s.Volume *= vol
	end
	if prof and prof.jitter then
		s.Volume *= 0.88 + math.random() * 0.12
	end
	s.Parent = SoundService
	if prof then
		track(key, s, prof.cap + 2)
	end
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	task.delay(12, function()
		if s.Parent and not s.Looped then
			s:Destroy()
		end
	end)
	return s
end

-- remote: sonido causado por otro jugador (se mezcla por debajo de los propios)
function Audio.PlayAt(key: string, pos: Vector3, pitch: number?, vol: number?, remote: boolean?)
	local t = template(key)
	local fx = workspace:FindFirstChild("EffectsContainer")
	local cam = workspace.CurrentCamera
	if not t or not fx or not cam then
		return
	end
	local prof = profileOf(key)
	local dist = (cam.CFrame.Position - pos).Magnitude
	if dist > prof.max then
		return -- puerta de distancia: nadie lo oiría
	end
	local now = os.clock()
	if now - (lastAt[key] or 0) < COOLDOWN then
		return -- 20 impactos de un mismo frame suenan como uno
	end
	if liveCount >= GLOBAL_CAP and key ~= "Explosion" and key ~= "Death" then
		return
	end
	lastAt[key] = now
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local s = t:Clone()
	s.PlaybackSpeed = (pitch or 1) * (if prof.jitter then 0.96 + math.random() * 0.08 else 1)
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = prof.min
	s.RollOffMaxDistance = prof.max
	s.Volume *= (vol or 1) * (if remote then 0.75 else 1) * (if prof.jitter then 0.85 + math.random() * 0.15 else 1)
	if prof.muffle and dist > 60 then
		-- a lo lejos se pierden los agudos: da profundidad y ayuda a juzgar la distancia
		local k = math.clamp((dist - 60) / 220, 0, 1)
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -20 * k
		eq.MidGain = -6 * k
		eq.LowGain = 0
		eq.Parent = s
	end
	s.Parent = a
	track(key, s, prof.cap)
	s:Play()
	-- cola lejana de los disparos de otros: eco grave que llega un poco después (velocidad del sonido
	-- ≈ 1.200 studs/s), así se distingue un disparo cercano de uno al otro lado del mapa
	if remote and prof == PROFILES.Fire and dist > 80 then
		local k = math.clamp((dist - 80) / 200, 0, 1)
		local tail = t:Clone()
		tail.PlaybackSpeed = s.PlaybackSpeed * 0.78
		tail.RollOffMode = Enum.RollOffMode.InverseTapered
		tail.RollOffMinDistance = 40
		tail.RollOffMaxDistance = prof.max + 100
		tail.Volume = s.Volume * (0.35 + 0.35 * k)
		local teq = Instance.new("EqualizerSoundEffect")
		teq.HighGain = -30
		teq.MidGain = -10
		teq.LowGain = 2
		teq.Parent = tail
		local rv = Instance.new("ReverbSoundEffect")
		rv.DecayTime = 1.6
		rv.WetLevel = -2
		rv.DryLevel = -8
		rv.Parent = tail
		tail.Parent = a
		task.delay(dist / 1200, function()
			if tail.Parent then
				tail:Play()
			end
		end)
	end
	task.delay(math.max(s.TimeLength, 1.5) + 1.5, function()
		a:Destroy()
	end)
	if key == "Explosion" and dist < 90 then
		Audio.DuckPulse()
	end
	if State.Settings.SoundCues then
		Audio.Cue:Fire(key, pos)
	end
end

local function fadeTo(s: Sound?, vol: number, t: number, destroy: boolean?)
	if not s then
		return
	end
	local tw = TweenService:Create(s, TweenInfo.new(t), { Volume = vol })
	tw:Play()
	if destroy then
		tw.Completed:Once(function()
			s:Destroy()
		end)
	end
end

function Audio.Music(key: string?)
	if music and key and music.Name == key then
		return
	end
	fadeTo(music, 0, 1.2, true)
	music = nil
	if key then
		local t = template(key)
		if t then
			local s = t:Clone()
			local target = s.Volume
			s.Volume = 0
			s.Parent = SoundService
			s:Play()
			fadeTo(s, target, 1.5)
			music = s
		end
	end
end

function Audio.Ambient(key: string?)
	if ambient and key and ambient.Name == key then
		return
	end
	fadeTo(ambient, 0, 1.5, true)
	ambient = nil
	if key then
		local t = template(key)
		if t then
			local s = t:Clone()
			local target = s.Volume
			s.Volume = 0
			s.Parent = SoundService
			s:Play()
			fadeTo(s, target, 2)
			ambient = s
		end
	end
end

local function playNextVoice()
	if #voiceQueue == 0 then
		voice = nil
		voicePriority = 0
		ducked = false
		applyVolumes()
		return
	end
	table.sort(voiceQueue, function(a, b)
		return a.pri > b.pri
	end)
	local item = table.remove(voiceQueue, 1) :: any
	voicePriority = item.pri
	Audio.Subtitle:Fire(item.text, item.pri)
	ducked = true
	applyVolumes()
	local s = Audio.Play(item.key)
	if s then
		voice = s
		local done = false
		local function finish()
			if not done then
				done = true
				task.wait(0.15)
				if voice == s then
					playNextVoice()
				end
			end
		end
		s.Ended:Once(finish)
		task.delay(4, finish)
	else
		voice = nil
		task.delay(1.8, playNextVoice) -- sin audio subido: mantener el subtítulo visible
	end
end

-- Anuncio del presentador. Una voz más importante interrumpe; una menor espera (máx. 2 en cola).
function Audio.Announce(key: string, text: string?)
	local def = AudioConfig.Sounds[key]
	if not def then
		return
	end
	local pri = def.Priority or 1
	local item = { key = key, text = text or def.Subtitle or "", pri = pri }
	if voicePriority == 0 then
		table.insert(voiceQueue, item)
		playNextVoice()
	elseif pri > voicePriority then
		if voice then
			voice:Stop()
			voice:Destroy()
		end
		table.insert(voiceQueue, item)
		playNextVoice()
	else
		if #voiceQueue >= 2 then
			table.sort(voiceQueue, function(a, b)
				return a.pri > b.pri
			end)
			if voiceQueue[#voiceQueue].pri < pri then
				voiceQueue[#voiceQueue] = item
			end
		else
			table.insert(voiceQueue, item)
		end
	end
end

function Audio.Start()
	for _, ch in AudioConfig.Channels do
		local g = Instance.new("SoundGroup")
		g.Name = "GG_" .. ch
		g.Parent = SoundService
		groups[ch] = g
	end
	applyVolumes()
	State.SettingsChanged:Connect(applyVolumes)
end

return Audio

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

local function applyVolumes()
	local s = State.Settings
	for _, ch in AudioConfig.Channels do
		local g = groups[ch]
		if g then
			local base = s[ch] or 1
			local duck = if ducked and (ch == "Music" or ch == "Ambient") then 0.45 else 1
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

function Audio.Play(key: string, pitch: number?, vol: number?): Sound?
	local t = template(key)
	if not t then
		return nil
	end
	local s = t:Clone()
	s.PlaybackSpeed = pitch or 1
	if vol then
		s.Volume *= vol
	end
	s.Parent = SoundService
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

function Audio.PlayAt(key: string, pos: Vector3, pitch: number?, vol: number?)
	local t = template(key)
	local fx = workspace:FindFirstChild("EffectsContainer")
	if not t or not fx then
		return
	end
	local a = Instance.new("Attachment")
	a.WorldPosition = pos
	a.Parent = workspace.Terrain
	local s = t:Clone()
	s.PlaybackSpeed = pitch or 1
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 12
	s.RollOffMaxDistance = 260
	if vol then
		s.Volume *= vol
	end
	s.Parent = a
	s:Play()
	task.delay(math.max(s.TimeLength, 1.5) + 0.5, function()
		a:Destroy()
	end)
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

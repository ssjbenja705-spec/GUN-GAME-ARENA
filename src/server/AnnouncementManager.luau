--!strict
-- AnnouncementManager: punto único para enviar acontecimientos a los clientes (anuncios del
-- presentador, notificaciones con prioridad, mensajes de combate). El cliente decide la mezcla
-- de audio según la prioridad definida en AudioConfig.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local Remotes = require(Shared.Remotes)

local Announcement = {}
local ctx: any
local firstBloodDone = false
local announced: { [string]: boolean } = {}

function Announcement.Event(p: Player, data: { [string]: any })
	if type(p) == "table" then -- bot (no es un Player)
		ctx.Bots.OnEvent(p, data)
		return
	end
	Remotes.Event("Game"):FireClient(p, data)
end

function Announcement.All(data: { [string]: any })
	Remotes.Event("Game"):FireAllClients(data)
end

-- Anuncio de voz + texto. `once` evita repetir el mismo anuncio en la partida.
function Announcement.Announce(voice: string, text: string, once: string?, target: Player?)
	if once then
		if announced[once] then
			return
		end
		announced[once] = true
	end
	local data = { k = "Announce", voice = voice, text = text }
	if target then
		Announcement.Event(target, data)
	else
		Announcement.All(data)
	end
end

-- Notificación de menú (desafíos, recompensas, invitaciones...). priority 1 (baja) – 3 (alta)
function Announcement.Notify(p: Player, kind: string, title: string, body: string, priority: number?)
	Announcement.Event(p, { k = "Notify", kind = kind, title = title, body = body, priority = priority or 1 })
end

-- Devuelve true solo la primera vez por partida
function Announcement.TryFirstBlood(): boolean
	if firstBloodDone then
		return false
	end
	firstBloodDone = true
	return true
end

function Announcement.Reset()
	firstBloodDone = false
	announced = {}
end

function Announcement.Init(c: any)
	ctx = c
end

return Announcement

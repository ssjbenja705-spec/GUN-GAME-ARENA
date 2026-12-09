--!strict
-- Remotes: nombres únicos de comunicación cliente/servidor. El servidor los crea; el cliente los espera.
-- Mantener los mismos nombres en ambos lados se garantiza al pasar siempre por este módulo.
--   State   (S→C) estado del emparejamiento / partida
--   Board   (S→C) tabla de posiciones
--   Game    (S→C) acontecimientos (bajas, niveles, anuncios, notificaciones, impactos)
--   Profile (S→C) perfil persistente del propio jugador
--   Fx      (S→C, no fiable) efectos visuales de disparos de otros jugadores
--   Look    (C→S, no fiable) inclinación vertical de la mirada (pose de brazos en tercera persona)
--   Request (C→S) acciones de menú (cola, voto, grupo, equipar, comprar, ajustes, listo)
--   Fire    (C→S) disparo con la información que el servidor valida
--   Action  (C→S) recarga, contacto, inicio de carga
--   Query   (C→S función) clasificaciones globales

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EVENTS = { "State", "Board", "Game", "Profile", "Request", "Fire", "Action" }
local UNRELIABLE = { "Fx", "Look" }
local FUNCTIONS = { "Query" }

local Remotes = {}

local function folder(): Folder
	local root = ReplicatedStorage:WaitForChild("GunGame")
	if RunService:IsServer() then
		local f = root:FindFirstChild("Remotes")
		if not f then
			f = Instance.new("Folder")
			f.Name = "Remotes"
			for _, n in EVENTS do
				local r = Instance.new("RemoteEvent")
				r.Name = n
				r.Parent = f
			end
			for _, n in UNRELIABLE do
				local r = Instance.new("UnreliableRemoteEvent")
				r.Name = n
				r.Parent = f
			end
			for _, n in FUNCTIONS do
				local r = Instance.new("RemoteFunction")
				r.Name = n
				r.Parent = f
			end
			f.Parent = root
		end
		return f :: Folder
	end
	return root:WaitForChild("Remotes") :: Folder
end

local cache: { [string]: Instance } = {}

function Remotes.Event(name: string): RemoteEvent
	local r = cache[name]
	if not r then
		r = folder():WaitForChild(name)
		cache[name] = r
	end
	return r :: RemoteEvent
end

function Remotes.Unreliable(name: string): UnreliableRemoteEvent
	local r = cache[name]
	if not r then
		r = folder():WaitForChild(name)
		cache[name] = r
	end
	return r :: UnreliableRemoteEvent
end

function Remotes.Function(name: string): RemoteFunction
	local r = cache[name]
	if not r then
		r = folder():WaitForChild(name)
		cache[name] = r
	end
	return r :: RemoteFunction
end

function Remotes.Init()
	folder()
end

return Remotes

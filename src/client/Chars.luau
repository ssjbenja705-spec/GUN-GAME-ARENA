--!strict
-- Chars: encuentra el personaje de cualquier participante por su UserId, sea un jugador o un bot.
-- Los bots no son Players: sus personajes están en workspace.GGBots con el atributo GGUserId (negativo).

local Players = game:GetService("Players")

local Chars = {}

local function botsFolder(): Instance?
	return workspace:FindFirstChild("GGBots")
end

function Chars.ByUserId(uid: number?): Model?
	if type(uid) ~= "number" then
		return nil
	end
	local p = Players:GetPlayerByUserId(uid)
	if p then
		return p.Character
	end
	local f = botsFolder()
	if f then
		for _, m in f:GetChildren() do
			if m:IsA("Model") and m:GetAttribute("GGUserId") == uid then
				return m
			end
		end
	end
	return nil
end

-- Objeto con .Character (como un Player) que sigue al participante aunque reaparezca.
-- Sirve para la cámara de espectador / de muerte.
function Chars.Follow(uid: number?): any
	if type(uid) ~= "number" then
		return nil
	end
	local p = Players:GetPlayerByUserId(uid)
	if p then
		return p
	end
	return setmetatable({ UserId = uid }, {
		__index = function(_, k)
			if k == "Character" then
				return Chars.ByUserId(uid)
			end
			return nil
		end,
	})
end

-- Personajes de bots vivos o muertos (para puntería asistida, efectos...)
function Chars.Bots(): { Model }
	local out = {}
	local f = botsFolder()
	if f then
		for _, m in f:GetChildren() do
			if m:IsA("Model") then
				table.insert(out, m)
			end
		end
	end
	return out
end

-- Llama a fn(model) con cada personaje de bot que aparezca (y con los que ya existen)
function Chars.OnBotCharacter(fn: (Model) -> ())
	local function hook(f: Instance)
		for _, m in f:GetChildren() do
			if m:IsA("Model") then
				task.spawn(fn, m)
			end
		end
		f.ChildAdded:Connect(function(m)
			if m:IsA("Model") then
				fn(m)
			end
		end)
	end
	local f = botsFolder()
	if f then
		hook(f)
	else
		local conn
		conn = workspace.ChildAdded:Connect(function(c)
			if c.Name == "GGBots" then
				conn:Disconnect()
				hook(c)
			end
		end)
	end
end

function Chars.IsBot(m: Instance?): boolean
	return m ~= nil and m:GetAttribute("GGBot") == true
end

return Chars

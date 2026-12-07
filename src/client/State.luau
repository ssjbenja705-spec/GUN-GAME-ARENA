-- State: almacén del cliente con señales. Recibe State/Board/Profile/Game del servidor y aplica
-- los ajustes localmente al instante (se envían al servidor agrupados para guardarse).
-- Ubicación: StarterPlayerScripts.GunGameClient.State

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Schema = require(Shared.SettingsSchema)

local Signal = {}
Signal.__index = Signal
function Signal.new()
	return setmetatable({ _h = {} }, Signal)
end
function Signal:Connect(fn)
	local h = self._h
	table.insert(h, fn)
	return {
		Disconnect = function()
			local i = table.find(h, fn)
			if i then
				table.remove(h, i)
			end
		end,
	}
end
function Signal:Fire(...)
	for _, fn in table.clone(self._h) do
		task.spawn(fn, ...)
	end
end

local State = {
	Signal = Signal,
	Match = { phase = "Waiting", queue = {}, votes = {}, party = { invites = {} }, participants = {}, levels = 25 } :: any,
	Board = {},
	Profile = nil :: any,
	Settings = Schema.Defaults(),
	Screen = "Splash", -- pantalla de menú activa
	InMenu = true,
	Paused = false,
	BoardOpen = false,
	MatchChanged = Signal.new(),
	BoardChanged = Signal.new(),
	ProfileChanged = Signal.new(),
	SettingsChanged = Signal.new(),
	GameEvent = Signal.new(),
	Fx = Signal.new(),
	PhaseChanged = Signal.new(),
}

local pending = {}
local flushScheduled = false

function State.SetSetting(key: string, value: any)
	local v = Schema.Clean(key, value)
	if v == nil then
		return
	end
	State.Settings[key] = v
	pending[key] = v
	State.SettingsChanged:Fire(key, v)
	if not flushScheduled then
		flushScheduled = true
		task.delay(1.5, function()
			flushScheduled = false
			local batch = pending
			pending = {}
			Remotes.Event("Request"):FireServer("Settings", batch)
		end)
	end
end

function State.Request(action: string, arg: any?, arg2: any?)
	Remotes.Event("Request"):FireServer(action, arg, arg2)
end

function State.Now(): number
	return workspace:GetServerTimeNow()
end

function State.MyRow(): any
	local uid = game:GetService("Players").LocalPlayer.UserId
	for _, r in State.Board do
		if r.UserId == uid then
			return r
		end
	end
	return nil
end

function State.Start()
	Remotes.Event("State").OnClientEvent:Connect(function(s)
		local old = State.Match.phase
		State.Match = s
		State.MatchChanged:Fire(s)
		if s.phase ~= old then
			State.PhaseChanged:Fire(s.phase, old)
		end
	end)
	Remotes.Event("Board").OnClientEvent:Connect(function(rows)
		State.Board = rows
		State.BoardChanged:Fire(rows)
	end)
	Remotes.Event("Profile").OnClientEvent:Connect(function(p)
		local first = State.Profile == nil
		State.Profile = p
		if first or not next(pending) then
			for k, v in Schema.Sanitize(p.Settings) do
				if State.Settings[k] ~= v then
					State.Settings[k] = v
					State.SettingsChanged:Fire(k, v)
				end
			end
		end
		State.ProfileChanged:Fire(p)
	end)
	Remotes.Event("Game").OnClientEvent:Connect(function(e)
		State.GameEvent:Fire(e)
	end)
	Remotes.Unreliable("Fx").OnClientEvent:Connect(function(e)
		State.Fx:Fire(e)
	end)
	State.Request("Profile")
	State.Request("Board")
end

return State

--!strict
-- ScoreboardManager (LeaderboardManager de partida): ordena con Rules.Compare y envía la tabla a
-- todos los clientes solo cuando cambia algo, agrupando cambios (máx. 4 envíos por segundo).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("GunGame"):WaitForChild("Shared")
local Remotes = require(Shared.Remotes)
local Rules = require(Shared.Rules)

local Scoreboard = {}
local ctx: any
local dirty = false

function Scoreboard.MarkDirty()
	dirty = true
end

function Scoreboard.Sorted(): { any }
	local rows = Rules.Sort(ctx.Progression.Rows())
	for i, r in rows do
		r.Pos = i
	end
	return rows
end

function Scoreboard.Send(target: Player?)
	local rows = Scoreboard.Sorted()
	if target then
		Remotes.Event("Board"):FireClient(target, rows)
	else
		Remotes.Event("Board"):FireAllClients(rows)
	end
end

function Scoreboard.Init(c: any)
	ctx = c
end

function Scoreboard.Start()
	task.spawn(function()
		while true do
			task.wait(0.25)
			if dirty then
				dirty = false
				Scoreboard.Send()
			end
		end
	end)
end

return Scoreboard

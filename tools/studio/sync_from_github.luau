-- sync_from_github.luau — pegar en la barra de comandos de Roblox Studio (Ctrl+Enter para ejecutar).
-- Descarga TODO el código de src/ desde el repositorio público de GitHub y actualiza (o crea) los
-- scripts correspondientes en el juego abierto. Activa HttpService solo mientras dura y lo apaga al final.
-- Mapeo: src/shared → ReplicatedStorage.GunGame.Shared · src/server → ServerScriptService.GunGameServer
--        src/client → StarterPlayer.StarterPlayerScripts.GunGameClient
-- *.server.luau → Script · *.client.luau → LocalScript · resto → ModuleScript
-- _G.GGREF permite fijar un commit concreto (evita la caché de raw.githubusercontent.com)
local REPO, BRANCH = "ssjbenja705-spec/GUN-GAME-ARENA", (_G :: any).GGREF or "main"
local HttpService = game:GetService("HttpService")
local wasEnabled = HttpService.HttpEnabled
HttpService.HttpEnabled = true
local ok, err = pcall(function()
	local tree = HttpService:JSONDecode(HttpService:GetAsync(("https://api.github.com/repos/%s/git/trees/%s?recursive=1"):format(REPO, BRANCH), true))
	local roots = {
		shared = game.ReplicatedStorage.GunGame.Shared,
		server = game.ServerScriptService.GunGameServer,
		client = game.StarterPlayer.StarterPlayerScripts.GunGameClient,
	}
	local n = 0
	for _, item in tree.tree do
		local area, file = string.match(item.path, "^src/(%a+)/([%w_%.]+%.luau)$")
		local parent = area and roots[area]
		if parent then
			local name, kind = file:gsub("%.luau$", ""), "ModuleScript"
			if name:match("%.server$") then
				name, kind = name:gsub("%.server$", ""), "Script"
			elseif name:match("%.client$") then
				name, kind = name:gsub("%.client$", ""), "LocalScript"
			end
			local src = HttpService:GetAsync(("https://raw.githubusercontent.com/%s/%s/%s"):format(REPO, BRANCH, item.path), true)
			local inst = parent:FindFirstChild(name)
			if inst and inst.ClassName ~= kind then
				inst:Destroy()
				inst = nil
			end
			if not inst then
				inst = Instance.new(kind)
				inst.Name = name
				inst.Parent = parent
			end
			inst.Source = src
			n += 1
		end
	end
	print("GGSYNC ok " .. n .. " scripts desde " .. REPO)
end)
HttpService.HttpEnabled = wasEnabled
if not ok then
	warn("GGSYNC error: " .. tostring(err))
end

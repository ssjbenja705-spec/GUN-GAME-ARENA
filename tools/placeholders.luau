local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
for _, n in { "Weapons", "MapPreviews", "Maps", "Lobby" } do
	local path = "build/" .. n .. ".rbxm"
	if not fs.isFile(path) then
		local f = roblox.Instance.new(if n == "Lobby" then "Model" else "Folder")
		f.Name = n
		fs.writeFile(path, roblox.serializeModel({ f }))
	end
end

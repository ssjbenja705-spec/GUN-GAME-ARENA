--!nocheck
-- serve_audio.luau (Lune): sirve build/audio/out en http://127.0.0.1:8765 para que el navegador
-- (con tu sesión de Roblox) pueda leer los .ogg y subirlos. Solo escucha en la máquina local.
local net = require("@lune/net")
local fs = require("@lune/fs")
local DIR = "build/audio/out/"
local cors = {
	["Access-Control-Allow-Origin"] = "*",
	["Access-Control-Allow-Private-Network"] = "true",
	["Access-Control-Allow-Headers"] = "*",
}
net.serve(8765, {
	address = "http://127.0.0.1",
	handleRequest = function(req)
		if req.method == "OPTIONS" then
			return { status = 204, headers = cors }
		end
		local name = req.path:sub(2)
		if name == "sender.html" then
			-- página auxiliar: entrega los .ogg a la pestaña de Roblox que la abrió (postMessage)
			return {
				status = 200,
				headers = { ["Content-Type"] = "text/html; charset=utf-8" },
				body = [[<!doctype html><meta charset="utf-8"><title>GG audio</title><body>Enviando audio...<script>
(async()=>{const files=await (await fetch('/list')).json();
for(const f of files){const b=await (await fetch('/'+f)).arrayBuffer();window.opener.postMessage({gg:1,name:f,data:b},'https://www.roblox.com',[b]);}
window.opener.postMessage({gg:1,done:true,count:files.length},'https://www.roblox.com');document.body.textContent='Listo: '+files.length+' archivos';})();
</script>]],
			}
		end
		if name == "" or name == "list" then
			local files = {}
			for _, f in fs.readDir(DIR) do
				if f:match("%.ogg$") then
					table.insert(files, f)
				end
			end
			table.sort(files)
			local h = table.clone(cors)
			h["Content-Type"] = "application/json"
			return { status = 200, headers = h, body = require("@lune/serde").encode("json", files) }
		end
		if name:find("%.%.") or not name:match("^[%w_]+%.ogg$") or not fs.isFile(DIR .. name) then
			return { status = 404, headers = cors, body = "no" }
		end
		local h = table.clone(cors)
		h["Content-Type"] = "audio/ogg"
		return { status = 200, headers = h, body = fs.readFile(DIR .. name) }
	end,
})
print("sirviendo audio en http://127.0.0.1:8765")

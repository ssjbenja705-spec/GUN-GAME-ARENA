--!strict
-- MapBuilder: reconstruye un mapa a partir de un módulo de datos MapData_<Id> (generado desde
-- Blender por tools/gen_map_data.luau). Así la geometría viaja junto al código y el juego publicado
-- recibe el mapa nuevo sin depender de ServerStorage.Maps.
-- Formato de cada línea de Parts (separador ";"):
--   forma(B/W/C/S) ; carpeta(G/S/B/L/W) ; nombre# ; px,py,pz ; sx,sy,sz ; rx,ry,rz (radianes, vacío = sin giro)
--   ; color# ; material# ; transparencia ; colisión(1/0) ; reflectancia ; extra ("L<alcance>,<brillo>" = luz)
--   ; letrero ("T<texto>~<#color>~<1 = brilla>", opcional)

local MapBuilder = {}

local FOLDERS = { G = "Geometry", S = "Spawns", L = "Lights", W = "Water", B = "Bounds" }

local function nums(s: string): { number }
	local t = {}
	for v in string.gmatch(s, "[^,]+") do
		table.insert(t, tonumber(v) :: number)
	end
	return t
end

function MapBuilder.Build(data: any): Model
	local m = Instance.new("Model")
	m.Name = data.Id
	local folders: { [string]: Instance } = {}
	for _, n in { "Geometry", "Spawns", "Lights", "Water" } do
		local f = Instance.new("Folder")
		f.Name = n
		f.Parent = m
		folders[n] = f
	end
	local mats: { Enum.Material } = {}
	for i, name in data.Materials do
		mats[i] = (Enum.Material :: any)[name] or Enum.Material.SmoothPlastic
	end
	local cols: { Color3 } = {}
	for i, c in data.Colors do
		cols[i] = Color3.new(c[1], c[2], c[3])
	end
	-- data.Inflate: índices (orden de las líneas válidas) de piezas que comparten plano con otra de
	-- distinto color; crecen 0,02 studs para que su cara quede por delante y no parpadee (z-fighting).
	-- Lo calcula tools/audit_maps.luau --fix y se guarda en MapFixes.luau
	-- un índice repetido crece otro escalón (dos molduras sobre la misma pared no quedan a la par)
	local inflate: { [number]: number } = {}
	if type(data.Inflate) == "string" then
		for v in string.gmatch(data.Inflate, "%d+") do
			local i = tonumber(v) :: number
			inflate[i] = (inflate[i] or 0) + 1
		end
	end
	local n = 0
	for line in string.gmatch(data.Parts, "[^\n]+") do
		local f = string.split(line, ";")
		if #f < 11 then
			continue
		end
		n += 1
		local shape = f[1]
		local p = Instance.new(if shape == "W" then "WedgePart" else "Part") :: BasePart
		if shape == "C" then
			(p :: Part).Shape = Enum.PartType.Cylinder
		elseif shape == "S" then
			(p :: Part).Shape = Enum.PartType.Ball
		end
		p.Name = data.Names[tonumber(f[3]) :: number]
		local pos, size = nums(f[4]), nums(f[5])
		if data.Audit then
			p:SetAttribute("GGi", n)
		end
		local grow = 0.02 * (inflate[n] or 0)
		p.Size = Vector3.new(size[1] + grow, size[2] + grow, size[3] + grow)
		local cf = CFrame.new(pos[1], pos[2], pos[3])
		if f[6] ~= "" then
			local r = nums(f[6])
			cf *= CFrame.fromEulerAnglesXYZ(r[1], r[2], r[3])
		end
		p.CFrame = cf
		p.Color = cols[tonumber(f[7]) :: number]
		p.Material = mats[tonumber(f[8]) :: number]
		p.Transparency = tonumber(f[9]) or 0
		p.Anchored = true
		p.CanCollide = f[10] == "1"
		p.Reflectance = tonumber(f[11]) or 0
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		-- rendimiento (sobre todo en móviles): ningún script usa Touched en el mapa, así que las piezas no
		-- generan eventos de contacto; las piezas pequeñas no proyectan sombra (no se nota y cuesta)
		p.CanTouch = false
		if math.max(size[1], size[2], size[3]) < 1.5 then
			p.CastShadow = false
		end
		if not p.CanCollide and p.Transparency >= 0.99 then
			p.CanQuery = false
			p.CanTouch = false
		end
		local extra = f[12]
		if extra and string.sub(extra, 1, 1) == "L" then
			local lv = nums(string.sub(extra, 2))
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			local l = Instance.new("PointLight")
			l.Range = lv[1] or 16
			l.Brightness = lv[2] or 1
			l.Color = p.Color
			l.Shadows = false
			l.Parent = p
		end
		local signTxt = f[13]
		if signTxt and string.sub(signTxt, 1, 1) == "T" then
			local bits = string.split(string.sub(signTxt, 2), "~")
			local sg = Instance.new("SurfaceGui")
			sg.Face = Enum.NormalId.Back
			sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			sg.PixelsPerStud = 40
			if bits[3] == "1" then
				sg.LightInfluence = 0
				sg.Brightness = 2
			end
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 1
			t.Size = UDim2.fromScale(1, 1)
			t.Text = bits[1] or ""
			t.TextScaled = true
			t.Font = Enum.Font.GothamBlack
			local h = string.gsub(bits[2] or "#ffffff", "#", "")
			t.TextColor3 = Color3.fromRGB(tonumber(string.sub(h, 1, 2), 16) or 255, tonumber(string.sub(h, 3, 4), 16) or 255, tonumber(string.sub(h, 5, 6), 16) or 255)
			t.Parent = sg
			sg.Parent = p
		end
		-- objeto con malla detallada: "P<n>" = pieza del objeto n; "M<n>:<tipo>" = marcador de colocación
		local propTxt = f[14]
		if propTxt and propTxt ~= "" then
			local c = string.sub(propTxt, 1, 1)
			if c == "P" then
				p:SetAttribute("GGProp", tonumber(string.sub(propTxt, 2)))
			elseif c == "M" then
				local n, kind = string.match(propTxt, "^M(%d+):(.+)$")
				p:SetAttribute("GGProp", tonumber(n))
				p:SetAttribute("GGPropKind", kind)
				p.CanQuery = false
				p.CanTouch = false
				p.CastShadow = false
			end
		end
		local folder = FOLDERS[f[2]] or "Geometry"
		if folder == "Bounds" then
			p.Name = "Bounds"
			p.Parent = m
		elseif folder == "Spawns" then
			p.Name = "Spawn"
			p.Parent = folders.Spawns
		else
			if folder == "Water" then
				p.CanQuery = false
				p.CanTouch = false
			elseif not p.CanCollide then
				-- decoración sin colisión (hojas, flores, molduras): las balas y las líneas de vista la
				-- atraviesan, igual que los jugadores; así no hay "paredes invisibles" para los disparos
				p.CanQuery = false
			end
			p.Parent = folders[folder]
		end
	end
	for k, v in data.Attrs do
		m:SetAttribute(k, v)
	end
	return m
end

-- Vista previa ligera para el menú (solo piezas grandes y visibles, sin luces)
function MapBuilder.Preview(m: Model): Model
	local pm = Instance.new("Model")
	pm.Name = m.Name
	for _, folderName in { "Geometry", "Water" } do
		local folder = m:FindFirstChild(folderName)
		if folder then
			for _, p in folder:GetChildren() do
				if p:IsA("BasePart") and p.Transparency < 0.9 then
					local big = math.max(p.Size.X, p.Size.Y, p.Size.Z)
					if big >= 4 and big < 300 then
						local q = p:Clone()
						q:ClearAllChildren()
						q.Parent = pm
					end
				end
			end
		end
	end
	return pm
end

return MapBuilder

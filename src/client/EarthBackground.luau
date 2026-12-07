-- EarthBackground: fondo cinematográfico del menú y de la sala de espera (diseño propio).
-- La Tierra real de noche (NASA, dominio público) girando despacio sobre el espacio, con halo de
-- atmósfera, estrellas que titilan, chispas ámbar que ascienden, un barrido de luz sutil y viñeta.

local UI = require(script.Parent.UIKit)
local Root = game:GetService("ReplicatedStorage"):WaitForChild("GunGame")

local Earth = {}

local function textureOf(attr: string): string?
	local v = Root:GetAttribute(attr)
	return if type(v) == "string" and v ~= "" then v else nil
end

-- Crea el fondo dentro de `parent` (ocupa toda la pantalla) y devuelve el marco raíz
function Earth.Create(parent: Instance, opts: { center: UDim2?, size: number? }?): Frame
	local o = opts or {}
	local root = UI.New("Frame", { Name = "EarthBackground", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(2, 3, 6), BorderSizePixel = 0, ZIndex = 0, Parent = parent })
	-- estrellas
	local rng = Random.new(7)
	for i = 1, 140 do
		local s = rng:NextNumber(1, 2.4)
		local star = UI.New("Frame", { Size = UDim2.fromOffset(s, s), Position = UDim2.fromScale(rng:NextNumber(), rng:NextNumber()), BackgroundColor3 = Color3.fromRGB(220, 230, 255), BackgroundTransparency = rng:NextNumber(0.2, 0.8), BorderSizePixel = 0, ZIndex = 0, Parent = root }, { UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		if i % 4 == 0 then
			task.spawn(function()
				while star.Parent do
					local t = rng:NextNumber(1.5, 4)
					UI.Tween(star, t, { BackgroundTransparency = rng:NextNumber(0.1, 0.95) }, Enum.EasingStyle.Sine)
					task.wait(t)
				end
			end)
		end
	end
	-- planeta
	local size = o.size or 1100
	local center = o.center or UDim2.new(0, 160, 0.72, 0)
	local glow = UI.New("ImageLabel", { Name = "Atmosphere", Size = UDim2.fromOffset(size * 0.9, size * 0.9), AnchorPoint = Vector2.new(0.5, 0.5), Position = center, BackgroundTransparency = 1, ImageColor3 = Color3.fromRGB(110, 160, 255), ImageTransparency = 0.15, ZIndex = 1, Parent = root })
	-- planeta: fotogramas renderizados en Blender (vuelta completa) que se funden en bucle
	local holder = UI.New("Frame", { Name = "Planet", Size = UDim2.fromOffset(size, size), AnchorPoint = Vector2.new(0.5, 0.5), Position = center, BackgroundTransparency = 1, ZIndex = 2, Parent = root })
	local zoom = UI.New("UIScale", { Scale = 1, Parent = holder })
	local imgA = UI.New("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2, Parent = holder })
	local imgB = UI.New("ImageLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ImageTransparency = 1, ZIndex = 2, Parent = holder })
	local frames: { string } = {}
	local function applyTextures()
		local list = Root:GetAttribute("EarthFrames")
		frames = {}
		if type(list) == "string" then
			for id in string.gmatch(list, "[^,]+") do
				table.insert(frames, id)
			end
		end
		if #frames > 0 and imgA.Image == "" then
			imgA.Image = frames[1]
		end
		local g = textureOf("EarthGlow")
		glow.Image = g or ""
	end
	applyTextures()
	Root:GetAttributeChangedSignal("EarthFrames"):Connect(applyTextures)
	Root:GetAttributeChangedSignal("EarthGlow"):Connect(applyTextures)
	-- rotación: cada 2,6 s se funde al fotograma siguiente (24 fotogramas = una vuelta)
	task.spawn(function()
		local i, front = 1, imgA
		while root.Parent do
			task.wait(2.6)
			if #frames > 1 then
				i = i % #frames + 1
				local back = if front == imgA then imgB else imgA
				back.Image = frames[i]
				back.ImageTransparency = 1
				back.ZIndex = 3
				front.ZIndex = 2
				UI.Tween(back, 2.2, { ImageTransparency = 0 }, Enum.EasingStyle.Sine)
				front = back
			end
		end
	end)
	-- acercamiento lento de cámara (empuje cinematográfico)
	task.spawn(function()
		while root.Parent do
			UI.Tween(zoom, 30, { Scale = 1.08 }, Enum.EasingStyle.Sine)
			task.wait(30)
			UI.Tween(zoom, 30, { Scale = 1 }, Enum.EasingStyle.Sine)
			task.wait(30)
		end
	end)
	-- respiración del halo
	task.spawn(function()
		while glow.Parent do
			UI.Tween(glow, 3.5, { ImageTransparency = 0.05 }, Enum.EasingStyle.Sine)
			task.wait(3.5)
			UI.Tween(glow, 3.5, { ImageTransparency = 0.3 }, Enum.EasingStyle.Sine)
			task.wait(3.5)
		end
	end)
	-- chispas ámbar que ascienden (pocas y discretas)
	for i = 1, 22 do
		local s = rng:NextNumber(2, 4)
		local p = UI.New("Frame", { Size = UDim2.fromOffset(s, s), BackgroundColor3 = Color3.fromRGB(255, rng:NextInteger(120, 170), 40), BorderSizePixel = 0, ZIndex = 3, Parent = root }, { UI.New("UICorner", { CornerRadius = UDim.new(1, 0) }) })
		task.spawn(function()
			task.wait(i * 0.4)
			while p.Parent do
				local x = rng:NextNumber(0.35, 1)
				p.Position = UDim2.fromScale(x, 1.02)
				p.BackgroundTransparency = 0.2
				local t = rng:NextNumber(7, 13)
				UI.Tween(p, t, { Position = UDim2.fromScale(x + rng:NextNumber(-0.08, 0.08), rng:NextNumber(0.25, 0.6)), BackgroundTransparency = 1 }, Enum.EasingStyle.Sine)
				task.wait(t)
			end
		end)
	end
	-- barrido de luz diagonal muy sutil
	local sweep = UI.New("Frame", { Size = UDim2.new(0.25, 0, 2, 0), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(-0.3, 0.5), Rotation = 18, BackgroundColor3 = Color3.fromRGB(255, 220, 180), BackgroundTransparency = 0.94, BorderSizePixel = 0, ZIndex = 4, Parent = root }, {
		UI.New("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) }) }),
	})
	task.spawn(function()
		while sweep.Parent do
			sweep.Position = UDim2.fromScale(-0.3, 0.5)
			UI.Tween(sweep, 9, { Position = UDim2.fromScale(1.3, 0.5) }, Enum.EasingStyle.Sine)
			task.wait(16)
		end
	end)
	-- viñeta cinematográfica
	UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 5, Parent = root }, {
		UI.New("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(0.25, 1), NumberSequenceKeypoint.new(0.75, 1), NumberSequenceKeypoint.new(1, 0.3) }) }),
	})
	UI.New("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, ZIndex = 5, Parent = root }, {
		UI.New("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.85), NumberSequenceKeypoint.new(0.5, 1), NumberSequenceKeypoint.new(1, 0.25) }) }),
	})
	return root
end

return Earth

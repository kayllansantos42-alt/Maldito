-- Arena de Super-Herois: Aimbot, Anti Ragdoll e Anti Hyper Gun
if getgenv().ArenaCleanup then pcall(getgenv().ArenaCleanup) end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local lp = Players.LocalPlayer
local cam = workspace.CurrentCamera

local C = {
	aim = false, mode = "always", target = "crosshair", part = "Head",
	fov = 150, smoothPct = 65, dist = 2000,
	sticky = false, wall = true, predict = true, team = true, circle = true,
	rag = true, hyper = true,
}
local conns, charConns = {}, {}
local function track(c) table.insert(conns, c) return c end

----------------------------------------------------------------
-- AIMBOT
----------------------------------------------------------------
local holdMouse, holdInput, locked = false, nil, nil
local holdBtn

local function aimPoint()
	if (UIS.TouchEnabled and not UIS.MouseEnabled) or UIS.MouseBehavior == Enum.MouseBehavior.LockCenter then
		return cam.ViewportSize / 2
	end
	return UIS:GetMouseLocation()
end

local function visible(part, tchar)
	if not C.wall then return true end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skip = { tchar }
	if lp.Character then skip[2] = lp.Character end
	params.FilterDescendantsInstances = skip
	local origin = cam.CFrame.Position
	return workspace:Raycast(origin, part.Position - origin, params) == nil
end

local function usable(part)
	local ch = part.Parent
	local h = ch and ch:FindFirstChildOfClass("Humanoid")
	if not h or h.Health <= 0 then return false end
	if (part.Position - cam.CFrame.Position).Magnitude > C.dist then return false end
	return visible(part, ch)
end

local function pickTarget()
	if C.sticky and locked and locked.Parent and usable(locked) then return locked end
	locked = nil
	local best, bestScore = nil, math.huge
	local center = aimPoint()
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= lp and not (C.team and p.Team ~= nil and p.Team == lp.Team) then
			local ch = p.Character
			local h = ch and ch:FindFirstChildOfClass("Humanoid")
			local part = ch and (ch:FindFirstChild(C.part) or ch:FindFirstChild("HumanoidRootPart"))
			if h and part and h.Health > 0 then
				local dist3 = (part.Position - cam.CFrame.Position).Magnitude
				if dist3 <= C.dist then
					local sp, on = cam:WorldToViewportPoint(part.Position)
					if on then
						local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
						if d <= C.fov and visible(part, ch) then
							local score = C.target == "distance" and dist3 or d
							if score < bestScore then best, bestScore = part, score end
						end
					end
				end
			end
		end
	end
	if C.sticky then locked = best end
	return best
end

local circle
pcall(function()
	circle = Drawing.new("Circle")
	circle.Thickness = 1
	circle.NumSides = 48
	circle.Filled = false
	circle.Transparency = 1
	circle.Color = Color3.fromRGB(150, 90, 255)
end)

track(UIS.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then holdMouse = true end
end))
track(UIS.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then holdMouse = false end
	if input == holdInput then holdInput = nil end
end))

RunService:BindToRenderStep("ArenaAim", Enum.RenderPriority.Camera.Value + 1, function()
	cam = workspace.CurrentCamera
	if holdBtn then holdBtn.Visible = C.aim and C.mode == "hold" end
	if circle then
		circle.Visible = C.aim and C.circle
		circle.Radius = C.fov
		circle.Position = aimPoint()
	end
	if not cam or not C.aim then locked = nil return end
	if C.mode == "hold" and not (holdMouse or holdInput) then locked = nil return end
	local part = pickTarget()
	if not part then return end
	local pos = part.Position
	if C.predict then
		local root = part.Parent:FindFirstChild("HumanoidRootPart")
		if root then pos = pos + root.AssemblyLinearVelocity * 0.04 end
	end
	local alpha = math.clamp(1 - C.smoothPct / 100, 0.05, 1)
	cam.CFrame = cam.CFrame:Lerp(CFrame.lookAt(cam.CFrame.Position, pos), alpha)
end)

----------------------------------------------------------------
-- ANTI RAGDOLL
----------------------------------------------------------------
local RAG_STATES = {
	Enum.HumanoidStateType.Ragdoll,
	Enum.HumanoidStateType.FallingDown,
	Enum.HumanoidStateType.Physics,
}
local function isRagState(s)
	for _, r in ipairs(RAG_STATES) do
		if r == s then return true end
	end
	return false
end
local function foreign(i)
	return i:FindFirstAncestorOfClass("Accessory") ~= nil or i:FindFirstAncestorOfClass("Tool") ~= nil
end
local function ragWord(n)
	n = n:lower()
	return n:find("ragdoll", 1, true) or n:find("stun", 1, true) or n:find("knocked", 1, true)
end

local function attachRag(char, hum, add)
	local ragUntil, sitSince = 0, nil
	for _, s in ipairs(RAG_STATES) do
		pcall(function() hum:SetStateEnabled(s, false) end)
	end
	local function recover()
		if not C.rag or hum.Health <= 0 or hum.SeatPart then sitSince = nil return end
		local now = os.clock()
		if isRagState(hum:GetState()) then
			ragUntil = now + 1
			hum:ChangeState(Enum.HumanoidStateType.GettingUp)
		end
		if now < ragUntil then
			if hum.PlatformStand then hum.PlatformStand = false end
			if not hum.AutoRotate then hum.AutoRotate = true end
		end
		if hum.Sit then
			sitSince = sitSince or now
			if now - sitSince > 0.15 then
				hum.Sit = false
				sitSince = nil
			end
		else
			sitSince = nil
		end
	end
	add(RunService.Heartbeat:Connect(recover))
	add(hum.StateChanged:Connect(recover))
	add(hum:GetPropertyChangedSignal("Sit"):Connect(recover))

	local function watch(i)
		if foreign(i) then return end
		if i:IsA("Motor6D") then
			add(i:GetPropertyChangedSignal("Enabled"):Connect(function()
				if C.rag and not i.Enabled then
					ragUntil = os.clock() + 1
					i.Enabled = true
				end
			end))
			if not i.Enabled and C.rag then i.Enabled = true end
		elseif (i:IsA("BallSocketConstraint") or (i:IsA("Constraint") and ragWord(i.Name))) and C.rag then
			ragUntil = os.clock() + 1
			task.defer(function() pcall(function() i:Destroy() end) end)
		end
	end
	for _, d in ipairs(char:GetDescendants()) do watch(d) end
	add(char.DescendantAdded:Connect(watch))

	local function clearAttr(inst, name)
		if not C.rag or not ragWord(name) then return end
		local v = inst:GetAttribute(name)
		if v == true then
			ragUntil = os.clock() + 1
			inst:SetAttribute(name, false)
		elseif type(v) == "number" and v ~= 0 then
			ragUntil = os.clock() + 1
			inst:SetAttribute(name, 0)
		end
	end
	for _, inst in ipairs({ char, lp }) do
		for name in pairs(inst:GetAttributes()) do clearAttr(inst, name) end
		add(inst.AttributeChanged:Connect(function(name) clearAttr(inst, name) end))
	end
end

----------------------------------------------------------------
-- ANTI HYPER GUN (nao deixa congelar, ancorar ou travar o controle)
----------------------------------------------------------------
local function enableControls()
	pcall(function()
		local pm = require(lp:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule"))
		pm:GetControls():Enable()
	end)
end

local function attachHyper(char, hum, add)
	local jp = hum.UseJumpPower and "JumpPower" or "JumpHeight"
	local lastSpeed = hum.WalkSpeed > 0 and hum.WalkSpeed or 16
	local lastJump = hum[jp] > 0 and hum[jp] or (hum.UseJumpPower and 50 or 7.2)
	local function unanchor(p)
		if C.hyper and p.Anchored and hum.Health > 0 and not hum.SeatPart then p.Anchored = false end
	end
	local function watchPart(p)
		if not p:IsA("BasePart") then return end
		add(p:GetPropertyChangedSignal("Anchored"):Connect(function() unanchor(p) end))
		unanchor(p)
	end
	for _, d in ipairs(char:GetDescendants()) do watchPart(d) end
	add(char.DescendantAdded:Connect(watchPart))
	add(hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
		if hum.WalkSpeed > 0 then lastSpeed = hum.WalkSpeed
		elseif C.hyper and hum.Health > 0 then hum.WalkSpeed = lastSpeed end
	end))
	add(hum:GetPropertyChangedSignal(jp):Connect(function()
		if hum[jp] > 0 then lastJump = hum[jp]
		elseif C.hyper and hum.Health > 0 then hum[jp] = lastJump end
	end))
	local lastFix = 0
	add(RunService.Heartbeat:Connect(function()
		if not C.hyper or hum.Health <= 0 then return end
		local animator = hum:FindFirstChildOfClass("Animator")
		if animator then
			for _, t in ipairs(animator:GetPlayingAnimationTracks()) do
				if t.Speed == 0 then t:AdjustSpeed(1) end
			end
		end
		if not hum.AutoRotate and not hum.SeatPart then
			hum.AutoRotate = true
			if os.clock() - lastFix > 0.5 then
				lastFix = os.clock()
				enableControls()
			end
		end
	end))
end

----------------------------------------------------------------
-- PERSONAGEM
----------------------------------------------------------------
local function clearChar()
	for _, c in ipairs(charConns) do pcall(function() c:Disconnect() end) end
	charConns = {}
end
local function add(c) table.insert(charConns, c) return c end

local function onChar(char)
	clearChar()
	task.spawn(function()
		local hum = char:WaitForChild("Humanoid", 10)
		local root = char:WaitForChild("HumanoidRootPart", 10)
		if not hum or not root or lp.Character ~= char then return end
		attachRag(char, hum, add)
		attachHyper(char, hum, add)
	end)
end
track(lp.CharacterAdded:Connect(onChar))
if lp.Character then onChar(lp.Character) end

----------------------------------------------------------------
-- MENU
----------------------------------------------------------------
local parent
pcall(function() parent = gethui and gethui() or game:GetService("CoreGui") end)
if not parent then parent = lp:WaitForChild("PlayerGui") end

local gui = Instance.new("ScreenGui")
gui.Name = "ArenaHerois"
gui.ResetOnSpawn = false
gui.DisplayOrder = 50
gui.Parent = parent

local BG = Color3.fromRGB(20, 16, 32)
local SIDE = Color3.fromRGB(28, 22, 46)
local CARD = Color3.fromRGB(38, 30, 58)
local TXT = Color3.fromRGB(235, 230, 250)
local MUTED = Color3.fromRGB(150, 140, 180)
local ACC = Color3.fromRGB(135, 65, 215)
local OFF = Color3.fromRGB(70, 60, 100)

local function new(class, props, par)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = par
	return o
end
local function round(o, r) new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, o) end

local moveFns, upFns = {}, {}
track(UIS.InputChanged:Connect(function(input)
	for _, f in ipairs(moveFns) do f(input) end
end))
track(UIS.InputEnded:Connect(function(input)
	for _, f in ipairs(upFns) do f(input) end
end))
local function isPointer(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end
local function isMove(input)
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

-- janela
local W = math.min(330, cam.ViewportSize.X - 24)
local H = math.min(270, cam.ViewportSize.Y - 24)
local win = new("Frame", { Size = UDim2.fromOffset(W, H), Position = UDim2.new(0.5, -W / 2, 0.5, -H / 2),
	BackgroundColor3 = BG, BorderSizePixel = 0, Visible = true, Active = true }, gui)
round(win, 10)

local bar = new("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = ACC, BorderSizePixel = 0 }, win)
round(bar, 10)
new("Frame", { Size = UDim2.new(1, 0, 0, 10), Position = UDim2.new(0, 0, 1, -10), BackgroundColor3 = ACC, BorderSizePixel = 0 }, bar)
new("TextLabel", { Size = UDim2.new(1, -50, 1, 0), Position = UDim2.new(0, 12, 0, 0), BackgroundTransparency = 1,
	Text = "Arena de Super-Heróis", TextColor3 = TXT, Font = Enum.Font.GothamBold, TextSize = 14,
	TextXAlignment = Enum.TextXAlignment.Left }, bar)
local close = new("TextButton", { Size = UDim2.fromOffset(28, 24), Position = UDim2.new(1, -34, 0, 5),
	BackgroundColor3 = Color3.fromRGB(105, 40, 165), Text = "X", TextColor3 = TXT, Font = Enum.Font.GothamBold,
	TextSize = 13, AutoButtonColor = true }, bar)
round(close, 6)
close.Activated:Connect(function() win.Visible = false end)

-- botao flutuante para abrir e fechar
local fab = new("TextButton", { Size = UDim2.fromOffset(46, 46), Position = UDim2.new(0, 12, 0.5, -23),
	BackgroundColor3 = ACC, Text = "AH", TextColor3 = TXT, Font = Enum.Font.GothamBold, TextSize = 15,
	AutoButtonColor = true }, gui)
round(fab, 23)
fab.Activated:Connect(function() win.Visible = not win.Visible end)

-- botao MIRAR (modo Segurar): mantenha pressionado para mirar
holdBtn = new("TextButton", { Size = UDim2.fromOffset(70, 70), Position = UDim2.new(1, -170, 0.5, -35),
	BackgroundColor3 = ACC, BackgroundTransparency = 0.2, Text = "MIRAR", TextColor3 = TXT, Font = Enum.Font.GothamBold,
	TextSize = 13, Visible = false, AutoButtonColor = false }, gui)
round(holdBtn, 35)
holdBtn.InputBegan:Connect(function(input)
	if isPointer(input) then holdInput = input end
end)
holdBtn.InputEnded:Connect(function(input)
	if input == holdInput then holdInput = nil end
end)
track(UIS.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.RightShift then win.Visible = not win.Visible end
end))

-- arrastar a janela pela barra
do
	local dragging, startPos, startIn
	bar.InputBegan:Connect(function(input)
		if isPointer(input) then
			dragging, startPos, startIn = true, win.Position, input.Position
		end
	end)
	table.insert(moveFns, function(input)
		if dragging and isMove(input) then
			local d = input.Position - startIn
			win.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end)
	table.insert(upFns, function(input)
		if isPointer(input) then dragging = false end
	end)
end

-- abas
local side = new("Frame", { Size = UDim2.new(0, 84, 1, -34), Position = UDim2.new(0, 0, 0, 34),
	BackgroundColor3 = SIDE, BorderSizePixel = 0 }, win)
new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, side)
new("UIPadding", { PaddingTop = UDim.new(0, 6), PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, side)
local content = new("Frame", { Size = UDim2.new(1, -84, 1, -34), Position = UDim2.new(0, 84, 0, 34),
	BackgroundTransparency = 1 }, win)

local pages, tabBtns = {}, {}
local function showPage(name)
	for n, pg in pairs(pages) do pg.Visible = (n == name) end
	for n, b in pairs(tabBtns) do b.BackgroundColor3 = (n == name) and ACC or CARD end
end
local function addPage(name, order)
	local sf = new("ScrollingFrame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 3, ScrollBarImageColor3 = ACC, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, Visible = false }, content)
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
	new("UIPadding", { PaddingTop = UDim.new(0, 8), PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 8) }, sf)
	pages[name] = sf
	local b = new("TextButton", { Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = CARD, Text = name, TextColor3 = TXT,
		Font = Enum.Font.GothamMedium, TextSize = 12, LayoutOrder = order, AutoButtonColor = true }, side)
	round(b, 6)
	b.Activated:Connect(function() showPage(name) end)
	tabBtns[name] = b
	return sf
end

-- componentes
local function heading(page, text)
	new("TextLabel", { Size = UDim2.new(1, 0, 0, 18), BackgroundTransparency = 1, Text = text, TextColor3 = MUTED,
		Font = Enum.Font.GothamBold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Left }, page)
end
local function note(page, text, h)
	new("TextLabel", { Size = UDim2.new(1, 0, 0, h or 40), BackgroundTransparency = 1, Text = text, TextColor3 = MUTED,
		Font = Enum.Font.Gotham, TextSize = 11, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top }, page)
end
local function rowLabel(row, text)
	new("TextLabel", { Size = UDim2.new(1, -110, 1, 0), Position = UDim2.new(0, 10, 0, 0), BackgroundTransparency = 1,
		Text = text, TextColor3 = TXT, Font = Enum.Font.GothamMedium, TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left }, row)
end
local function toggle(page, text, key)
	local row = new("TextButton", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = CARD, Text = "", AutoButtonColor = true }, page)
	round(row)
	rowLabel(row, text)
	local pill = new("Frame", { Size = UDim2.fromOffset(38, 20), Position = UDim2.new(1, -48, 0.5, -10),
		BackgroundColor3 = OFF, BorderSizePixel = 0 }, row)
	round(pill, 10)
	local knob = new("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.new(0, 2, 0.5, -8),
		BackgroundColor3 = TXT, BorderSizePixel = 0 }, pill)
	round(knob, 8)
	local function refresh()
		pill.BackgroundColor3 = C[key] and ACC or OFF
		knob.Position = C[key] and UDim2.new(1, -18, 0.5, -8) or UDim2.new(0, 2, 0.5, -8)
	end
	refresh()
	row.Activated:Connect(function()
		C[key] = not C[key]
		refresh()
	end)
end
local function slider(page, text, key, lo, hi, step, fmt)
	local row = new("Frame", { Size = UDim2.new(1, 0, 0, 48), BackgroundColor3 = CARD, BorderSizePixel = 0 }, page)
	round(row)
	local lab = new("TextLabel", { Size = UDim2.new(1, -20, 0, 20), Position = UDim2.new(0, 10, 0, 4), BackgroundTransparency = 1,
		TextColor3 = TXT, Font = Enum.Font.GothamMedium, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Text = "" }, row)
	local rail = new("TextButton", { Size = UDim2.new(1, -24, 0, 8), Position = UDim2.new(0, 12, 0, 32), BackgroundColor3 = OFF,
		BorderSizePixel = 0, Text = "", AutoButtonColor = false }, row)
	round(rail, 4)
	local fill = new("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = ACC, BorderSizePixel = 0 }, rail)
	round(fill, 4)
	local function refresh()
		fill.Size = UDim2.new(math.clamp((C[key] - lo) / (hi - lo), 0, 1), 0, 1, 0)
		lab.Text = text .. ": " .. string.format(fmt, C[key])
	end
	local function setFrom(x)
		local r = math.clamp((x - rail.AbsolutePosition.X) / math.max(rail.AbsoluteSize.X, 1), 0, 1)
		C[key] = math.clamp(math.floor((lo + r * (hi - lo)) / step + 0.5) * step, lo, hi)
		refresh()
	end
	refresh()
	local dragging = false
	rail.InputBegan:Connect(function(input)
		if isPointer(input) then
			dragging = true
			setFrom(input.Position.X)
		end
	end)
	table.insert(moveFns, function(input)
		if dragging and isMove(input) then setFrom(input.Position.X) end
	end)
	table.insert(upFns, function(input)
		if isPointer(input) then dragging = false end
	end)
end
local function chooser(page, text, get, nextFn)
	local row = new("TextButton", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = CARD, Text = "", AutoButtonColor = true }, page)
	round(row)
	rowLabel(row, text)
	local val = new("TextLabel", { Size = UDim2.new(0, 90, 1, 0), Position = UDim2.new(1, -100, 0, 0), BackgroundTransparency = 1,
		TextColor3 = ACC, Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Text = get() }, row)
	row.Activated:Connect(function()
		nextFn()
		val.Text = get()
	end)
end

local function dropdown(page, text, key, opts)
	local holder = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1 }, page)
	new("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, holder)
	local row = new("TextButton", { Size = UDim2.new(1, 0, 0, 34), BackgroundColor3 = CARD, Text = "", AutoButtonColor = true,
		LayoutOrder = 1 }, holder)
	round(row)
	rowLabel(row, text)
	local val = new("TextLabel", { Size = UDim2.new(0, 96, 1, 0), Position = UDim2.new(1, -104, 0, 0), BackgroundTransparency = 1,
		TextColor3 = ACC, Font = Enum.Font.GothamBold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Text = "" }, row)
	local menu = new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
		Visible = false, LayoutOrder = 2 }, holder)
	new("UIListLayout", { Padding = UDim.new(0, 3) }, menu)
	local function refresh()
		for _, o in ipairs(opts) do
			if o[2] == C[key] then val.Text = o[1] end
		end
	end
	refresh()
	row.Activated:Connect(function() menu.Visible = not menu.Visible end)
	for _, o in ipairs(opts) do
		local b = new("TextButton", { Size = UDim2.new(1, -12, 0, 28), BackgroundColor3 = SIDE, Text = o[1], TextColor3 = TXT,
			Font = Enum.Font.Gotham, TextSize = 12, AutoButtonColor = true }, menu)
		round(b, 6)
		b.Activated:Connect(function()
			C[key] = o[2]
			refresh()
			menu.Visible = false
		end)
	end
end

-- aba Aimbot
local pAim = addPage("Aimbot", 1)
heading(pAim, "AIMBOT")
toggle(pAim, "Ativar Aimbot", "aim")
chooser(pAim, "Ativação", function() return C.mode == "hold" and "Segurar" or "Sempre" end, function()
	C.mode = C.mode == "hold" and "always" or "hold"
end)
chooser(pAim, "Alvo", function() return C.target == "crosshair" and "Mira" or "Distância" end, function()
	C.target = C.target == "crosshair" and "distance" or "crosshair"
end)
dropdown(pAim, "Mirar em", "part", {
	{ "Cabeça", "Head" }, { "Tronco", "HumanoidRootPart" }, { "Peito", "UpperTorso" }, { "Quadril", "LowerTorso" },
})
heading(pAim, "AJUSTES")
slider(pAim, "FOV", "fov", 50, 500, 10, "%d px")
slider(pAim, "Suavização", "smoothPct", 0, 100, 5, "%d%%")
slider(pAim, "Distância máxima", "dist", 50, 2000, 50, "%d studs")
heading(pAim, "OPÇÕES")
toggle(pAim, "Alvo fixo", "sticky")
toggle(pAim, "Só visíveis", "wall")
toggle(pAim, "Predição", "predict")
toggle(pAim, "Checar time", "team")
toggle(pAim, "Mostrar círculo FOV", "circle")

-- aba Defesa
local pDef = addPage("Defesa", 2)
heading(pDef, "PROTEÇÃO")
toggle(pDef, "Anti Ragdoll", "rag")
note(pDef, "Levanta você na hora e impede o personagem de desmontar.", 32)
toggle(pDef, "Anti Hyper Gun", "hyper")
note(pDef, "Não deixa congelar, ancorar ou travar o controle.", 32)

-- aba Info
local pInfo = addPage("Info", 3)
heading(pInfo, "COMO USAR")
note(pInfo, "Botão AH abre e fecha o menu (no PC, RightShift). Arraste pela barra roxa para mover.", 48)
note(pInfo, "Ativação Segurar: no PC segure o botão direito do mouse; no celular segure o botão MIRAR.", 48)
note(pInfo, "No celular o aimbot mira a partir do centro da tela. Se um poder de voo travar, desligue o Anti Ragdoll.", 62)

showPage("Aimbot")

getgenv().ArenaCleanup = function()
	RunService:UnbindFromRenderStep("ArenaAim")
	for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
	clearChar()
	if circle then pcall(function() circle:Remove() end) end
	gui:Destroy()
end

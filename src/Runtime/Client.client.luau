-- Instrument Forge (c) 2026 Los Palmos LLC. All rights reserved.
-- Licensed for use in your own Roblox experiences under the Instrument Forge EULA.
-- Do not redistribute this code as a standalone tool or kit.
-- Studio also executes scripts bundled inside local plugins. Only the installed
-- copy in a player's scripts should start the instrument runtime.
if not script:IsDescendantOf(game:GetService("Players")) then
	return
end
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Http = game:GetService("HttpService")
local Actions = game:GetService("ContextActionService")
local root = game:GetService("ReplicatedStorage"):WaitForChild("InstrumentForge")
local Engine = require(root:WaitForChild("Engine"))
local Core = require(root:WaitForChild("Core"))
local remote = root:WaitForChild("Performance")
local InputController = require(root:WaitForChild("InputController"))
local controls
local syncControls
local lifetime = {}
local function listen(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(lifetime, connection)
	return connection
end
local outgoingSerial = 0
local networkHeld = {}
local remotePerformers = {}
local gui = Instance.new("ScreenGui")
gui.Name = "InstrumentForge"
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
local panel = Instance.new("Frame")
panel.Size = UDim2.new(0.92, 0, 0, 210)
panel.Position = UDim2.new(0.04, 0, 1, -230)
panel.BackgroundColor3 = Color3.fromRGB(20, 24, 34)
panel.Parent = gui
Instance.new("UICorner", panel).CornerRadius = UDim.new(0, 14)
local title = Instance.new("TextButton")
title.Size = UDim2.new(1, -100, 0, 40)
title.BackgroundTransparency = 1
title.TextColor3 = Color3.new(1, 1, 1)
title.TextSize = 18
title.Parent = panel
local hide = Instance.new("TextButton")
hide.Size = UDim2.fromOffset(90, 32)
hide.Position = UDim2.new(1, -95, 0, 4)
hide.Text = "Hide / Show"
hide.Parent = panel
local keys = Instance.new("Frame")
keys.Size = UDim2.new(1, -20, 1, -100)
keys.Position = UDim2.fromOffset(10, 50)
keys.BackgroundTransparency = 1
keys.Parent = panel
local defs = {}
for _, item in ipairs(root:WaitForChild("Instruments"):GetChildren()) do
	if item:IsA("StringValue") then
		local ok, definition = pcall(function()
			return Http:JSONDecode(item.Value)
		end)
		if ok and #Core.validate(definition) == 0 and definition.name == item.Name then
			table.insert(defs, definition)
		else
			warn("Instrument Forge: skipped invalid definition " .. item.Name)
		end
	end
end
table.sort(defs, function(a, b)
	return a.name < b.name
end)
if #defs == 0 then
	gui:Destroy()
	return
end
local definitionByName = {}
for _, definition in ipairs(defs) do
	definitionByName[definition.name] = definition
end
local function clearPerformer(userId)
	local performance = remotePerformers[userId]
	if performance then
		performance.engine:destroy()
		remotePerformers[userId] = nil
	end
end
listen(remote.OnClientEvent, function(userId, action, name, token, note, velocity, sustain)
	if userId == Players.LocalPlayer.UserId then
		return
	end
	if action == "panic" then
		clearPerformer(userId)
		return
	end
	local performer = remotePerformers[userId]
	if action == "on" then
		local player = Players:GetPlayerByUserId(userId)
		local part = player and player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local definition = definitionByName[name]
		if not part or not definition then
			return
		end
		if performer and (performer.name ~= name or performer.part ~= part) then
			clearPerformer(userId)
			performer = nil
		end
		if not performer then
			performer = {
				name = name,
				part = part,
				engine = Engine.new(definition, part, Core.hearingDistance(root:GetAttribute("HearingDistance"))),
				voices = {},
			}
			remotePerformers[userId] = performer
		end
		performer.engine:setSustain(sustain == true)
		local voice = performer.engine:noteOn(note, velocity)
		performer.voices[token] = voice
	elseif performer and performer.name == name and action == "off" then
		local voice = performer.voices[token]
		if voice then
			performer.engine:noteOff(voice)
			performer.voices[token] = nil
		end
	elseif performer and performer.name == name and action == "sustain" then
		performer.engine:setSustain(token == true)
	end
end)
listen(Players.PlayerRemoving, function(player)
	clearPerformer(player.UserId)
end)
local index, engine, def, octave = 1, nil, nil, 0
local held = {}
local connections = {}
local function release(token)
	if held[token] then
		local voice = held[token]
		engine:noteOff(voice)
		if networkHeld[voice] then
			remote:FireServer("off", def.name, networkHeld[voice])
			networkHeld[voice] = nil
		end
		held[token] = nil
	end
end
local function setSustain(on)
	engine:setSustain(on)
	remote:FireServer("sustain", def.name, on)
end
local function panic()
	if controls then
		controls:releaseAll()
	end
	remote:FireServer("panic")
	table.clear(networkHeld)
	if engine then
		engine:panic()
	end
	table.clear(held)
end
local CollectionService = game:GetService("CollectionService")
local boundParts, partObservers, flashing = {}, {}, {}
local function removePart(part)
	local entry = partObservers[part]
	if not entry then
		return
	end
	if entry.bucket then
		entry.bucket[part] = nil
	end
	for _, connection in ipairs(entry.connections) do
		connection:Disconnect()
	end
	partObservers[part] = nil
end
local function indexPart(part)
	if not part:IsA("BasePart") or partObservers[part] then
		return
	end
	if not part:GetAttribute("InstrumentForgeName") and not CollectionService:HasTag(part, "InstrumentForgePart") then
		return
	end
	local entry = { connections = {} }
	partObservers[part] = entry
	local function refresh()
		if entry.bucket then
			entry.bucket[part] = nil
		end
		local name, note = part:GetAttribute("InstrumentForgeName"), part:GetAttribute("InstrumentForgeNote")
		if type(name) == "string" and type(note) == "number" then
			boundParts[name] = boundParts[name] or {}
			boundParts[name][note] = boundParts[name][note] or {}
			entry.bucket = boundParts[name][note]
			entry.bucket[part] = true
		end
	end
	table.insert(entry.connections, part:GetAttributeChangedSignal("InstrumentForgeName"):Connect(refresh))
	table.insert(entry.connections, part:GetAttributeChangedSignal("InstrumentForgeNote"):Connect(refresh))
	refresh()
end
for _, part in ipairs(workspace:GetDescendants()) do
	indexPart(part)
end
listen(workspace.DescendantAdded, indexPart)
listen(workspace.DescendantRemoving, removePart)
listen(CollectionService:GetInstanceAddedSignal("InstrumentForgePart"), function(part)
	if part:IsDescendantOf(workspace) then
		indexPart(part)
	end
end)
local function hit(token, note, velocity)
	if held[token] then
		return
	end
	held[token] = engine:noteOn(note, velocity)
	if held[token] then
		outgoingSerial = outgoingSerial % 2147483647 + 1
		networkHeld[held[token]] = outgoingSerial
		remote:FireServer("on", def.name, outgoingSerial, note, velocity)
		if engine.sustain then
			remote:FireServer("sustain", def.name, true)
		end
	end
	-- Model bindings are client-local color pulses, never transform anchored geometry.
	for part in pairs((boundParts[def.name] or {})[note] or {}) do
		if not flashing[part] then
			local entry = { color = part.Color }
			flashing[part] = entry
			part.Color = Color3.fromRGB(93, 230, 187)
			entry.timer = task.delay(0.12, function()
				flashing[part] = nil
				if part.Parent then
					part.Color = entry.color
				end
			end)
		end
	end
end
local function draw()
	for _, c in ipairs(connections) do
		c:Disconnect()
	end
	table.clear(connections)
	keys:ClearAllChildren()
	title.Text = def.name .. "  •  " .. def.kind .. "  ▸"
	local count = def.kind == "Keyboard" and 12 or #def.samples
	panel.Size = UDim2.new(0.92, 0, 0, def.touchHeight or 240)
	panel.BackgroundTransparency = def.touchTransparency or 0.05
	panel.Position = UDim2.new(0.04, 0, 1, keys.Visible and -(panel.Size.Y.Offset + 20) or -45)
	local whiteCount = 0
	for i = 1, count do
		local note = def.base + octave * 12 + i - 1
		if not table.find({ 1, 3, 6, 8, 10 }, note % 12) then
			whiteCount += 1
		end
	end
	local whiteIndex = 0
	for i = 1, count do
		local note = def.kind == "Keyboard" and def.base + octave * 12 + i - 1 or def.samples[i].root
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1 / count, -4, 1, 0)
		b.Position = UDim2.new((i - 1) / count, 2, 0, 0)
		local black = table.find({ 1, 3, 6, 8, 10 }, note % 12) ~= nil
		if def.kind == "Keyboard" then
			if black then
				b.Size = UDim2.new(0.6 / whiteCount, -2, 0.62, 0)
				b.Position = UDim2.new(math.clamp((whiteIndex - 0.3) / whiteCount, 0, 1 - 0.6 / whiteCount), 1, 0, 0)
				b.ZIndex = 3
			else
				b.Size = UDim2.new(1 / whiteCount, -3, 1, 0)
				b.Position = UDim2.new(whiteIndex / whiteCount, 1, 0, 0)
				whiteIndex += 1
			end
			b.TextYAlignment = Enum.TextYAlignment.Bottom
		else
			local columns = math.min(4, count)
			local rows = math.ceil(count / columns)
			b.Size = UDim2.new(1 / columns, -6, 1 / rows, -6)
			b.Position = UDim2.new(((i - 1) % columns) / columns, 3, math.floor((i - 1) / columns) / rows, 3)
		end
		b.BackgroundColor3 = black and Color3.fromRGB(48, 56, 74) or Color3.fromRGB(225, 235, 239)
		b.TextColor3 = black and Color3.new(1, 1, 1) or Color3.fromRGB(20, 24, 34)
		b.Text = (def.kind == "Keyboard" and Core.note(note) or def.samples[i].name) .. "\n" .. (def.bindings[i] or "")
		if def.touchLabels == false then
			b.Text = ""
		end
		b.TextSize = 12
		b.TextWrapped = true
		b.Parent = keys
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
		table.insert(
			connections,
			b.InputBegan:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					hit(input, note, 100)
				end
			end)
		)
	end
end
local function selectInstrument()
	if controls then
		controls:unbind()
	end
	panic()
	if engine then
		engine:destroy()
	end
	def = defs[index]
	octave = 0
	engine = Engine.new(def)
	draw()
	if syncControls then
		syncControls()
	end
end
selectInstrument()
local function control(text, x, callback)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0.31, 0, 0, 30)
	b.Position = UDim2.new(x, 0, 1, -38)
	b.Text = text
	b.TextSize = 13
	b.BackgroundColor3 = Color3.fromRGB(42, 54, 68)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Parent = panel
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
	b.Activated:Connect(callback)
	return b
end
control("Octave −", 0.02, function()
	if def.kind == "Keyboard" then
		panic()
		octave = Core.octave(def.base, octave - 1)
		draw()
	end
end)
control("Sustain", 0.345, function()
	setSustain(not engine.sustain)
end)
control("Octave +", 0.67, function()
	if def.kind == "Keyboard" then
		panic()
		octave = Core.octave(def.base, octave + 1)
		draw()
	end
end)
title.Activated:Connect(function()
	index = index % #defs + 1
	selectInstrument()
end)
hide.Activated:Connect(function()
	panic()
	keys.Visible = not keys.Visible
	syncControls()
	panel.Position = UDim2.new(0.04, 0, 1, keys.Visible and -(panel.Size.Y.Offset + 20) or -45)
end)
controls = InputController.new(Actions, UIS, function(key)
	if key == "Space" or key == "ButtonL2" then
		setSustain(true)
		return
	end
	if def.kind == "Keyboard" and (key == "Z" or key == "X" or key == "DPadLeft" or key == "DPadRight") then
		panic()
		octave = Core.octave(def.base, octave + ((key == "Z" or key == "DPadLeft") and -1 or 1))
		draw()
		return
	end
	local i = table.find(def.bindings, key) or table.find(def.gamepad, key)
	if i then
		local note = def.kind == "Keyboard" and def.base + octave * 12 + i - 1
			or (def.samples[i] and def.samples[i].root)
		if note then
			hit(key, note, UIS:IsKeyDown(Enum.KeyCode.LeftShift) and 55 or 110)
		end
	end
end, function(key)
	release(key)
	if key == "Space" or key == "ButtonL2" then
		setSustain(false)
	end
end)
syncControls = function()
	if keys.Visible and gui.Enabled then
		controls:bind(def)
	else
		controls:unbind()
	end
end
syncControls()
listen(gui:GetPropertyChangedSignal("Enabled"), function()
	panic()
	syncControls()
end)
listen(UIS.TextBoxFocused, panic)
listen(UIS.InputEnded, function(input)
	-- Mouse/touch voices have InputObject tokens; keyboard/gamepad are owned by CAS.
	release(input)
end)

listen(UIS.WindowFocusReleased, panic)
listen(Players.LocalPlayer.CharacterRemoving, panic)
script.Destroying:Connect(function()
	controls:unbind()
	for _, connection in ipairs(lifetime) do
		connection:Disconnect()
	end
	for part in pairs(partObservers) do
		removePart(part)
	end
	for part, entry in pairs(flashing) do
		task.cancel(entry.timer)
		if part.Parent then
			part.Color = entry.color
		end
	end
	panic()
	for userId in pairs(remotePerformers) do
		clearPerformer(userId)
	end
	engine:destroy()
	gui:Destroy()
end)

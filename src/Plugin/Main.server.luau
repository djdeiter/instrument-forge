-- Instrument Forge (c) 2026 Los Palmos LLC. All rights reserved.
-- Licensed for use in your own Roblox experiences under the Instrument Forge EULA.
-- Do not redistribute this code as a standalone tool or kit.
local Http = game:GetService("HttpService")
local Selection = game:GetService("Selection")
local History = game:GetService("ChangeHistoryService")
local CollectionService = game:GetService("CollectionService")
local Core = require(script.Parent.Core)
local Engine = require(script.Parent.Engine)
local StarterPresets = require(script.Parent.StarterPresets)
local toolbar = plugin:CreateToolbar("Instrument Forge")
local toggle = toolbar:CreateButton("InstrumentForge", "Build a playable instrument in minutes", "", "Instrument Forge")
local widget = plugin:CreateDockWidgetPluginGuiAsync(
	"InstrumentForge.v2",
	-- Side docks can ignore the requested minimum width and crush the editor
	-- into Studio's existing Properties column. Start with a readable window.
	-- The draft settings key stays unchanged when migrating the window layout.
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Float, false, false, 700, 760, 440, 400)
)
widget.Title = "Instrument Forge"
toggle.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
local colors = {
	bg = Color3.fromRGB(17, 21, 30),
	card = Color3.fromRGB(29, 35, 47),
	text = Color3.fromRGB(231, 239, 245),
	muted = Color3.fromRGB(150, 167, 185),
	accent = Color3.fromRGB(84, 224, 184),
}
local draft = StarterPresets.get("Soft Keys")
local saved = plugin:GetSetting("InstrumentForge.Draft.v1")
if type(saved) == "string" then
	local ok, value = pcall(function()
		return Http:JSONDecode(saved)
	end)
	if ok and Core.schema(value) then
		draft = value
	end
end
local selected = 1
local tab = "Samples"
local preview
local status = "Starter sounds included. Verify audio access in your experience before publishing."
local undo, redo = {}, {}
local render
local finishDrag
local canvasView
local renderedTab
local rendering = false
local function encode()
	return Http:JSONEncode(draft)
end
local function save()
	plugin:SetSetting("InstrumentForge.Draft.v1", encode())
end
local function change(fn)
	table.insert(undo, encode())
	if #undo > 60 then
		table.remove(undo, 1)
	end
	table.clear(redo)
	if preview then
		preview:destroy()
		preview = nil
	end
	fn()
	save()
	render()
end
local function obj(class, parent, props)
	local o = Instance.new(class)
	for k, v in pairs(props or {}) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o)
	obj("UICorner", o, { CornerRadius = UDim.new(0, 7) })
end
local function label(parent, text, height, color)
	return obj("TextLabel", parent, {
		Size = UDim2.new(1, 0, 0, height or 24),
		BackgroundTransparency = 1,
		Text = text,
		TextColor3 = color or colors.text,
		TextSize = 14,
		Font = Enum.Font.Gotham,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
	})
end
local function button(parent, text, fn, width)
	local b = obj("TextButton", parent, {
		Size = UDim2.new(width or 1, width and -6 or 0, 0, 32),
		BackgroundColor3 = colors.card,
		TextColor3 = colors.text,
		Text = text,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		AutoButtonColor = true,
	})
	corner(b)
	b.Activated:Connect(fn)
	return b
end
local function row(parent, height)
	local r = obj("Frame", parent, { Size = UDim2.new(1, 0, 0, height or 34), BackgroundTransparency = 1 })
	obj("UIListLayout", r, {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	return r
end
local function field(parent, title, value, callback)
	local r = row(parent, 36)
	local l = label(r, title, 32, colors.muted)
	l.Size = UDim2.new(0.4, 0, 1, 0)
	local t = obj("TextBox", r, {
		Size = UDim2.new(0.6, -6, 1, 0),
		BackgroundColor3 = colors.card,
		TextColor3 = colors.text,
		Text = tostring(value),
		ClearTextOnFocus = false,
		Font = Enum.Font.Code,
		TextSize = 14,
	})
	corner(t)
	t.FocusLost:Connect(function()
		if rendering or t.Text == tostring(value) then
			return
		end
		callback(t.Text)
	end)
end
local function numeric(parent, title, owner, key, min, max, integer)
	field(parent, title, owner[key], function(text)
		local n = tonumber(text)
		if n and n == n and n >= min and n <= max then
			change(function()
				owner[key] = integer and math.floor(n) or n
			end)
		else
			status = title .. " must be " .. min .. "–" .. max .. "."
			render()
		end
	end)
end
local function audition(note)
	if not preview then
		preview = Engine.new(draft)
	end
	local id = preview:noteOn(note, 100)
	if id then
		local current = preview
		task.delay(0.6, function()
			current:noteOff(id)
		end)
	else
		status = "No valid sample covers " .. Core.note(note) .. " at velocity 100."
	end
end
local function generate()
	local errors = Core.validate(draft)
	if #errors > 0 then
		status = table.concat(errors, "\n")
		render()
		return
	end
	if game:GetService("RunService"):IsRunning() then
		status = "Stop Play before generating."
		render()
		return
	end
	local recording = History:TryBeginRecording("InstrumentForgeGenerate", "Generate instrument")
	if not recording then
		status = "Studio cannot start an undo recording right now."
		render()
		return
	end
	local ok, err = pcall(function()
		local serverScripts = game:GetService("ServerScriptService")
		local oldServer = serverScripts:FindFirstChild("InstrumentForgeServer")
		if oldServer and oldServer:GetAttribute("InstrumentForgeManaged") ~= true then
			error("An unmanaged InstrumentForgeServer already exists.")
		end
		local oldClient = game:GetService("StarterPlayer").StarterPlayerScripts:FindFirstChild("InstrumentForgeClient")
		if oldClient and oldClient:GetAttribute("InstrumentForgeManaged") ~= true then
			error("An unmanaged InstrumentForgeClient already exists.")
		end
		local storage = game:GetService("ReplicatedStorage")
		local root = storage:FindFirstChild("InstrumentForge")
		if root and root:GetAttribute("InstrumentForgeManaged") ~= true then
			error("ReplicatedStorage.InstrumentForge is not managed by this plugin.")
		end
		if not root then
			root = Instance.new("Folder")
			root.Name = "InstrumentForge"
			root:SetAttribute("InstrumentForgeManaged", true)
			root.Parent = storage
		end
		for _, name in ipairs({ "Core", "Engine", "NetworkGuard", "InputController" }) do
			local old = root:FindFirstChild(name)
			if old then
				old:Destroy()
			end
			local m = script.Parent[name]:Clone()
			m.Parent = root
		end
		local defs = root:FindFirstChild("Instruments") or Instance.new("Folder")
		defs.Name = "Instruments"
		defs.Parent = root
		local existing = defs:FindFirstChild(draft.name)
		local value = existing or Instance.new("StringValue")
		value.Name = draft.name
		value.Value = encode()
		value.Parent = defs
		local playerScripts = game:GetService("StarterPlayer").StarterPlayerScripts
		local client = playerScripts:FindFirstChild("InstrumentForgeClient")
		if client and client:GetAttribute("InstrumentForgeManaged") ~= true then
			error("An unmanaged InstrumentForgeClient already exists.")
		end
		if client then
			client:Destroy()
		end
		client = script.Parent.Client:Clone()
		client.Name = "InstrumentForgeClient"
		client.Enabled = true
		client:SetAttribute("InstrumentForgeManaged", true)
		client.Parent = playerScripts
		if oldServer then
			oldServer:Destroy()
		end
		local server = script.Parent.Server:Clone()
		server.Name = "InstrumentForgeServer"
		server.Enabled = true
		server:SetAttribute("InstrumentForgeManaged", true)
		server.Parent = serverScripts
		if not root:GetAttribute("HearingDistance") then
			root:SetAttribute("HearingDistance", 150)
		end
		Selection:Set({ value })
	end)
	History:FinishRecording(
		recording,
		ok and Enum.FinishRecordingOperation.Commit or Enum.FinishRecordingOperation.Cancel
	)
	status = ok
			and "Generated! Press Play. Click the instrument title to switch instruments. Studio Undo reverses generation."
		or tostring(err)
	render()
end
render = function()
	if finishDrag then
		finishDrag(false)
	end
	local scroll = canvasView and renderedTab == tab and canvasView.CanvasPosition or Vector2.zero
	rendering = true
	widget:ClearAllChildren()
	local canvas = obj("ScrollingFrame", widget, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = colors.bg,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
	})
	canvasView = canvas
	renderedTab = tab
	obj("UIPadding", canvas, {
		PaddingTop = UDim.new(0, 18),
		PaddingBottom = UDim.new(0, 20),
		PaddingLeft = UDim.new(0, 18),
		PaddingRight = UDim.new(0, 18),
	})
	obj("UIListLayout", canvas, { Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder })
	label(canvas, "INSTRUMENT FORGE", 30, colors.accent).TextSize = 23
	label(canvas, "Samples into playable worlds", 22, colors.muted)
	local nav = row(canvas)
	for _, name in ipairs({ "Starters", "Samples", "Controls", "Build" }) do
		button(nav, (tab == name and "● " or "") .. name, function()
			tab = name
			render()
		end, 1 / 4)
	end
	local actions = row(canvas)
	button(actions, "Undo", function()
		if #undo > 0 then
			table.insert(redo, encode())
			draft = Http:JSONDecode(table.remove(undo))
			selected = 1
			if preview then
				preview:destroy()
				preview = nil
			end
			save()
			render()
		end
	end, 0.5)
	button(actions, "Redo", function()
		if #redo > 0 then
			table.insert(undo, encode())
			draft = Http:JSONDecode(table.remove(redo))
			selected = 1
			if preview then
				preview:destroy()
				preview = nil
			end
			save()
			render()
		end
	end, 0.5)
	field(canvas, "Instrument name", draft.name, function(t)
		change(function()
			draft.name = t
		end)
	end)
	if tab == "Starters" then
		label(canvas, "ORIGINAL STARTER SOUND PACK", 26, colors.accent)
		label(
			canvas,
			"Choose a preset to replace this draft. Undo restores it. Audio must be permitted in your experience.",
			48,
			colors.muted
		)
		for _, name in ipairs(StarterPresets.names) do
			button(canvas, "Load " .. name, function()
				change(function()
					draft = StarterPresets.get(name)
					selected = 1
					tab = "Samples"
					status = "Loaded " .. name .. ". Validate and generate in Build."
				end)
			end)
		end
	elseif tab == "Samples" then
		local types = row(canvas)
		for _, kind in ipairs({ "Keyboard", "Drum Kit", "Sampler Pads", "Custom" }) do
			button(types, kind, function()
				change(function()
					draft = Core.new(kind)
					selected = 1
				end)
			end, 0.25)
		end
		label(canvas, draft.kind .. "  /  SAMPLE LIBRARY", 24, colors.accent)
		for i, s in ipairs(draft.samples) do
			button(
				canvas,
				(selected == i and "▸ " or "")
					.. s.name
					.. "   "
					.. Core.note(s.low)
					.. " – "
					.. Core.note(s.high)
					.. "   v"
					.. s.vmin
					.. "–"
					.. s.vmax
					.. (s.enabled and "" or "  [off]"),
				function()
					selected = i
					render()
				end
			)
		end
		local tools = row(canvas)
		button(tools, "+ Sample / layer", function()
			if #draft.samples >= 128 then
				status = "Limit: 128 sample rows."
				render()
				return
			end
			change(function()
				local s = Http:JSONDecode(Http:JSONEncode(draft.samples[selected] or Core.new("Keyboard").samples[1]))
				s.name = "New sample"
				table.insert(draft.samples, s)
				selected = #draft.samples
			end)
		end, 0.5)
		button(tools, "Auto-map roots", function()
			change(function()
				Core.automap(draft)
			end)
		end, 0.5)
		local s = draft.samples[selected]
		if s then
			field(canvas, "Sample name", s.name, function(t)
				change(function()
					s.name = t
				end)
			end)
			field(canvas, "Audio IDs • comma = takes", table.concat(s.assets, ","), function(t)
				change(function()
					s.assets = {}
					for token in t:gmatch("[^,]+") do
						table.insert(s.assets, token:match("^%s*(.-)%s*$"))
					end
					if #s.assets == 0 then
						s.assets = { "" }
					end
				end)
			end)
			numeric(canvas, "Root MIDI note (C4 = 60)", s, "root", 0, 127, true)
			numeric(canvas, "Range low", s, "low", 0, 127, true)
			numeric(canvas, "Range high", s, "high", 0, 127, true)
			numeric(canvas, "Transpose semitones", s, "transpose", -48, 48, true)
			numeric(canvas, "Velocity minimum", s, "vmin", 1, 127, true)
			numeric(canvas, "Velocity maximum", s, "vmax", 1, 127, true)
			local opts = row(canvas)
			button(opts, s.enabled and "Enabled ✓" or "Disabled", function()
				change(function()
					s.enabled = not s.enabled
				end)
			end, 1 / 4)
			button(opts, s.loop and "Loop ✓" or "One shot", function()
				change(function()
					s.loop = not s.loop
				end)
			end, 1 / 4)
			button(opts, "Delete", function()
				change(function()
					table.remove(draft.samples, selected)
					selected = math.max(1, selected - 1)
				end)
			end, 1 / 4)
			label(canvas, "RANGE MAP  •  click to preview  •  drag green range handles", 26, colors.muted)
			local map = obj(
				"Frame",
				canvas,
				{ Size = UDim2.new(1, 0, 0, 86), BackgroundColor3 = colors.card, ClipsDescendants = true }
			)
			for n = 21, 108 do
				local covered = Core.select(draft, n, 100, {})
				local key = obj("TextButton", map, {
					Size = UDim2.new(1 / 88, -1, 0, 53),
					Position = UDim2.new((n - 21) / 88, 0, 0, 0),
					Text = n % 12 == 0 and "C" or "",
					TextSize = 10,
					BackgroundColor3 = covered and colors.muted or Color3.fromRGB(100, 50, 65),
					TextColor3 = colors.bg,
				})
				key.Activated:Connect(function()
					audition(n)
				end)
			end
			local bar = obj("Frame", map, {
				Size = UDim2.new((s.high - s.low + 1) / 88, 0, 0, 20),
				Position = UDim2.new((s.low - 21) / 88, 0, 0, 60),
				BackgroundColor3 = colors.accent,
			})
			for _, edge in ipairs({ "low", "high" }) do
				local handle = obj("TextButton", bar, {
					Size = UDim2.fromOffset(15, 24),
					Position = edge == "low" and UDim2.fromOffset(0, -2) or UDim2.new(1, -15, 0, -2),
					Text = "↔",
					BackgroundColor3 = colors.text,
				})
				handle.InputBegan:Connect(function(input)
					if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
						return
					end
					if finishDrag then
						finishDrag(false)
					end
					local before = encode()
					local capture = obj(
						"Frame",
						widget,
						{ Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Active = true, ZIndex = 100 }
					)
					local moved, ended, focus, leaving, originalEnd
					finishDrag = function(redraw)
						moved:Disconnect()
						ended:Disconnect()
						focus:Disconnect()
						leaving:Disconnect()
						originalEnd:Disconnect()
						capture:Destroy()
						finishDrag = nil
						if encode() ~= before then
							table.insert(undo, before)
							if #undo > 60 then
								table.remove(undo, 1)
							end
							table.clear(redo)
							save()
						end
						if preview then
							preview:destroy()
							preview = nil
						end
						if redraw then
							render()
						end
					end
					moved = capture.InputChanged:Connect(function(m)
						if m.UserInputType == Enum.UserInputType.MouseMovement and map.AbsoluteSize.X > 0 then
							local n = math.clamp(
								math.floor((m.Position.X - map.AbsolutePosition.X) / map.AbsoluteSize.X * 88) + 21,
								21,
								108
							)
							s[edge] = edge == "low" and math.min(n, s.high) or math.max(n, s.low)
							bar.Position = UDim2.new((s.low - 21) / 88, 0, 0, 60)
							bar.Size = UDim2.new(math.max(0, (s.high - s.low + 1) / 88), 0, 0, 20)
						end
					end)
					ended = capture.InputEnded:Connect(function(m)
						if m.UserInputType == Enum.UserInputType.MouseButton1 and finishDrag then
							finishDrag(true)
						end
					end)
					leaving = capture.MouseLeave:Connect(function()
						if finishDrag then
							finishDrag(true)
						end
					end)
					originalEnd = input.Changed:Connect(function()
						if
							(
								input.UserInputState == Enum.UserInputState.End
								or input.UserInputState == Enum.UserInputState.Cancel
							) and finishDrag
						then
							finishDrag(true)
						end
					end)
					focus = widget.WindowFocusReleased:Connect(function()
						if finishDrag then
							finishDrag(true)
						end
					end)
				end)
			end
			button(canvas, "Preview " .. Core.note(s.root) .. "  /  velocity 100", function()
				audition(s.root)
			end)
		end
	elseif tab == "Controls" then
		numeric(canvas, "Polyphony", draft, "polyphony", 1, 64, true)
		numeric(canvas, "Attack seconds", draft, "attack", 0, 5, false)
		numeric(canvas, "Release seconds", draft, "release", 0, 10, false)
		numeric(canvas, "Master volume", draft, "volume", 0, 1, false)
		numeric(canvas, "Base MIDI note", draft, "base", 36, 84, true)
		draft.touchHeight = draft.touchHeight or 240
		draft.touchTransparency = draft.touchTransparency or 0.05
		numeric(canvas, "Touch panel height", draft, "touchHeight", 160, 400, true)
		numeric(canvas, "Touch transparency", draft, "touchTransparency", 0, 0.8, false)
		button(canvas, draft.touchLabels == false and "Touch labels: off" or "Touch labels: on", function()
			change(function()
				draft.touchLabels = not (draft.touchLabels ~= false)
			end)
		end)

		field(canvas, "Keyboard bindings", table.concat(draft.bindings, ","), function(t)
			local result = {}
			for key in t:gmatch("[^,%s]+") do
				local valid = pcall(function()
					return Enum.KeyCode[key]
				end)
				if not valid or table.find(result, key) then
					status = "Unknown or repeated KeyCode: " .. key
					render()
					return
				end
				table.insert(result, key)
			end
			change(function()
				draft.bindings = result
			end)
		end)
		field(canvas, "Gamepad bindings", table.concat(draft.gamepad, ","), function(t)
			local result = {}
			for key in t:gmatch("[^,%s]+") do
				local valid = pcall(function()
					return Enum.KeyCode[key]
				end)
				if not valid or table.find(result, key) then
					status = "Unknown or repeated KeyCode: " .. key
					render()
					return
				end
				table.insert(result, key)
			end
			change(function()
				draft.gamepad = result
			end)
		end)
		label(
			canvas,
			"Z / X or D-pad: octave • Space / L2: sustain\nShift: softer velocity • Touch: multi-touch keys or pads",
			58,
			colors.muted
		)
	else
		label(canvas, "BUILD YOUR INSTRUMENT", 28, colors.accent)
		button(canvas, "Validate sample map", function()
			local errors = Core.validate(draft)
			local gaps = 0
			for n = 21, 108 do
				if not Core.select(draft, n, 100, {}) then
					gaps += 1
				end
			end
			status = #errors > 0 and table.concat(errors, "\n")
				or "Valid configuration. "
					.. gaps
					.. " uncovered notes in A0–C8 at velocity 100. Audio permissions must be checked in Play."
			render()
		end)
		button(canvas, "Generate / update instrument", generate).BackgroundColor3 = Color3.fromRGB(34, 108, 89)
		button(canvas, "Load selected generated instrument", function()
			local item = Selection:Get()[1]
			if item and item:IsA("StringValue") then
				local ok, value = pcall(function()
					return Http:JSONDecode(item.Value)
				end)
				if ok and Core.schema(value) then
					change(function()
						draft = value
						selected = 1
					end)
					return
				end
			end
			status = "Select a generated StringValue under ReplicatedStorage / InstrumentForge / Instruments."
			render()
		end)
		button(canvas, "Bind selected parts to current sample", function()
			local s = draft.samples[selected]
			if not s then
				return
			end
			local rec = History:TryBeginRecording("ForgeBind", "Bind instrument parts")
			if not rec then
				return
			end
			local count = 0
			for _, part in ipairs(Selection:Get()) do
				if part:IsA("BasePart") then
					part:SetAttribute("InstrumentForgeName", draft.name)
					part:SetAttribute("InstrumentForgeNote", s.root)
					CollectionService:AddTag(part, "InstrumentForgePart")
					count += 1
				end
			end
			History:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
			status = "Bound " .. count .. " parts to " .. Core.note(s.root) .. ". They pulse during local playback."
			render()
		end)
		label(
			canvas,
			"Generation installs shared modules, instrument definitions, and one player controller. Multiple instruments share the runtime. Generate with the same name to update; a new name creates another instrument.",
			90,
			colors.muted
		)
		label(
			canvas,
			"Use audio assets your experience is permitted to play. Pitch shifting changes duration as well as pitch. Nearby players hear server-validated spatial performances. Set HearingDistance on the generated folder to adjust the audience radius.",
			85,
			colors.muted
		)
	end
	label(canvas, status, math.max(50, math.ceil(#status / 55) * 20), colors.accent)
	button(canvas, "Stop all preview audio", function()
		if preview then
			preview:panic()
		end
	end)
	canvas.CanvasPosition = scroll
	rendering = false
end
widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	if not widget.Enabled and finishDrag then
		finishDrag(true)
	end
	toggle:SetActive(widget.Enabled)
	if not widget.Enabled and preview then
		preview:panic()
	end
end)
plugin.Unloading:Connect(function()
	if finishDrag then
		finishDrag(false)
	end
	if preview then
		preview:destroy()
	end
	save()
end)
render()

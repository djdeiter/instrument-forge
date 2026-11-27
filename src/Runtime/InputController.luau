-- Instrument Forge (c) 2026 Los Palmos LLC. All rights reserved.
-- Licensed for use in your own Roblox experiences under the Instrument Forge EULA.
-- Do not redistribute this code as a standalone tool or kit.
-- Own only instrument bindings; leave Roblox's movement actions installed beneath us.
local InputController = {}
InputController.__index = InputController
local ACTION = "InstrumentForge.Play"
function InputController.new(actions, input, onPress, onRelease)
	return setmetatable(
		{ actions = actions, input = input, onPress = onPress, onRelease = onRelease, pressed = {}, bound = false },
		InputController
	)
end
function InputController:releaseAll()
	local pressed = self.pressed
	self.pressed = {}
	for key in pairs(pressed) do
		self.onRelease(key)
	end
end
function InputController:unbind()
	self:releaseAll()
	if self.bound then
		self.bound = false
		self.actions:UnbindAction(ACTION)
	end
end
function InputController:bind(definition)
	self:unbind()
	local keys, seen = {}, {}
	local function add(name)
		local ok, key = pcall(function()
			return Enum.KeyCode[name]
		end)
		if ok and key ~= Enum.KeyCode.Unknown and not seen[name] then
			seen[name] = true
			table.insert(keys, key)
		end
	end
	for _, name in ipairs(definition.bindings) do
		add(name)
	end
	for _, name in ipairs(definition.gamepad) do
		add(name)
	end
	for _, name in ipairs({ "Space", "ButtonL2", "LeftShift" }) do
		add(name)
	end
	if definition.kind == "Keyboard" then
		for _, name in ipairs({ "Z", "X", "DPadLeft", "DPadRight" }) do
			add(name)
		end
	end
	self.bound = true
	self.actions:BindActionAtPriority(ACTION, function(_, state, input)
		if state == Enum.UserInputState.Cancel then
			-- Roblox may send Cancel with Unknown instead of the original key.
			self:releaseAll()
			return Enum.ContextActionResult.Sink
		end
		local key = input.KeyCode.Name
		if state == Enum.UserInputState.End and self.pressed[key] then
			self.pressed[key] = nil
			self.onRelease(key)
			return Enum.ContextActionResult.Sink
		end
		if not self.bound or self.input:GetFocusedTextBox() then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin and not self.pressed[key] then
			self.pressed[key] = true
			self.onPress(key)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, table.unpack(keys))
end
return InputController

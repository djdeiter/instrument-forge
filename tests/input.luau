local keyNames = {
	"A",
	"W",
	"S",
	"D",
	"Space",
	"ButtonA",
	"ButtonL2",
	"LeftShift",
	"Z",
	"X",
	"DPadLeft",
	"DPadRight",
	"Q",
	"Unknown",
}
local Enum = {
	KeyCode = {},
	UserInputState = { Begin = "Begin", End = "End", Cancel = "Cancel", Change = "Change" },
	ContextActionResult = { Sink = "Sink", Pass = "Pass" },
	ContextActionPriority = { High = { Value = 3000 } },
}
for _, name in ipairs(keyNames) do
	Enum.KeyCode[name] = { Name = name }
end
setmetatable(Enum.KeyCode, {
	__index = function(_, name)
		error("Invalid enum: " .. name)
	end,
})
-- INPUT_INSERT
local actions = {}
function actions:BindActionAtPriority(name, callback, touch, priority, ...)
	self.name = name
	self.callback = callback
	self.priority = priority
	self.keys = { ... }
	assert(not touch, "Custom touch controls remain independent")
end
function actions:UnbindAction(name)
	assert(name == self.name)
	self.callback = nil
	self.keys = {}
end
local focused = false
local input = {
	GetFocusedTextBox = function()
		return focused
	end,
}
local presses, releases = {}, {}
local movement = 0
local controller = InputController.new(actions, input, function(key)
	table.insert(presses, key)
end, function(key)
	table.insert(releases, key)
end)
local function dispatch(name, state)
	local code = Enum.KeyCode[name]
	if actions.callback and table.find(actions.keys, code) then
		local result = actions.callback(actions.name, state, { KeyCode = code })
		if result == Enum.ContextActionResult.Sink then
			return result
		end
	end
	movement += 1
	return Enum.ContextActionResult.Pass
end
local checks = 0
local function check(value, message)
	assert(value, message)
	checks += 1
end
local def = { kind = "Keyboard", bindings = { "A", "W", "S", "D" }, gamepad = { "ButtonA" } }
controller:bind(def)
check(actions.priority > 2000, "Instrument precedes default movement priority")
for _, key in ipairs({ "A", "W", "S", "D", "Space", "ButtonA" }) do
	check(dispatch(key, "Begin") == "Sink", "Play key consumed: " .. key)
	check(dispatch(key, "End") == "Sink", "Release consumed: " .. key)
end
check(movement == 0 and #presses == 6 and #releases == 6, "Play actions do not reach movement/jump")
dispatch("A", "Begin")
dispatch("A", "Begin")
check(#presses == 7, "Repeat begin cannot duplicate notes")
actions.callback(actions.name, "Cancel", { KeyCode = Enum.KeyCode.Unknown })
check(releases[#releases] == "A" and next(controller.pressed) == nil, "Unknown-key cancel releases held notes")
focused = true
check(dispatch("W", "Begin") == "Pass" and #presses == 7, "Text focus does not play instrument")
focused = false
dispatch("Space", "Begin")
focused = true
dispatch("Space", "End")
check(releases[#releases] == "Space", "Owned pedal release works after focus change")
focused = false
controller:unbind()
check(actions.callback == nil and dispatch("W", "Begin") == "Pass", "Hidden panel restores movement")
controller:bind({ kind = "Custom", bindings = { "Q", "bad enum" }, gamepad = {} })
check(dispatch("W", "Begin") == "Pass" and dispatch("Q", "Begin") == "Sink", "Rebinding captures only new play keys")
controller:unbind()
check(releases[#releases] == "Q", "Teardown releases active key")
print("PASS: " .. checks .. " input ownership assertions")

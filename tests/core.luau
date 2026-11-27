local Core = require("../src/Shared/Core")
local checks = 0
local function check(value, message)
	assert(value, message)
	checks += 1
end
check(Core.note(60) == "C4", "Middle C")
check(Core.note(21) == "A0", "Low A")
check(Core.asset(" 123 ") == "rbxassetid://123", "Numeric IDs")
check(Core.asset("rbxassetid://42") == "rbxassetid://42", "Asset URI")
check(Core.asset("0") == nil and Core.asset("https://bad") == nil, "Invalid IDs")
for _, kind in ipairs({ "Keyboard", "Drum Kit", "Sampler Pads", "Custom" }) do
	local d = Core.new(kind)
	check(#Core.validate(d) > 0, "Empty assets must block generation")
	for _, s in ipairs(d.samples) do
		s.assets = { "123" }
	end
	check(#Core.validate(d) == 0, "Valid preset " .. kind)
end
local d = Core.new("Keyboard")
d.samples[1].assets = { "123", "456" }
local counters = {}
check(Core.select(d, 60, 100, counters).asset == "rbxassetid://123", "First take")
check(Core.select(d, 60, 100, counters).asset == "rbxassetid://456", "Second take")
check(Core.select(d, 60, 100, counters).asset == "rbxassetid://123", "Wrap takes")
check(Core.select(d, 72, 100, {}).speed == 2, "Octave pitch")
check(Core.select(d, 48, 100, {}).speed == 0.5, "Lower octave")
d.samples[1].vmax = 45
local layer = table.clone(d.samples[1])
layer.vmin = 46
layer.vmax = 127
layer.assets = { "789" }
table.insert(d.samples, layer)
check(Core.select(d, 60, 45, {}).asset == "rbxassetid://123", "Soft boundary")
check(Core.select(d, 60, 46, {}).asset == "rbxassetid://789", "Hard boundary")
layer.root = 72
Core.automap(d)
check(d.samples[1].high == 66 and layer.low == 67, "Midpoint split")
check(Core.select(d, 66, 100, {}) == nil, "Velocity gaps retained")
layer.enabled = false
check(Core.select(d, 72, 100, {}) == nil, "Disabled sample")
d.samples[1].low = 90
d.samples[1].high = 20
check(#Core.validate(d) > 0, "Reversed range")
local clean = Core.new("Keyboard")
clean.samples[1].assets = { "123" }
clean.touchHeight = "huge"
check(not Core.schema(clean), "Reject malformed touch height")
clean.touchHeight = 240
clean.touchTransparency = 0 / 0
check(not Core.schema(clean), "Reject NaN opacity")
clean.touchTransparency = 0
clean.touchLabels = "yes"
check(not Core.schema(clean), "Reject malformed label flag")
clean.touchLabels = true
clean.bindings = { "A", "A" }
check(not Core.schema(clean), "Reject duplicate bindings")
check(Core.octave(84, 3) == 2, "High base cannot exceed MIDI 127")
check(Core.octave(36, -3) == -3, "Lowest legal octave preserved")
check(Core.hearingDistance(0 / 0) == 150 and Core.hearingDistance("bad") == 150, "Invalid hearing radius defaults")
check(Core.hearingDistance(9999) == 1000, "Radius upper bound")
print("PASS: " .. checks .. " mapping assertions")

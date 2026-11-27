local Guard = require("../src/Shared/NetworkGuard")
local Core = require("../src/Shared/Core")
local d = Core.new("Keyboard")
d.samples[1].assets = { "123" }
d.polyphony = 64
local defs = { Piano = d, Organ = d }
local checks = 0
local function check(v, msg)
	assert(v, msg)
	checks += 1
end
local state = Guard.new(0)
check(not Guard.accept(state, defs, 0, "on", "Missing", 1, 60, 100), "Reject unknown instrument")
check(not Guard.accept(state, defs, 0, "on", "Piano", 1, 0 / 0, 100), "Reject NaN")
check(not Guard.accept(state, defs, 0, "on", "Piano", 1, 60, 128), "Reject bad velocity")
check(not Guard.accept(state, defs, 0, "on", "Piano", 1, 200, 100), "Reject bad note")
check(not Guard.accept(state, defs, 0, "on", "Piano", 1, 60.5, 100), "Reject fractional note")
check(not Guard.accept(state, defs, 0, "on", "Piano", 1, 2, 100), "Reject uncovered note")
check(not Guard.accept(state, defs, 0, "on", {}, 1, 60, 100), "Reject malformed payload")
check(Guard.accept(state, defs, 0, "on", "Piano", 1, 60, 100), "Accept valid note")
check(not Guard.accept(state, defs, 0, "on", "Piano", 1, 60, 100), "Reject duplicate token")
check(not Guard.accept(state, defs, 0, "on", "Organ", 2, 60, 100), "Reject instrument swap with held notes")
check(not Guard.accept(state, defs, 0, "off", "Piano", 999), "Reject unknown note off")
check(Guard.accept(state, defs, 0, "sustain", "Piano", true), "Accept pedal")
check(not Guard.accept(state, defs, 0, "sustain", "Piano", true), "Ignore redundant pedal")
check(Guard.accept(state, defs, 0, "off", "Piano", 1), "Release tracked note")
check(Guard.accept(state, defs, 0, "panic"), "Panic clears pedal")
check(state.count == 0 and not state.sustain and state.instrument == nil, "Clean state")
check(not Guard.accept(state, defs, 0, "panic"), "Ignore redundant panic")
state = Guard.new(0)
for i = 1, 64 do
	check(Guard.accept(state, defs, 0, "on", "Piano", i, 60, 100), "Accept bounded held note")
end
check(not Guard.accept(state, defs, 0, "on", "Piano", 65, 60, 100), "Held note cap")
for i = 1, 64 do
	Guard.accept(state, defs, 0, "off", "Piano", i)
end
for i = 65, 80 do
	Guard.accept(state, defs, 0, "on", "Piano", i, 60, 100)
	Guard.accept(state, defs, 0, "off", "Piano", i)
end
check(not Guard.accept(state, defs, 0, "on", "Piano", 81, 60, 100), "Rate limit burst")
check(Guard.accept(state, defs, 0, "panic"), "Cleanup survives empty budget")
check(Guard.accept(state, defs, 1, "on", "Piano", 82, 60, 100), "Budget refills")
check(#Guard.expire(state, 60) == 0, "Not expired early")
check(#Guard.expire(state, 61) == 1 and state.count == 0, "Abandoned note expires")
local other = Guard.new(0)
check(Guard.accept(other, defs, 0, "on", "Piano", 82, 60, 100), "Player state isolation")
local session = Guard.new(0)
check(not Guard.accept(session, defs, 0, "sustain", nil, true), "Reject pedal without instrument")
check(Guard.accept(session, defs, 0, "on", "Piano", 1, 60, 100), "Start session")
Guard.accept(session, defs, 0, "off", "Piano", 1)
check(
	not Guard.accept(session, defs, 0, "on", "Organ", 2, 60, 100),
	"Require panic before replacing ringing instrument"
)
local budget = session.tokens
Guard.accept(session, defs, 0, "panic")
check(session.tokens == budget, "Panic cannot reset rate budget")
check(Guard.accept(session, defs, 0, "on", "Organ", 2, 60, 100), "Explicit switch works")
local flood = Guard.new(0)
for i = 1, 80 do
	Guard.accept(flood, defs, 0, "on", "Piano", i, 0, 100)
end
check(flood.tokens == 0 and flood.count == 0, "Uncovered note flood consumes scan budget")
check(not Guard.accept(flood, defs, 0, "on", "Piano", 81, 60, 100), "Coverage scan flood throttled")
print("PASS: " .. checks .. " network validation assertions")

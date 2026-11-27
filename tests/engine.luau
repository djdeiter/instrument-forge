-- Executed with the actual Engine module injected by scripts/test.py.
local callbacks = {}
local sounds = {}
local game = {
	GetService = function(_, name)
		if name == "TweenService" then
			return {
				Create = function(_, sound, _, target)
					return {
						Play = function()
							sound.Volume = target.Volume
						end,
						Cancel = function() end,
					}
				end,
			}
		end
		return {}
	end,
}
local TweenInfo = {
	new = function()
		return {}
	end,
}
local task = {
	cancel = function(timer)
		timer.cancelled = true
	end,
	delay = function(_, fn)
		local timer = { fn = fn, cancelled = false }
		table.insert(callbacks, timer)
		return timer
	end,
}
local Instance = {
	new = function(class)
		assert(class == "Sound")
		local sound = { Ended = {
			Connect = function(_, fn)
				return { Disconnect = function() end }
			end,
		} }
		function sound:Play()
			self.played = true
		end
		function sound:Destroy()
			self.destroyed = true
		end
		table.insert(sounds, sound)
		return sound
	end,
}
-- ENGINE_INSERT
local checks = 0
local function check(v, msg)
	assert(v, msg)
	checks += 1
end
local d = Core.new("Keyboard")
d.samples[1].assets = { "123" }
d.polyphony = 2
local e = Engine.new(d)
local a = e:noteOn(60, 100)
local b = e:noteOn(62, 100)
check(#e.voices == 2, "Two voices")
local c = e:noteOn(64, 100)
check(#e.voices == 2 and sounds[1].destroyed, "Steal oldest at limit")
e:setSustain(true)
e:noteOff(b)
check(not e.voices[1].held and not e.voices[1].releasing, "Pedal holds released key")
e:setSustain(false)
check(e.voices[1].releasing, "Pedal up releases voice")
e:noteOff(c)
check(e.voices[2].releasing, "Note off releases key")
e:panic()
check(#e.voices == 0 and not e.sustain, "Panic cleanup")
for _, timer in ipairs(callbacks) do
	if not timer.cancelled then
		timer.fn()
	end
end
check(#e.voices == 0, "Delayed cleanup is idempotent")
e:destroy()
check(e:noteOn(60, 100) == nil, "Destroyed engine rejects notes")
local drum = Core.new("Drum Kit")
for _, s in ipairs(drum.samples) do
	s.assets = { "456" }
end
local kit = Engine.new(drum)
local hit = kit:noteOn(60, 127)
kit:noteOff(hit)
check(not kit.voices[1].releasing, "One-shot drum continues on key release")
kit:destroy()
check(#kit.voices == 0, "Drum cleanup")
local function pending()
	local count = 0
	for _, timer in ipairs(callbacks) do
		if not timer.cancelled then
			count += 1
		end
	end
	return count
end
check(pending() == 0, "Panic/destroy cancel every pending voice timer")
local fresh = Engine.new(d, nil, 90)
check(fresh:noteOn(128, 100) == nil and fresh:noteOn(0 / 0, 100) == nil, "Reject invalid MIDI input")
check(fresh:noteOn(60, 0 / 0) == nil, "Reject invalid velocity")
for i = 1, 2000 do
	fresh:noteOn(60, 100)
end
check(#fresh.voices == 2 and pending() == 2, "Rapid voice stealing retains only live timers")
check(fresh.voices[1].sound.RollOffMaxDistance == 90, "Spatial settings set before playback")
local v = fresh.voices[1]
local timeout = v.timeout
timeout.cancelled = true -- Scheduler dequeues the executing callback.
timeout.fn()
check(v.dead and fresh.byId[v.id] == nil, "Timeout removes lookup entry")
fresh:destroy()
check(pending() == 0, "Stress teardown leaves no scheduled timers")
print("PASS: " .. checks .. " engine lifecycle assertions")

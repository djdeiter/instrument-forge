-- Instrument Forge (c) 2026 Los Palmos LLC. All rights reserved.
-- Licensed for use in your own Roblox experiences under the Instrument Forge EULA.
-- Do not redistribute this code as a standalone tool or kit.
-- Pure server-side protocol validation. Clients never supply asset IDs or volume.
local Guard = {}
local function integer(v, low, high)
	return type(v) == "number" and v == v and v % 1 == 0 and v >= low and v <= high
end
function Guard.new(now)
	return { tokens = 80, updated = now, notes = {}, count = 0, instrument = nil, sustain = false }
end
function Guard.accept(state, definitions, now, action, name, token, note, velocity)
	if type(action) ~= "string" then
		return false
	end
	-- Cleanup events bypass the note-on budget so throttling cannot strand a voice.
	if action == "panic" then
		if state.instrument == nil then
			return false
		end
		state.notes = {}
		state.count = 0
		state.sustain = false
		state.instrument = nil
		return true
	end
	if action == "off" then
		if not integer(token, 1, 2147483647) or not state.notes[token] then
			return false
		end
		state.notes[token] = nil
		state.count -= 1
		return true
	end
	if action == "sustain" then
		if
			type(name) ~= "string"
			or not definitions[name]
			or type(token) ~= "boolean"
			or state.instrument ~= name
			or state.sustain == token
		then
			return false
		end
		-- Sustain-up is always allowed. Sustain-down consumes the same event budget.
		if token then
			state.tokens = math.min(80, state.tokens + math.max(0, now - state.updated) * 40)
			state.updated = now
			if state.tokens < 1 then
				return false
			end
			state.tokens -= 1
		end
		state.sustain = token
		return true
	end
	if action ~= "on" or type(name) ~= "string" or #name > 100 then
		return false
	end
	local definition = definitions[name]
	if not definition then
		return false
	end
	if not integer(token, 1, 2147483647) or not integer(note, 0, 127) or not integer(velocity, 1, 127) then
		return false
	end
	if state.notes[token] or state.count >= math.min(64, definition.polyphony) then
		return false
	end
	if state.instrument and state.instrument ~= name then
		return false
	end
	state.tokens = math.min(80, state.tokens + math.max(0, now - state.updated) * 40)
	state.updated = now
	if state.tokens < 1 then
		return false
	end
	state.tokens -= 1
	local covered = false
	for _, s in ipairs(definition.samples) do
		if s.enabled and note >= s.low and note <= s.high and velocity >= s.vmin and velocity <= s.vmax then
			covered = true
			break
		end
	end
	if not covered then
		return false
	end
	state.instrument = name
	state.notes[token] = now
	state.count += 1
	return true
end
function Guard.expire(state, now)
	local expired = {}
	for token, started in pairs(state.notes) do
		if now - started >= 60 then
			table.insert(expired, token)
			state.notes[token] = nil
			state.count -= 1
		end
	end
	return expired
end
return Guard

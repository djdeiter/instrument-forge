-- Instrument Forge (c) 2026 Los Palmos LLC. All rights reserved.
-- Licensed for use in your own Roblox experiences under the Instrument Forge EULA.
-- Do not redistribute this code as a standalone tool or kit.
-- Pure mapping logic shared by Studio and generated instruments.
local Core = {}
local names = { "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B" }
function Core.note(n)
	return names[n % 12 + 1] .. tostring(math.floor(n / 12) - 1)
end
function Core.asset(value)
	local id = tostring(value):match("^%s*(%d+)%s*$") or tostring(value):match("^rbxassetid://(%d+)$")
	return id and tonumber(id) > 0 and "rbxassetid://" .. id or nil
end
function Core.new(kind)
	local d = {
		version = 1,
		name = "Untitled " .. kind,
		kind = kind,
		polyphony = 24,
		attack = 0.008,
		release = 0.18,
		volume = 0.7,
		base = 60,
		touchHeight = 240,
		touchTransparency = 0.05,
		touchLabels = true,
		samples = {},
		bindings = { "A", "W", "S", "E", "D", "F", "T", "G", "Y", "H", "U", "J" },
		gamepad = { "ButtonA", "ButtonB", "ButtonX", "ButtonY", "ButtonL1", "ButtonR1" },
	}
	local drums = { "Kick", "Snare", "Closed hat", "Open hat", "Crash", "Ride", "Tom 1", "Tom 2" }
	for i = 1, (kind == "Keyboard" and 1 or 8) do
		local root = kind == "Keyboard" and 60 or 59 + i
		table.insert(d.samples, {
			name = kind == "Drum Kit" and drums[i] or (kind == "Keyboard" and "C4 root" or "Pad " .. i),
			root = root,
			low = kind == "Keyboard" and 21 or root,
			high = kind == "Keyboard" and 108 or root,
			vmin = 1,
			vmax = 127,
			transpose = 0,
			assets = { "" },
			enabled = true,
			loop = false,
		})
	end
	return d
end
function Core.octave(base, value)
	return math.clamp(value, math.max(-3, math.ceil(-base / 12)), math.min(3, math.floor((116 - base) / 12)))
end
function Core.hearingDistance(value)
	if type(value) ~= "number" or value ~= value then
		return 150
	end
	return math.clamp(value, 10, 1000)
end
function Core.schema(d)
	local function number(n, low, high, whole)
		return type(n) == "number" and n == n and n >= low and n <= high and (not whole or n % 1 == 0)
	end
	if type(d) ~= "table" or d.version ~= 1 or type(d.name) ~= "string" or #d.name < 1 or #d.name > 100 then
		return false
	end
	if not table.find({ "Keyboard", "Drum Kit", "Sampler Pads", "Custom" }, d.kind) then
		return false
	end
	if
		not number(d.polyphony, 1, 64, true)
		or not number(d.attack, 0, 5)
		or not number(d.release, 0, 10)
		or not number(d.volume, 0, 1)
		or not number(d.base, 36, 84, true)
	then
		return false
	end
	if d.touchHeight ~= nil and not number(d.touchHeight, 160, 400, true) then
		return false
	end
	if d.touchTransparency ~= nil and not number(d.touchTransparency, 0, 0.8) then
		return false
	end
	if d.touchLabels ~= nil and type(d.touchLabels) ~= "boolean" then
		return false
	end
	if type(d.samples) ~= "table" or #d.samples > 128 or type(d.bindings) ~= "table" or type(d.gamepad) ~= "table" then
		return false
	end
	for _, list in ipairs({ d.bindings, d.gamepad }) do
		if #list > 128 then
			return false
		end
		local seen = {}
		for _, key in ipairs(list) do
			if type(key) ~= "string" or #key == 0 or #key > 40 or seen[key] then
				return false
			end
			seen[key] = true
		end
	end
	for _, s in ipairs(d.samples) do
		if
			type(s) ~= "table"
			or type(s.name) ~= "string"
			or type(s.enabled) ~= "boolean"
			or type(s.loop) ~= "boolean"
			or type(s.assets) ~= "table"
			or #s.assets < 1
			or #s.assets > 32
		then
			return false
		end
		for _, key in ipairs({ "root", "low", "high" }) do
			if not number(s[key], 0, 127, true) then
				return false
			end
		end
		if
			not number(s.vmin, 1, 127, true)
			or not number(s.vmax, 1, 127, true)
			or not number(s.transpose, -48, 48, true)
		then
			return false
		end
		for _, asset in ipairs(s.assets) do
			if type(asset) ~= "string" or #asset > 100 then
				return false
			end
		end
	end
	return true
end
function Core.validate(d)
	if not Core.schema(d) then
		return { "Invalid instrument structure or out-of-range settings." }
	end
	local errors = {}
	local active = 0
	for i, s in ipairs(d.samples) do
		if s.low > s.high then
			table.insert(errors, "Row " .. i .. ": low note exceeds high note.")
		end
		if s.vmin > s.vmax then
			table.insert(errors, "Row " .. i .. ": minimum velocity exceeds maximum.")
		end
		if s.enabled then
			active += 1
			for _, id in ipairs(s.assets) do
				if not Core.asset(id) then
					table.insert(errors, "Row " .. i .. ": enter valid audio IDs for every take.")
				end
			end
		end
	end
	if active == 0 then
		table.insert(errors, "Enable at least one sample.")
	end
	return errors
end
function Core.select(d, n, v, counters)
	local best, index, dist
	for i, s in ipairs(d.samples) do
		if s.enabled and n >= s.low and n <= s.high and v >= s.vmin and v <= s.vmax then
			local delta = math.abs(n - s.root)
			if not dist or delta < dist then
				best, index, dist = s, i, delta
			end
		end
	end
	if not best or #best.assets == 0 then
		return nil
	end
	local count = (counters[index] or 0) + 1
	counters[index] = count
	return {
		asset = Core.asset(best.assets[(count - 1) % #best.assets + 1]),
		speed = 2 ^ ((n - best.root + best.transpose) / 12),
		sample = best,
	}
end
function Core.automap(d)
	local roots = {}
	for _, s in ipairs(d.samples) do
		if s.enabled then
			table.insert(roots, s.root)
		end
	end
	table.sort(roots)
	for _, s in ipairs(d.samples) do
		for i, r in ipairs(roots) do
			if s.root == r then
				local prev, nextRoot
				for j = i - 1, 1, -1 do
					if roots[j] < r then
						prev = roots[j]
						break
					end
				end
				for j = i + 1, #roots do
					if roots[j] > r then
						nextRoot = roots[j]
						break
					end
				end
				s.low = prev and math.floor((prev + r) / 2) + 1 or 21
				s.high = nextRoot and math.floor((r + nextRoot) / 2) or 108
				break
			end
		end
	end
end
return Core

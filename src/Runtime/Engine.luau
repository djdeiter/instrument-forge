-- Instrument Forge (c) 2026 Los Palmos LLC. All rights reserved.
-- Licensed for use in your own Roblox experiences under the Instrument Forge EULA.
-- Do not redistribute this code as a standalone tool or kit.
local Core = require(script.Parent.Core)
local TweenService = game:GetService("TweenService")
local Engine = {}
Engine.__index = Engine
function Engine.new(definition, parent, hearingDistance)
	return setmetatable({
		definition = definition,
		parent = parent or game:GetService("SoundService"),
		voices = {},
		byId = {},
		hearingDistance = hearingDistance,
		counters = {},
		sustain = false,
		serial = 0,
		dead = false,
	}, Engine)
end
function Engine:_remove(voice)
	if voice.dead then
		return
	end
	voice.dead = true
	self.byId[voice.id] = nil
	for _, key in ipairs({ "timeout", "releaseTimer" }) do
		if voice[key] then
			task.cancel(voice[key])
			voice[key] = nil
		end
	end
	if voice.tween then
		voice.tween:Cancel()
	end
	if voice.ended then
		voice.ended:Disconnect()
	end
	voice.sound:Destroy()
	local i = table.find(self.voices, voice)
	if i then
		table.remove(self.voices, i)
	end
end
function Engine:_release(voice)
	if voice.releasing or voice.dead then
		return
	end
	voice.releasing = true
	if voice.tween then
		voice.tween:Cancel()
	end
	local duration = self.definition.release
	voice.tween = TweenService:Create(voice.sound, TweenInfo.new(math.max(0.01, duration)), { Volume = 0 })
	voice.tween:Play()
	voice.releaseTimer = task.delay(math.max(0.01, duration), function()
		voice.releaseTimer = nil
		self:_remove(voice)
	end)
end
function Engine:noteOn(note, velocity)
	if self.dead or type(note) ~= "number" or note ~= note or note % 1 ~= 0 or note < 0 or note > 127 then
		return nil
	end
	if velocity ~= nil and (type(velocity) ~= "number" or velocity ~= velocity or math.abs(velocity) == math.huge) then
		return nil
	end
	velocity = math.clamp(velocity or 100, 1, 127)
	local choice = Core.select(self.definition, note, velocity, self.counters)
	if not choice or not choice.asset then
		return nil
	end
	while #self.voices >= self.definition.polyphony do
		self:_remove(self.voices[1])
	end
	local sound = Instance.new("Sound")
	sound.SoundId = choice.asset
	sound.PlaybackSpeed = math.clamp(choice.speed, 0.05, 20)
	sound.Looped = choice.sample.loop
	sound.Volume = 0
	if self.hearingDistance then
		sound.RollOffMinDistance = 8
		sound.RollOffMaxDistance = self.hearingDistance
	end
	sound.Parent = self.parent
	self.serial += 1
	local voice = { id = self.serial, note = note, sound = sound, held = true }
	table.insert(self.voices, voice)
	self.byId[voice.id] = voice
	voice.ended = sound.Ended:Connect(function()
		self:_remove(voice)
	end)
	local target = self.definition.volume * velocity / 127
	voice.tween =
		TweenService:Create(sound, TweenInfo.new(math.max(0.001, self.definition.attack)), { Volume = target })
	sound:Play()
	voice.tween:Play()
	-- Bound inaccessible assets and abandoned looping voices.
	voice.timeout = task.delay(60, function()
		voice.timeout = nil
		self:_remove(voice)
	end)
	return voice.id
end
function Engine:noteOff(id)
	local voice = self.byId[id]
	if not voice then
		return
	end
	voice.held = false
	if not self.sustain and (self.definition.kind == "Keyboard" or voice.sound.Looped) then
		self:_release(voice)
	end
end
function Engine:setSustain(on)
	self.sustain = on
	if not on then
		for _, voice in ipairs(self.voices) do
			if not voice.held and (self.definition.kind == "Keyboard" or voice.sound.Looped) then
				self:_release(voice)
			end
		end
	end
end
function Engine:panic()
	self.sustain = false
	while #self.voices > 0 do
		self:_remove(self.voices[1])
	end
end
function Engine:destroy()
	self.dead = true
	self:panic()
end
return Engine

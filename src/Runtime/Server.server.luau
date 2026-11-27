-- Instrument Forge (c) 2026 Los Palmos LLC. All rights reserved.
-- Licensed for use in your own Roblox experiences under the Instrument Forge EULA.
-- Do not redistribute this code as a standalone tool or kit.
-- Server authority for musical events; no client-authored code or asset IDs.
if not script:IsDescendantOf(game:GetService("ServerScriptService")) then
	return
end
local Players = game:GetService("Players")
local Http = game:GetService("HttpService")
local root = game:GetService("ReplicatedStorage"):WaitForChild("InstrumentForge")
local Guard = require(root.NetworkGuard)
local Core = require(root.Core)
local definitions = {}
for _, item in ipairs(root.Instruments:GetChildren()) do
	if item:IsA("StringValue") then
		local ok, definition = pcall(function()
			return Http:JSONDecode(item.Value)
		end)
		if ok then
			local valid, errors = pcall(Core.validate, definition)
			if valid and #errors == 0 and definition.name == item.Name then
				definitions[item.Name] = definition
			end
		end
	end
end
local remote = root:FindFirstChild("Performance") or Instance.new("RemoteEvent")
remote.Name = "Performance"
remote.Parent = root
local states = {}
local audiences = {}
local charConnections = {}
local function body(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local part = character and character:FindFirstChild("HumanoidRootPart")
	return humanoid and humanoid.Health > 0 and part and part:IsA("BasePart") and part
end
local function reset(player)
	local state = states[player]
	if state then
		Guard.accept(state, definitions, os.clock(), "panic")
	end
	audiences[player] = nil
	remote:FireAllClients(player.UserId, "panic")
end
local function attach(player)
	charConnections[player] = player.CharacterRemoving:Connect(function()
		reset(player)
	end)
end
Players.PlayerAdded:Connect(attach)
for _, player in ipairs(Players:GetPlayers()) do
	attach(player)
end
Players.PlayerRemoving:Connect(function(player)
	reset(player)
	states[player] = nil
	for _, audience in pairs(audiences) do
		audience[player] = nil
	end
	if charConnections[player] then
		charConnections[player]:Disconnect()
		charConnections[player] = nil
	end
end)
remote.OnServerEvent:Connect(function(player, action, name, token, note, velocity)
	local source = body(player)
	if not source then
		if states[player] and states[player].instrument then
			reset(player)
		end
		return
	end
	if player:GetAttribute("InstrumentForgeMuted") == true then
		if states[player] and states[player].instrument then
			reset(player)
		end
		return
	end
	local now = os.clock()
	local state = states[player] or Guard.new(now)
	states[player] = state
	local oldName = state.instrument
	if not Guard.accept(state, definitions, now, action, name, token, note, velocity) then
		return
	end
	if action == "on" then
		local distance = Core.hearingDistance(root:GetAttribute("HearingDistance"))
		local audience = audiences[player] or {}
		audiences[player] = audience
		for _, listener in ipairs(Players:GetPlayers()) do
			local target = body(listener)
			if listener ~= player and target and (target.Position - source.Position).Magnitude <= distance then
				audience[listener] = true
				remote:FireClient(listener, player.UserId, "on", name, token, note, velocity, state.sustain)
			end
		end
	else
		-- Send releases to everyone who heard this performance, even after walking away.
		for listener in pairs(audiences[player] or {}) do
			if listener.Parent == Players then
				remote:FireClient(listener, player.UserId, action, oldName, token)
			end
		end
		if action == "panic" then
			audiences[player] = nil
		end
	end
end)
task.spawn(function()
	while script.Parent do
		task.wait(1)
		for player, state in pairs(states) do
			if not body(player) or player:GetAttribute("InstrumentForgeMuted") == true then
				if state.instrument then
					reset(player)
				end
			else
				for _, token in ipairs(Guard.expire(state, os.clock())) do
					for listener in pairs(audiences[player] or {}) do
						if listener.Parent == Players then
							remote:FireClient(listener, player.UserId, "off", state.instrument, token)
						end
					end
				end
			end
		end
	end
end)

-- Actual server source runs against deterministic players, remotes, and positions.
local handlers = {}
local function signal()
	local sig = {}
	function sig:Connect(fn)
		table.insert(handlers, { signal = self, fn = fn })
		return { Disconnect = function() end }
	end
	function sig:Fire(...)
		for _, h in ipairs(handlers) do
			if h.signal == self then
				h.fn(...)
			end
		end
	end
	return sig
end
local function position(x)
	return setmetatable({ x = x }, {
		__sub = function(a, b)
			return { Magnitude = math.abs(a.x - b.x) }
		end,
	})
end
local function player(id, x)
	local p = { UserId = id, CharacterRemoving = signal(), muted = false }
	local part = {
		Position = position(x),
		IsA = function(_, kind)
			return kind == "BasePart"
		end,
	}
	p.Character = {
		FindFirstChildOfClass = function()
			return { Health = 100 }
		end,
		FindFirstChild = function()
			return part
		end,
	}
	function p:GetAttribute()
		return self.muted
	end
	return p
end
local performer, near, far = player(1, 0), player(2, 10), player(3, 200)
local Players = { PlayerAdded = signal(), PlayerRemoving = signal() }
local roster = { performer, near, far }
for _, p in ipairs(roster) do
	p.Parent = Players
end
function Players:GetPlayers()
	return roster
end
local received = {}
local remote = { OnServerEvent = signal() }
function remote:FireClient(listener, ...)
	table.insert(received, { listener = listener, args = { ... } })
end
function remote:FireAllClients(...)
	for _, p in ipairs(roster) do
		self:FireClient(p, ...)
	end
end
local definition = Core.new("Keyboard")
definition.name = "Piano"
definition.samples[1].assets = { "123" }
local item = {
	Name = "Piano",
	Value = "fixture",
	IsA = function()
		return true
	end,
}
local root = {
	Instruments = {
		GetChildren = function()
			return { item }
		end,
	},
	FindFirstChild = function()
		return remote
	end,
	GetAttribute = function()
		return 150
	end,
}
local game = {
	GetService = function(_, name)
		if name == "Players" then
			return Players
		end
		if name == "HttpService" then
			return {
				JSONDecode = function()
					return definition
				end,
			}
		end
		return {
			WaitForChild = function()
				return root
			end,
		}
	end,
}
local task = { spawn = function() end } -- Periodic expiry itself is covered in NetworkGuard tests.
local script = { Parent = true, IsDescendantOf = function() return true end }
-- SERVER_INSERT
local checks = 0
local function check(v, message)
	assert(v, message)
	checks += 1
end
remote.OnServerEvent:Fire(performer, "on", "Piano", 1, 60, 100)
check(#received == 1 and received[1].listener == near, "Only nearby peer receives note; no performer echo")
check(received[1].args[2] == "on" and received[1].args[6] == 100, "Validated event payload")
table.clear(received)
near.Character.FindFirstChild = function()
	return {
		Position = position(400),
		IsA = function()
			return true
		end,
	}
end
remote.OnServerEvent:Fire(performer, "off", "Piano", 1)
check(
	#received == 1 and received[1].listener == near and received[1].args[2] == "off",
	"Release reaches listener who walked away"
)
table.clear(received)
remote.OnServerEvent:Fire(performer, "on", "Missing", 2, 60, 100)
check(#received == 0, "Unknown instrument never relayed")
performer.CharacterRemoving:Fire()
check(#received == 3 and received[1].args[2] == "panic", "Respawn clears remote performances")
table.clear(received)
near.Character.FindFirstChild = function()
	return {
		Position = position(10),
		IsA = function()
			return true
		end,
	}
end
performer.muted = true
remote.OnServerEvent:Fire(performer, "on", "Piano", 2, 60, 100)
check(#received == 0, "Muted performer cannot broadcast")
performer.muted = false
remote.OnServerEvent:Fire(performer, "on", "Piano", 2, 60, 100)
check(#received == 1, "Unmuted player can resume")
table.clear(received)
Players.PlayerRemoving:Fire(performer)
check(#received == 3 and received[2].args[2] == "panic", "Disconnect sends cleanup")
print("PASS: " .. checks .. " server routing assertions")

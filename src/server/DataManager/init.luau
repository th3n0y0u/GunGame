local ProfileService = require(script.ProfileService)
local Players = game:GetService("Players")
local Profiles = {}
local DataManager = {}
local ProfileStore = ProfileService.GetProfileStore(
	"Player",
	{
		Wins = 0;
		Kills = 0;
		Deaths = 0;
	}
)

local function onPlayerAdded(player)
	local profile = ProfileStore:LoadProfileAsync(
		"Player_" .. player.UserId,
		"ForceLoad"
	)
	
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	leaderstats.Parent = player
	
	local Backpack = Instance.new("Folder")
	Backpack.Name = "Backpack"
	Backpack.Parent = player
	
	for i = 1, 40, 1 do
		local newValue = Instance.new("StringValue", Backpack)
		newValue.Name = "Slot"..i
	end
	
	if profile then
		profile:ListenToRelease(function()
			Profiles[player] = nil
			player:Kick()
		end)
		
		if player:IsDescendantOf(Players) then
			Profiles[player] = profile
		else
			profile:Release()
		end
	else
		player:Kick()
	end
end

local function onPlayerRemoving(player)
	local profile = Profiles[player]
	if profile then
		profile:Release()
	end
end

Players.PlayerRemoving:Connect(onPlayerRemoving)
Players.PlayerAdded:Connect(onPlayerAdded)

function DataManager:Get(player)
	local profile = Profiles[player]
	
	if profile then
		return profile.Data 
	end
end

return DataManager

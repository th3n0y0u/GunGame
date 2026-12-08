local ServerWeaponManager = {}
ServerWeaponManager.__index = ServerWeaponManager

local playerManagers = {}

function ServerWeaponManager.new(character, weaponName)
	local self = setmetatable({}, ServerWeaponManager)
	self.Weapons = {}
	self.SavedFunctions = {
		newCasingFunction = nil,
	}

	self:AddWeapon(character, weaponName)

	return self
end

function ServerWeaponManager:AddWeapon(character, weaponName)
	if self.Weapons[weaponName] then return end

	local weapon = character:FindFirstChild(weaponName)
	local animFolder = game.ReplicatedStorage.Weapons:FindFirstChild(weaponName)

	if weapon and animFolder then
		self.Weapons[weaponName] = {}
		
		for _, animation in pairs(animFolder.ServerAnimations:GetChildren()) do
			self.Weapons[weaponName][animation.Name] = character.Humanoid.Animator:LoadAnimation(animation)
		end
	end
end

function ServerWeaponManager:GetAnim(weaponName, animName)
	if self.Weapons[weaponName] then
		return self.Weapons[weaponName][animName]
	end
end

function ServerWeaponManager.getOrCreate(player, character, weaponName)
	local userId = player.UserId

	if not playerManagers[userId] then
		playerManagers[userId] = ServerWeaponManager.new(character, weaponName)
	else
		playerManagers[userId]:AddWeapon(character, weaponName)
	end

	return playerManagers[userId]
end

function ServerWeaponManager:GetEquippedWeapon(player)
	local character = player.Character
	
	for weaponName, _ in pairs(self.Weapons) do
		local weapon = character:FindFirstChild(weaponName)
		
		if weapon then
			for _, part in pairs(weapon:GetChildren()) do
				if part:IsA("BasePart") and part.Transparency == 0 then
					return weaponName
				end
			end
		end
	end
	 
	return nil
end

function ServerWeaponManager.get(player)
	return playerManagers[player.UserId]
end

function ServerWeaponManager.remove(player)
	playerManagers[player.UserId] = nil
end

return ServerWeaponManager
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Events = game.ReplicatedStorage:FindFirstChild("Events")
local OnCreateServerModel = Events:WaitForChild("OnCreateServerModel")
local OnAim = Events:WaitForChild("OnAim")
local OnReload = Events:WaitForChild("OnReload")
local OnEquip = Events:WaitForChild("OnEquip")
local OnSprint = Events:WaitForChild("OnSprint")
local OnDamage = Events:WaitForChild("OnDamage")
local OnCrouch = Events:WaitForChild("OnCrouch")
local OnProne = Events:WaitForChild("OnProne")
local OnLedgeGrab = Events:WaitForChild("OnLedgeGrab")
local OnLedgeGrabFinished = Events:WaitForChild("OnLedgeGrabFinished")
local OnWallHopFinished = Events:WaitForChild("OnWallHopFinished")
local OnBulletImpact = Events:WaitForChild("OnBulletImpact")
local OnWallHop = Events:WaitForChild("OnWallHop")
local OnShoot = Events:WaitForChild("OnShoot")
local OnCameraInterpolation = Events:WaitForChild("OnCameraInterpolation")
local ServerWeaponManager = require(script.ServerWeaponManager)
local HEAD_HOR_FACTOR = 2
local HEAD_VER_FACTOR = 1.2
local BODY_HOR_FACTOR = 1
local BODY_VER_FACTOR = 0.8
local UPDATE_SPEED = 0.5

local neckDefaults = {}

local function ownsBackpackWeapon(player, weaponName)
	if type(weaponName) ~= "string" then
		return false
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return false
	end
	for _, child in ipairs(backpack:GetChildren()) do
		if child:IsA("StringValue")
			and child.Value == weaponName
			and typeof(child:GetAttribute("Slot")) == "number"
			and child.Name == "Slot" .. child:GetAttribute("Slot") then
			return true
		end
	end
	return false
end

local function hasEquippedBackpackWeapon(player, weaponName)
	return ownsBackpackWeapon(player, weaponName)
		and player:GetAttribute("BackpackIsEquipped") == true
		and player:GetAttribute("BackpackEquippedWeapon") == weaponName
end

game.Players.PlayerAdded:Connect(function(player)
	local function onCharacter(char)
		local hum = char:WaitForChild("Humanoid")
		local head = char:WaitForChild("Head")
		local torso = char:WaitForChild("Torso")
		local neck = torso:WaitForChild("Neck") 
		
		neckDefaults[player] = neck.C0
	end

	player.CharacterAdded:Connect(onCharacter)

	if player.Character then
		onCharacter(player.Character)
	end
end)

game.Players.PlayerRemoving:Connect(function(player)
	neckDefaults[player] = nil
end)

OnBulletImpact.OnServerEvent:Connect(function(player, hitPosition, hitNormal, hitPart, weaponName)
	if not hasEquippedBackpackWeapon(player, weaponName) then
		return
	end
	OnBulletImpact:FireAllClients(hitPosition, hitNormal, hitPart, weaponName)
end)

OnCameraInterpolation.OnServerEvent:Connect(function(player, bitSend)
	local pitchNorm = (bit32.extract(bitSend, 0, 8) - 128) / 100
	local yawNorm = (bit32.extract(bitSend, 8, 8) - 128) / 100

	pitchNorm = math.clamp(pitchNorm, -1, 1)
	yawNorm = math.clamp(yawNorm, -1, 1)

	local pitch = pitchNorm * (math.pi / 2)
	local yaw = yawNorm * (math.pi / 2)

	local character = player.Character
	local hum = character:FindFirstChild("Humanoid")

	if character and hum then
		local head = character:FindFirstChild("Head")
		local torso = character:FindFirstChild("Torso")

		if head and torso then
			local neck = torso:FindFirstChild("Neck")

			if neck then 
				local neckC0 = neckDefaults[player] or neck.C0
				
				local target =
					neckC0
					* CFrame.Angles(-pitch * HEAD_VER_FACTOR, 0, 0)
					* CFrame.Angles(0, -yaw * HEAD_HOR_FACTOR, 0)

				neck.C0 = neck.C0:Lerp(target, UPDATE_SPEED)
			end
		else
			warn("No head or torso found.")
		end
	else
		warn("No character or humanoid found.")
	end
end)

OnLedgeGrab.OnServerEvent:Connect(function(player, packetSent)
	local character = player.Character
	local position = packetSent[1]
	local ledgeTop = packetSent[2]
	
	if character then
		if character.isClimbing.Value == false then
			character.isClimbing.Value = true
			local root = character:FindFirstChild("HumanoidRootPart")
			local humanoid = character:FindFirstChild("Humanoid")
			
			if root and humanoid then
				if character:FindFirstChild("isSprinting") then
					character.isSprinting.Value = false
				end
				
				local rootHeightOffset = humanoid.HipHeight + root.Size.Y / 2
				local manager = ServerWeaponManager.get(player)
				local anim = manager:GetAnim(manager:GetEquippedWeapon(player), "LedgeGrab")
				local sprintAnim = manager:GetAnim(manager:GetEquippedWeapon(player), "Sprint")
				
				if sprintAnim and sprintAnim.IsPlaying then
					sprintAnim:Stop(0)
				end
				
				local keyframeSequence = workspace.M4A1ServerLedgeGrab
				local startPos = Vector3.new(position.X, position.Y - (rootHeightOffset * 3.5), position.Z)
				local targetPos = Vector3.new(ledgeTop.X, ledgeTop.Y + rootHeightOffset + 2, ledgeTop.Z)
				
				local lookDir = root.CFrame.LookVector
				local startCF = root.CFrame * CFrame.new(0, 0, -0.5)
				local targetCF = CFrame.new(targetPos, targetPos + lookDir)
				root.Anchored = true
				
				local keyframes = keyframeSequence:GetChildren()
				table.sort(keyframes, function(a, b)
					return a.Time < b.Time
				end)
				
				local rootJoint = root:FindFirstChild("RootJoint")

				anim:Play()

				local animDone = false
				anim.Stopped:Connect(function()
					animDone = true
				end)
				
				local rx, ry, rz = root.CFrame:ToEulerAnglesXYZ()
				print(string.format("[LedgeGrab] final root orientation — euler XYZ: %.2f, %.2f, %.2f",
					math.deg(rx), math.deg(ry), math.deg(rz)))
				print(string.format("[LedgeGrab] final root position: %.3f, %.3f, %.3f",
					root.CFrame.Position.X, root.CFrame.Position.Y, root.CFrame.Position.Z))
				print(string.format("[LedgeGrab] target position was: %.3f, %.3f, %.3f",
					targetCF.Position.X, targetCF.Position.Y, targetCF.Position.Z))

				local RunService = game:GetService("RunService")
				
				for i = 1, #keyframes - 1 do
					if animDone then 
						break 
					end
					
					local keyframe = keyframes[i]
					local nextKeyframe = keyframes[i + 1]
					local movementPose = keyframe.HumanoidRootPart:FindFirstChild("MovementPart")
					if movementPose then
						local segmentDuration = nextKeyframe.Time - keyframe.Time
						if segmentDuration > 0 then 
							local localOffset = (rootJoint.C0 * movementPose.CFrame).Position
							local worldOffset = startCF:VectorToWorldSpace(localOffset)
							local segmentStart = root.CFrame
							local segmentTarget = CFrame.new(startCF.Position + worldOffset) * targetCF.Rotation
							local startTime = os.clock()
							
							repeat
								RunService.Heartbeat:Wait()
								local elapsed = os.clock() - startTime
								local alpha   = math.min(elapsed / segmentDuration, 1)
								alpha = alpha * alpha * (3 - 2 * alpha)
								root.CFrame = segmentStart:Lerp(segmentTarget, alpha)
								
								if math.floor(elapsed * 10) % 5 == 0 then
									local rx, ry, rz = root.CFrame:ToEulerAnglesXYZ()
									print(string.format("[LedgeGrab] seg %d | alpha=%.2f | euler XYZ: %.2f, %.2f, %.2f",
										i, alpha, math.deg(rx), math.deg(ry), math.deg(rz)))
								end
								
							until animDone or os.clock() - startTime >= segmentDuration
							
							root.CFrame = segmentTarget
						else
							continue
						end
					else
						continue
					end
				end
				
				do
					local rx, ry, rz = root.CFrame:ToEulerAnglesXYZ()
					print(string.format("[LedgeGrab] final root orientation — euler XYZ: %.2f, %.2f, %.2f",
						math.deg(rx), math.deg(ry), math.deg(rz)))
					print(string.format("[LedgeGrab] final root position: %.3f, %.3f, %.3f",
						root.CFrame.Position.X, root.CFrame.Position.Y, root.CFrame.Position.Z))
					print(string.format("[LedgeGrab] target position was: %.3f, %.3f, %.3f",
						targetCF.Position.X, targetCF.Position.Y, targetCF.Position.Z))
				end
				
				root.Anchored = false
				character.isClimbing.Value = false
				OnLedgeGrabFinished:FireClient(player, targetPos)
				anim:AdjustSpeed(0)
				anim:AdjustSpeed(1)
				anim:Stop()
			else
				warn("No Root or Humanoid found.")
			end
		end
	else
		warn("No character found.")
	end
end)

OnWallHop.OnServerEvent:Connect(function(player, sentPacket)
	local character = player.Character
	local position = sentPacket[1]
	local wallTopY = sentPacket[2]
	local wallNormal = sentPacket[3]
	
	if character then
		if character.isClimbing.Value == false then
			character.isClimbing.Value = true
			local root = character:FindFirstChild("HumanoidRootPart")
			
			if root then
				if character:FindFirstChild("isSprinting") then
					character.isSprinting.Value = false
				end

				local manager = ServerWeaponManager.get(player)
				local anim = manager:GetAnim(manager:GetEquippedWeapon(player), "WallHop")
				local sprintAnim = manager:GetAnim(manager:GetEquippedWeapon(player), "Sprint")
				
				if sprintAnim and sprintAnim.IsPlaying then
					sprintAnim:Stop(0)
				end

				local keyframeSequence = workspace.M4A1ServerWallJump
				local forwardOffset = -6
				local initalPos = position + (wallNormal * forwardOffset)
				local landPos = Vector3.new(initalPos.X, wallTopY, initalPos.Z)
				local targetCF = CFrame.new(landPos) * CFrame.Angles(0, math.atan2(wallNormal.X, wallNormal.Z), 0)
				local startCF  = root.CFrame
				
				--[[
				-- Debug
				local landingPart = Instance.new("Part")
				landingPart.Size = Vector3.new(2, 2, 2)
				landingPart.CFrame = targetCF
				landingPart.Anchored = true
				landingPart.CanCollide = false
				landingPart.Material = Enum.Material.Neon
				landingPart.Color = Color3.fromRGB(255, 0, 0)
				landingPart.Parent = workspace
				--]]
				
				local rootJoint = root:FindFirstChild("RootJoint")

				local keyframes = keyframeSequence:GetChildren()
				
				table.sort(keyframes, function(a, b) 
					return a.Time < b.Time 
				end)
				
				local totalDuration = keyframes[#keyframes].Time

				local segments = {}
				local prevTime = 0
				local prevCF   = startCF
				
				for _, keyframe in ipairs(keyframes) do
					local movementPose = keyframe.HumanoidRootPart:FindFirstChild("MovementPart")
					if movementPose then
						local localOffset = (rootJoint.C0 * movementPose.CFrame).Position
						local worldOffset = startCF:VectorToWorldSpace(localOffset)
						local toCF = CFrame.new(startCF.Position + worldOffset) * targetCF.Rotation
						table.insert(segments, {fromTime = prevTime, toTime = keyframe.Time, fromCF = prevCF, toCF = toCF,})
						prevTime = keyframe.Time
						prevCF = toCF
					end
				end

				root.Anchored = true
				anim:Play()

				local animDone = false
				anim.Stopped:Connect(function()
					animDone = true
				end)

				local prevTime = 0
				
				for _, keyframe in ipairs(keyframes) do
					if not animDone then
						local movementPose = keyframe.HumanoidRootPart:FindFirstChild("MovementPart")
						if movementPose then
							local segmentDuration = keyframe.Time - prevTime
							if segmentDuration > 0 then
								local localOffset = (rootJoint.C0 * movementPose.CFrame).Position
								local worldOffset = startCF:VectorToWorldSpace(localOffset)
								local segmentStart = root.CFrame
								local segmentTarget = CFrame.new(startCF.Position + worldOffset) * targetCF.Rotation
								local startTime = os.clock()
								
								while not animDone and task.wait() do
									local elapsed = math.min(os.clock() - startTime, segmentDuration)
									local segmentTime = elapsed / segmentDuration
									local alpha = segmentTime * segmentTime * (3 - 2 * segmentTime) 
									root.CFrame = segmentStart:Lerp(segmentTarget, alpha)
									
									if elapsed >= segmentDuration then 
										break
									end
								end
								
								root.CFrame = segmentTarget
								prevTime = keyframe.Time
							else
								prevTime = keyframe.Time
								continue 
							end
						else
							prevTime = keyframe.Time
							continue
						end
					else
						break
					end
				end

				character.Humanoid.Jump = false
				root.Anchored = false
				root.AssemblyLinearVelocity = Vector3.zero
				character.isClimbing.Value = false
				OnWallHopFinished:FireClient(player, landPos)
				anim:AdjustSpeed(0)
				anim:AdjustSpeed(1)
				anim:Stop() 
			else
				warn("No root found.")
			end
		end
	else
		warn("No character found.")
	end
end)

OnShoot.OnServerEvent:Connect(function(player)
	local equippedWeapon = player:GetAttribute("BackpackEquippedWeapon")
	if not hasEquippedBackpackWeapon(player, equippedWeapon) then
		return
	end
	local manager = ServerWeaponManager.get(player)
	local anim = manager:GetAnim(manager:GetEquippedWeapon(player), "Fire")
	
	local function createCasing(casingFrame, weaponCFrame)
		local casing = game.ReplicatedStorage.Objects.Casing:Clone()
		casing.Parent = workspace
		casing.CFrame = casingFrame.CFrame

		local rightVec = weaponCFrame.RightVector
		local upVec = weaponCFrame.UpVector
		local forwardVec = weaponCFrame.LookVector

		local ejectSpeed = (rightVec * -math.random(12, 18)) + (upVec * math.random(5, 9)) + (forwardVec * math.random(-3, 3))

		casing.AssemblyLinearVelocity = ejectSpeed
		casing.AssemblyAngularVelocity = Vector3.new(math.random(-40, 40), math.random(-40, 40), math.random(-40, 40))

		task.delay(3, function()
			if casing and casing.Parent then
				for i = 1, 10 do
					if casing and casing.Parent then
						casing.Transparency = i / 10
						task.wait(0.05)
					end
				end
				
				if casing and casing.Parent then
					casing:Destroy()
				end
			end
		end)
	end
	
	if player.Character.isAiming.Value == true then
		anim = manager:GetAnim(manager:GetEquippedWeapon(player), "AimFire")
	end
	
	anim:Play()
	OnShoot:FireAllClients(player.Character, manager:GetEquippedWeapon(player))
	
	if manager.newCasingFunction then
		manager.newCasingFunction:Disconnect()
	end 
	
	manager.newCasingFunction = anim:GetMarkerReachedSignal("EjectCasing"):Connect(function()
		createCasing(manager:GetEquippedWeapon(player).CasingPart, manager:GetEquippedWeapon(player).PrimaryPart.CFrame)
	end)
end)

OnDamage.OnServerEvent:Connect(function(player, enemy, weapon, hitPart)
	if not hasEquippedBackpackWeapon(player, weapon) then
		return
	end
	local RepWeapon = game.ReplicatedStorage.Weapons:FindFirstChild(weapon)
	
	if enemy and RepWeapon then 
		if player.Character:FindFirstChild(weapon) then
			local isDead = false
			
			if enemy.Humanoid.Health - RepWeapon.Info.Damage.Value <= 0 then
				isDead = true
			end
			
			enemy.Humanoid:TakeDamage(RepWeapon.Info.Damage.Value)
			OnDamage:FireAllClients(enemy, weapon, hitPart, isDead)
		end
	else
		warn("No enemy or weapon found on enemy found.")
	end
end)


OnCreateServerModel.OnServerEvent:Connect(function(player, weapon)
	if not ownsBackpackWeapon(player, weapon) or not player.Character then
		return
	end
	if player.Character:FindFirstChild(weapon) == nil then
		local newWeapon = game.ReplicatedStorage.Weapons:FindFirstChild(weapon).Object:FindFirstChildWhichIsA("Model"):Clone()
		newWeapon.Parent = player.Character

		local newMotor6D = Instance.new("Motor6D")
		newMotor6D.Part0 = player.Character.Torso
		newMotor6D.Part1 = newWeapon.PrimaryPart
		newMotor6D.C0 = CFrame.new(0, 0, 0)
		newMotor6D.C1 = CFrame.new(0, 0, 0)
		
		newMotor6D.Parent = player.Character.Torso

		for _, part in pairs(newWeapon:GetChildren()) do
			if part:IsA("BasePart") then
				part.Transparency = 1
			end
		end

		ServerWeaponManager.getOrCreate(player, player.Character, weapon)
		local manager = ServerWeaponManager.get(player)
		local char = player.Character
		local hum = char:WaitForChild("Humanoid")
		local animator = hum:FindFirstChildOfClass("Animator")

		local currentAnimName = nil
		local currentAnim = nil

		local connection

		connection = game:GetService("RunService").Heartbeat:Connect(function()
			if char and char.Parent then
				local animName = ""
				local moveDir = hum.MoveDirection
				
				if moveDir.Magnitude > 0 then
					local relativeDir = char.HumanoidRootPart.CFrame:VectorToObjectSpace(moveDir)
					local mx = relativeDir.X
					local mz = relativeDir.Z

					if math.abs(mx) >= math.abs(mz) then
						animName = (mx > 0) and "WalkRight" or "WalkLeft"
					else
						animName = (mz < 0) and "WalkForward" or "WalkBackward"
					end

					if char:FindFirstChild("isSprinting") and char.isSprinting.Value == true then
						animName = "Sprint"
					end
				end

				local speedRatio = hum.WalkSpeed / 16

				if animName ~= currentAnimName then
					if currentAnim then
						currentAnim:Stop(0.2)
					end

					currentAnimName = animName

					if animName ~= "" then
						currentAnim = manager:GetAnim(manager:GetEquippedWeapon(player), animName)
						
						if currentAnim then
							currentAnim.Priority = Enum.AnimationPriority.Movement
							currentAnim:Play(0.2)
							currentAnim:AdjustSpeed(speedRatio)
						end
					else
						currentAnim = manager:GetAnim(manager:GetEquippedWeapon(player), "Idle")
						
						if currentAnim then
							currentAnim:Play()
						else
							print("No IdleAnim found")
						end
					end
				elseif currentAnim then
					currentAnim:AdjustSpeed(speedRatio)
				end 
			else
				connection:Disconnect()
				return
			end
		end)

		char.AncestryChanged:Connect(function()
			if not char.Parent then
				if currentAnim then 
					currentAnim:Stop() 
				end
				
				if connection then 
					connection:Disconnect() 
				end
			end
		end)
	else
		print("Weapon is already found on player.")
	end
end)

OnEquip.OnServerEvent:Connect(function(player, weapon)
	if not hasEquippedBackpackWeapon(player, weapon) or not player.Character then
		return
	end
	if player.Character:FindFirstChild(weapon) then
		if player.Character:FindFirstChild(weapon).PrimaryPart.Transparency == 1 then
			local manager = ServerWeaponManager.get(player)
			local anim = manager:GetAnim(weapon, "Equip")
			local idleanim = manager:GetAnim(weapon, "Idle")
			
			for _, part in pairs(player.Character:FindFirstChild(weapon):GetChildren()) do
				if part:IsA("BasePart") and part:FindFirstChild("AlwaysTransparent") == nil then
					part.Transparency = 0
				end
			end 
			
			anim:Play()
			task.wait(anim.Length)
			anim:Stop()
			idleanim:Play()
		else
			local manager = ServerWeaponManager.get(player)
			local anim = manager:GetAnim(weapon, "Unequip")
			local idleanim = manager:GetAnim(weapon, "Idle")
			
			for _, part in pairs(player.Character:FindFirstChild(weapon):GetChildren()) do
				if part:IsA("BasePart") then
					part.Transparency = 1 
				end
			end
			
			anim:Play()
			task.wait(anim.Length)
			anim:Stop()
			idleanim:Play()
		end
	else
		warn("Player does not have instance of "..weapon)
	end
end)

OnReload.OnServerEvent:Connect(function(player, weapon)
	if not hasEquippedBackpackWeapon(player, weapon) or not player.Character then
		return
	end
	if player.Character:FindFirstChild(weapon) then
		local manager = ServerWeaponManager.get(player)
		local anim = manager:GetAnim(manager:GetEquippedWeapon(player), "Reload")

		if player.Character.isReloading.Value == false then
			player.Character.isReloading.Value = true

			anim:Play()

			anim:GetMarkerReachedSignal("ReleaseMag"):Connect(function()
				player.Character:FindFirstChild(manager:GetEquippedWeapon(player)).Magazine.Transparency = 1
			end)

			anim:GetMarkerReachedSignal("AppearMag"):Connect(function()
				player.Character:FindFirstChild(manager:GetEquippedWeapon(player)).Magazine.Transparency = 0
			end) 

			local elapsed = 0
			local reloadPaused = false

			while elapsed < anim.Length do
				local dt = task.wait()

				if player.Character.isClimbing.Value then
					if reloadPaused == false then
						reloadPaused = true
						anim:AdjustSpeed(0)
					end
				else
					if reloadPaused == true then
						reloadPaused = false
						anim:AdjustSpeed(1)
					end

					elapsed += dt
				end
			end

			player.Character.isReloading.Value = false
		end
	else
		warn("Player does not have instance of "..weapon)
	end
end) 

OnAim.OnServerEvent:Connect(function(player, weapon) 
	if not hasEquippedBackpackWeapon(player, weapon) or not player.Character then
		return
	end
	if player.Character:FindFirstChild(weapon) then
		if player.Character.isAiming.Value == false then
			player.Character.isAiming.Value = true
			local manager = ServerWeaponManager.get(player)
			local anim = manager:GetAnim(manager:GetEquippedWeapon(player), "AimIn")
			local idleanim = manager:GetAnim(manager:GetEquippedWeapon(player), "Idle")
			local aimidleanim = manager:GetAnim(manager:GetEquippedWeapon(player), "AimIdle")
			
			anim:Play()
			task.wait(anim.Length)
			idleanim:Stop()
			anim:Stop()
			aimidleanim:Play()
			
			player.Character.Humanoid.WalkSpeed = 8
		else
			player.Character.isAiming.Value = false
			local manager = ServerWeaponManager.get(player)
			local anim = manager:GetAnim(manager:GetEquippedWeapon(player), "AimOut")
			local idleanim = manager:GetAnim(manager:GetEquippedWeapon(player), "Idle")
			local aimidleanim = manager:GetAnim(manager:GetEquippedWeapon(player), "AimIdle")
			
			anim:Play()
			task.wait(anim.Length)
			anim:Stop()
			aimidleanim:Stop()
			idleanim:Play()
			
			player.Character.Humanoid.WalkSpeed = 16
		end
	else
		warn("Player does not have instance of "..weapon)
	end
end)

OnSprint.OnServerEvent:Connect(function(player, isSprinting)
	local character = player.Character
	
	if character then
		local humanoid = character:FindFirstChild("Humanoid")
		local manager = ServerWeaponManager.get(player)
		local anim = manager:GetAnim(manager:GetEquippedWeapon(player), "Sprint")

		if isSprinting then
			character.isSprinting.Value = true
			TweenService:Create(humanoid,TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {WalkSpeed = 20}):Play()
			anim:Play(0.2)
			anim:AdjustSpeed(0.8)

			task.delay(1.5, function()
				if character.isSprinting.Value and anim.IsPlaying then
					anim:AdjustSpeed(1)
				end
			end)
		else
			character.isSprinting.Value = false
			TweenService:Create(humanoid, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {WalkSpeed = 16}):Play()
			anim:Stop(0.2) 
		end
	else
		warn("Character does not exist.") 
	end
end)

OnCrouch.OnServerEvent:Connect(function(player)
	if player.Character then
		local manager = ServerWeaponManager.get(player)
		local crouchanim = manager:GetAnim(manager:GetEquippedWeapon(player), "Crouch")
		local idleanim = manager:GetAnim(manager:GetEquippedWeapon(player), "Idle")
		
		if player.Character.isCrouching.Value == false then
			player.Character.isCrouching.Value = true
			idleanim:Stop()
			crouchanim:Play()
			
			player.Character.Humanoid.WalkSpeed = 10
		else
			player.Character.isCrouching.Value = false
			crouchanim:Stop()
			idleanim:Play()
			player.Character.Humanoid.WalkSpeed = 16
		end
	else
		warn("Character does not exist.")
	end
end)

OnProne.OnServerEvent:Connect(function(player)
	if player.Character then
		if player.Character.isCrouching.Value == true then
			local manager = ServerWeaponManager.get(player) 
			local proneanim = manager:GetAnim(manager:GetEquippedWeapon(player), "Prone")
			local crouchanim = manager:GetAnim(manager:GetEquippedWeapon(player), "Crouch")
			
			if player.Character.isProning.Value == false then
				player.Character.isProning.Value = true 
				crouchanim:Stop()
				proneanim:Play()
				player.Character.Humanoid.WalkSpeed = 6
			else
				player.Character.isProning.Value = false
				proneanim:Stop()
				crouchanim:Play()  
				player.Character.Humanoid.WalkSpeed = 10
			end
		end
	else
		warn("Character does not exist.")
	end
end)

RunService.Heartbeat:Connect(function(dt)
	for _, player in pairs(game.Players:GetPlayers()) do
		if player.Character then
			if player.Character.isSprinting.Value == true and player.Character.Stamina.Value > 0 then
				player.Character.Stamina.Value -= 5 * dt
			elseif player.Character.isSprinting.Value == false and player.Character.Stamina.Value < 100 then
				player.Character.Stamina.Value += 5 * dt 
			end
			
			if player.Character.Stamina.Value <= 0 then
				player.Character.isTired.Value = true
			end
			
			if player.Character.isTired.Value == true and player.Character.Stamina.Value >= 25 then
				player.Character.isTired.Value = false
			end
		end
	end
end)

-- Backpack inventory controller (merged from BackpackServer).
-- Player.Backpack contains server-owned StringValues named Slot1, Slot2, etc.
-- Each value is the weapon name and has a numeric Slot attribute.
local BP_Players = game:GetService("Players")
local BP_ReplicatedStorage = game:GetService("ReplicatedStorage")
local BP_SelectWeapon = Events:WaitForChild("SelectWeapon")
local BP_MeleeAttack = Events:WaitForChild("MeleeAttack")
local BP_WeaponAssets = BP_ReplicatedStorage:WaitForChild("Weapons")
local BP_OnDamage = Events:WaitForChild("OnDamage")

local BP_DEFAULT_LOADOUT = {
	[1] = "M4A1",
	[2] = "Dual Sabres",
}

local BP_VALID_WEAPONS = {
	["M4A1"] = true,
	["Dual Sabres"] = true,
}

local BP_states = {}

local function BP_ensureInventory(player)
	local backpack = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 10)
	if not backpack then
		warn("[Backpack] Backpack unavailable for", player.Name)
		return nil
	end

	for slotNumber, weaponName in pairs(BP_DEFAULT_LOADOUT) do
		local slotName = "Slot" .. slotNumber
		local slotValue = backpack:FindFirstChild(slotName)
		if slotValue and not slotValue:IsA("StringValue") then
			warn("[Backpack] Ignoring non-StringValue named", slotValue:GetFullName())
		elseif not slotValue then
			slotValue = Instance.new("StringValue")
			slotValue.Name = slotName
			slotValue.Value = weaponName
			slotValue.Parent = backpack
		end
		if slotValue and slotValue:IsA("StringValue") then
			slotValue:SetAttribute("Slot", slotNumber)
		end
	end

	return backpack
end

local function BP_getSlotWeapon(player, slotNumber)
	if typeof(slotNumber) ~= "number" or slotNumber % 1 ~= 0 or slotNumber < 1 or slotNumber > 9 then
		return nil, "Invalid slot"
	end

	local backpack = player:FindFirstChildOfClass("Backpack")
	local slotValue = backpack and backpack:FindFirstChild("Slot" .. slotNumber)
	if not slotValue or not slotValue:IsA("StringValue") or slotValue:GetAttribute("Slot") ~= slotNumber then
		return nil, "Slot is unavailable"
	end

	local weaponName = slotValue.Value
	if not BP_VALID_WEAPONS[weaponName] or not BP_WeaponAssets:FindFirstChild(weaponName) then
		return nil, "Slot contains an unsupported weapon"
	end

	return weaponName
end

local function BP_setModelVisible(model, visible)
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			local alwaysTransparent = descendant:FindFirstChild("AlwaysTransparent") ~= nil
			descendant.Transparency = (visible and not alwaysTransparent) and 0 or 1
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.Massless = true
		end
	end
end

local function BP_stopWeaponAnimations(manager, fadeTime)
	if not manager then
		return
	end
	for _, animations in pairs(manager.Weapons or {}) do
		for _, track in pairs(animations) do
			if track.IsPlaying then
				track:Stop(fadeTime or 0.1)
			end
		end
	end
end

local function BP_ensureWeapon(player, weaponName)
	if not BP_VALID_WEAPONS[weaponName] then
		return nil, nil, "Unsupported weapon"
	end

	local character = player.Character
	if not character or not character.Parent then
		return nil, nil, "Character unavailable"
	end

	local weapon = character:FindFirstChild(weaponName)
	if not weapon then
		local package = BP_WeaponAssets:FindFirstChild(weaponName)
		local objectFolder = package and package:FindFirstChild("Object")
		local template = objectFolder and objectFolder:FindFirstChildWhichIsA("Model")
		if not template or not template.PrimaryPart then
			return nil, nil, "Weapon model is incomplete"
		end

		weapon = template:Clone()
		weapon.Name = weaponName
		BP_setModelVisible(weapon, false)
		weapon.Parent = character

		local torso = character:FindFirstChild("Torso") or character:FindFirstChild("UpperTorso")
		if not torso then
			weapon:Destroy()
			return nil, nil, "Character torso unavailable"
		end

		local motor = Instance.new("Motor6D")
		motor.Name = "BackpackWeaponMotor"
		motor.Part0 = torso
		motor.Part1 = weapon.PrimaryPart
		motor.Parent = torso
	end

	ServerWeaponManager.getOrCreate(player, character, weaponName)
	return weapon, ServerWeaponManager.get(player)
end

local function BP_setEquipped(player, slotNumber, shouldEquip)
	local state = BP_states[player]
	if not state then
		return false, "Backpack state unavailable"
	end

	local weaponName, slotError = BP_getSlotWeapon(player, slotNumber)
	if not weaponName then
		return false, slotError
	end

	local weapon, manager, weaponError = BP_ensureWeapon(player, weaponName)
	if not weapon then
		return false, weaponError
	end

	state.generation += 1
	local generation = state.generation
	BP_stopWeaponAnimations(manager, 0.08)

	for validName in pairs(BP_VALID_WEAPONS) do
		local other = player.Character and player.Character:FindFirstChild(validName)
		if other and other:IsA("Model") then
			BP_setModelVisible(other, false)
		end
	end

	if not shouldEquip then
		if state.equippedSlot ~= slotNumber then
			return false, "Slot is not equipped"
		end
		state.equipped = nil
		state.equippedSlot = nil
		player:SetAttribute("BackpackEquippedWeapon", "")
		player:SetAttribute("BackpackEquippedSlot", 0)
		player:SetAttribute("BackpackIsEquipped", false)
		local unequipTrack = manager:GetAnim(weaponName, "Unequip")
		if unequipTrack then
			unequipTrack:Play(0.05)
		end
		return true, "Holstered"
	end

	BP_setModelVisible(weapon, true)
	state.equipped = weaponName
	state.equippedSlot = slotNumber
	player:SetAttribute("BackpackEquippedWeapon", weaponName)
	player:SetAttribute("BackpackEquippedSlot", slotNumber)
	player:SetAttribute("BackpackIsEquipped", true)

	local equipTrack = manager:GetAnim(weaponName, "Equip")
	local idleTrack = manager:GetAnim(weaponName, "Idle")
	if equipTrack then
		equipTrack:Play(0.05)
		task.spawn(function()
			task.wait(math.max(equipTrack.Length, 0.05))
			if BP_states[player] == state and state.generation == generation and state.equipped == weaponName then
				equipTrack:Stop(0.05)
				if idleTrack then
					idleTrack:Play(0.1)
				end
			end
		end)
	elseif idleTrack then
		idleTrack:Play(0.1)
	end

	return true, "Equipped"
end

local function BP_startMovementLoop(player, character, state)
	if state.movementConnection then
		state.movementConnection:Disconnect()
	end

	local currentTrack
	local currentKey
	state.movementConnection = RunService.Heartbeat:Connect(function()
		if player.Character ~= character or not character.Parent then
			if currentTrack then
				currentTrack:Stop(0.1)
			end
			if state.movementConnection then
				state.movementConnection:Disconnect()
				state.movementConnection = nil
			end
			return
		end

		local weaponName = state.equipped
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local manager = ServerWeaponManager.get(player)
		if not weaponName or not humanoid or not manager then
			if currentTrack then
				currentTrack:Stop(0.1)
				currentTrack = nil
				currentKey = nil
			end
			return
		end

		local animationName = "Idle"
		if humanoid.MoveDirection.Magnitude > 0.05 then
			local rootPart = character:FindFirstChild("HumanoidRootPart")
			if rootPart then
				local relative = rootPart.CFrame:VectorToObjectSpace(humanoid.MoveDirection)
				if math.abs(relative.X) >= math.abs(relative.Z) then
					animationName = relative.X > 0 and "WalkRight" or "WalkLeft"
				else
					animationName = relative.Z < 0 and "WalkForward" or "WalkBackward"
				end
			end
			local sprinting = character:FindFirstChild("isSprinting")
			if sprinting and sprinting.Value then
				animationName = "Sprint"
			end
		end

		local nextKey = weaponName .. ":" .. animationName
		if nextKey ~= currentKey then
			if currentTrack then
				currentTrack:Stop(0.15)
			end
			currentKey = nextKey
			currentTrack = manager:GetAnim(weaponName, animationName)
			if currentTrack then
				currentTrack.Priority = Enum.AnimationPriority.Movement
				currentTrack:Play(0.15)
			end
		end
		if currentTrack and currentTrack.IsPlaying and animationName ~= "Idle" then
			currentTrack:AdjustSpeed(math.max(humanoid.WalkSpeed / 16, 0.1))
		end
	end)
end

local function BP_onCharacterAdded(player, character)
	BP_ensureInventory(player)
	ServerWeaponManager.remove(player)
	local state = BP_states[player]
	if not state then
		return
	end
	state.equipped = nil
	state.equippedSlot = nil
	state.generation += 1
	state.cooldowns = {}
	player:SetAttribute("BackpackEquippedWeapon", "")
	player:SetAttribute("BackpackEquippedSlot", 0)
	player:SetAttribute("BackpackIsEquipped", false)
	BP_startMovementLoop(player, character, state)
end

local function BP_onPlayerAdded(player)
	if BP_states[player] then
		return
	end
	BP_states[player] = {
		equipped = nil,
		equippedSlot = nil,
		generation = 0,
		cooldowns = {},
		requestReadyAt = 0,
		movementConnection = nil,
	}
	task.spawn(BP_ensureInventory, player)
	player.CharacterAdded:Connect(function(character)
		BP_onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(BP_onCharacterAdded, player, player.Character)
	end
end

BP_SelectWeapon.OnServerInvoke = function(player, action, slotNumber)
	if action ~= "Equip" and action ~= "Unequip" then
		return false, "Unknown backpack action"
	end
	local state = BP_states[player]
	if not state then
		return false, "Backpack state unavailable"
	end
	local now = os.clock()
	if now < state.requestReadyAt then
		return false, "Too many backpack requests"
	end
	state.requestReadyAt = now + 0.08
	return BP_setEquipped(player, slotNumber, action == "Equip")
end

BP_MeleeAttack.OnServerEvent:Connect(function(player, attackName)
	if attackName ~= "M1" and attackName ~= "M2" then
		return
	end

	local state = BP_states[player]
	local character = player.Character
	local slotWeapon = state and state.equippedSlot and BP_getSlotWeapon(player, state.equippedSlot)
	if not state or not character or state.equipped ~= "Dual Sabres" or slotWeapon ~= "Dual Sabres" or not player:GetAttribute("BackpackIsEquipped") then
		return
	end

	local rootPart = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not rootPart or not humanoid or humanoid.Health <= 0 then
		return
	end

	local package = BP_WeaponAssets:FindFirstChild("Dual Sabres")
	local info = package and package:FindFirstChild("Info")
	local cooldownValue = info and info:FindFirstChild(attackName .. "Cooldown")
	if attackName == "M1" and info then
		cooldownValue = info:FindFirstChild("M1Cooldown ") or cooldownValue
	end
	local cooldown = cooldownValue and cooldownValue.Value or (attackName == "M1" and 0.45 or 0.9)
	local now = os.clock()
	if now < (state.cooldowns[attackName] or 0) then
		return
	end
	state.cooldowns[attackName] = now + math.max(cooldown, 0.1)

	local manager = ServerWeaponManager.get(player)
	local attackTrack = manager and manager:GetAnim("Dual Sabres", attackName)
	if attackTrack then
		attackTrack:Play(0.05)
	end

	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = {character}
	overlap.MaxParts = 40
	local boxSize = attackName == "M1" and Vector3.new(6, 5, 7) or Vector3.new(7, 6, 9)
	local boxCFrame = rootPart.CFrame * CFrame.new(0, 0, -(boxSize.Z * 0.45))
	local hitHumanoids = {}

	for _, part in ipairs(workspace:GetPartBoundsInBox(boxCFrame, boxSize, overlap)) do
		local target = part:FindFirstAncestorOfClass("Model")
		local targetHumanoid = target and target:FindFirstChildOfClass("Humanoid")
		if targetHumanoid and targetHumanoid ~= humanoid and targetHumanoid.Health > 0 and not hitHumanoids[targetHumanoid] then
			local targetRoot = target:FindFirstChild("HumanoidRootPart") or target:FindFirstChild("Torso")
			if targetRoot and (targetRoot.Position - rootPart.Position).Magnitude <= 9 then
				hitHumanoids[targetHumanoid] = true
				local damageValue = info and info:FindFirstChild(attackName .. "Damage")
				local damage = damageValue and damageValue.Value or (attackName == "M1" and 25 or 40)
				local willDie = targetHumanoid.Health - damage <= 0
				targetHumanoid:TakeDamage(damage)
				BP_OnDamage:FireAllClients(target, "Dual Sabres", part, willDie)
			end
		end
	end
end)

BP_Players.PlayerRemoving:Connect(function(player)
	local state = BP_states[player]
	if state and state.movementConnection then
		state.movementConnection:Disconnect()
	end
	BP_states[player] = nil
	ServerWeaponManager.remove(player)
end)

for _, existingPlayer in ipairs(BP_Players:GetPlayers()) do
	task.spawn(BP_onPlayerAdded, existingPlayer)
end
BP_Players.PlayerAdded:Connect(BP_onPlayerAdded)

print("[Backpack] Player.Backpack slot inventory ready")

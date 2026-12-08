local player = game.Players.LocalPlayer
local character = player.Character or player.CharacterAdded:Wait()
local mouse = player:GetMouse()
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Events = game.ReplicatedStorage:WaitForChild("Events")
local OnCreateServerModel = Events:WaitForChild("OnCreateServerModel")
local OnEquip = Events:WaitForChild("OnEquip")
local OnSprint = Events:WaitForChild("OnSprint")
local OnReload = Events:WaitForChild("OnReload")
local OnCameraInterpolation = Events:WaitForChild("OnCameraInterpolation")
local OnCrouch = Events:WaitForChild("OnCrouch")
local OnShoot = Events:WaitForChild("OnShoot")
local OnProne = Events:WaitForChild("OnProne")
local OnDamage = Events:WaitForChild("OnDamage")
local OnLedgeGrab = Events:WaitForChild("OnLedgeGrab")
local OnBulletImpact = Events:WaitForChild("OnBulletImpact")
local OnWallHop = Events:WaitForChild("OnWallHop")
local BackpackRoot = workspace:WaitForChild("BackpackSystem_TEST")
local Backpack = player:WaitForChild("Backpack")
local SelectWeaponRemote = Events:WaitForChild("SelectWeapon")
local WeaponModules = BackpackRoot:WaitForChild("WeaponModules")
local ClientAPI = BackpackRoot:WaitForChild("ClientAPI")
local SelectSlotEvent = ClientAPI:WaitForChild("SelectSlot")
local StateChangedEvent = ClientAPI:WaitForChild("StateChanged")
local GetStateFunction = ClientAPI:WaitForChild("GetState")

local SLOT_KEYS = {
	[1] = Enum.KeyCode.One,
	[2] = Enum.KeyCode.Two,
	[3] = Enum.KeyCode.Three,
	[4] = Enum.KeyCode.Four,
	[5] = Enum.KeyCode.Five,
	[6] = Enum.KeyCode.Six,
	[7] = Enum.KeyCode.Seven,
	[8] = Enum.KeyCode.Eight,
	[9] = Enum.KeyCode.Nine,
}

local KEY_TO_SLOT = {}
for slot, keyCode in pairs(SLOT_KEYS) do
	KEY_TO_SLOT[keyCode] = slot
end

local WEAPON_CAPABILITIES = {
	["M4A1"] = {
		SupportsReload = true,
		SupportsAim = true,
		SupportsFireMode = true,
	},
	["Dual Sabres"] = {
		SupportsSecondary = true,
	},
}

local function getSlotConfig(slot)
	if typeof(slot) ~= "number" or slot % 1 ~= 0 or slot < 1 or slot > 9 then
		return nil
	end
	local slotValue = Backpack:FindFirstChild("Slot" .. slot)
	if not slotValue or not slotValue:IsA("StringValue") or slotValue:GetAttribute("Slot") ~= slot then
		return nil
	end
	local weaponName = slotValue.Value
	local moduleFolder = WeaponModules:FindFirstChild(weaponName)
	local scriptsFolder = moduleFolder and moduleFolder:FindFirstChild("Scripts")
	local capabilities = WEAPON_CAPABILITIES[weaponName]
	if not capabilities or not scriptsFolder then
		return nil
	end
	local viewModel = scriptsFolder:FindFirstChild("ViewModelRunner")
	local interface = scriptsFolder:FindFirstChild("InterfaceRunner")
	if not viewModel or not interface then
		return nil
	end
	return {
		Name = weaponName,
		Key = SLOT_KEYS[slot],
		ViewModel = viewModel,
		Interface = interface,
		SupportsReload = capabilities.SupportsReload == true,
		SupportsAim = capabilities.SupportsAim == true,
		SupportsFireMode = capabilities.SupportsFireMode == true,
		SupportsSecondary = capabilities.SupportsSecondary == true,
	}
end

local function getFirstAvailableSlot()
	for slot = 1, 9 do
		if getSlotConfig(slot) then
			return slot
		end
	end
	return nil
end

local LoadViewModel
local InterFaceModel
local currentSlot = 0
local switchBusy = false
local Component3D = require(game.ReplicatedStorage.Modules.init)
local currentViewModel
local lastDirection = nil
local isHoldingLeftMouse = false
local isHoldingShiftKey = false
local lastY = 0
local DEFAULT_BLOOD_RAY_COUNT = 5
local BLOOD_RAY_LENGTH = 8 
local BLOOD_GRAVITY = Vector3.new(0, -workspace.Gravity, 0)
local BLOOD_SPEED_MIN = 10
local BLOOD_SPEED_MAX = 22
local BLOOD_PARTICLE_LIFETIME = 4
local MainUI = player.PlayerGui:WaitForChild("MainUI")
local Frame3D = Component3D.new(player.PlayerGui.MainUI, 1650)
local Comp3D = Frame3D:GetComponent3D(player.PlayerGui.MainUI:WaitForChild("MainFrame"))
local InfoFrame3D = Frame3D:GetComponent3D(player.PlayerGui.MainUI:WaitForChild("InfoFrame"))
local ButtonFrame3D = Frame3D:GetComponent3D(player.PlayerGui.MainUI:WaitForChild("ButtonFrame"))
local BarFrame3D = Frame3D:GetComponent3D(player.PlayerGui.MainUI:WaitForChild("BarFrame")) 
Comp3D:Enable()
Comp3D.offset = CFrame.Angles(0, math.rad(-25), 0)
InfoFrame3D:Enable()
InfoFrame3D.offset = CFrame.Angles(0, math.rad(25), 0)
ButtonFrame3D:Enable()
ButtonFrame3D.offset = CFrame.Angles(0, math.rad(25), 0) 
BarFrame3D:Enable()
BarFrame3D.offset = CFrame.Angles(math.rad(25), 0, 0) * CFrame.new(0, 0, 350)

local ragdollObjects = {}

local VITAL_PARTS = {
	Head = 14,
	Torso = 10,
	UpperTorso = 10,
	LowerTorso = 7,
	HumanoidRootPart = 8,
}

local CONFIG = {
	TwistLowerAngle = -45,
	TwistUpperAngle = 45,
	SwingAngle = 60,
	Restitution = 0.1,
	Friction = 0.5,
}

local function getMotors(char)
	local motors = {}
	
	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("Motor6D") then
			table.insert(motors, desc)
		end
	end
	
	return motors
end

local function setAllCanCollide(char, state)
	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = state
		end
	end

	if char:FindFirstChild("HumanoidRootPart") then
		char.HumanoidRootPart.CanCollide = false
		char.HumanoidRootPart.Transparency = 1
	else
		warn("No HumanoidRootPart found")
	end
end

local function createBallSocket(part0, part1, motor)
	local att0 = Instance.new("Attachment")
	att0.CFrame = motor.C0
	att0.Parent = part0
	att0.Name = "RagdollAttachment0_" .. motor.Name

	local att1 = Instance.new("Attachment")
	att1.CFrame = motor.C1
	att1.Parent = part1
	att1.Name = "RagdollAttachment1_" .. motor.Name

	local bsc = Instance.new("BallSocketConstraint")
	bsc.Attachment0 = att0
	bsc.Attachment1 = att1
	bsc.LimitsEnabled = true
	bsc.TwistLimitsEnabled = true
	bsc.UpperAngle = CONFIG.SwingAngle
	bsc.TwistLowerAngle = CONFIG.TwistLowerAngle
	bsc.TwistUpperAngle = CONFIG.TwistUpperAngle
	bsc.Restitution = CONFIG.Restitution
	bsc.Parent = part0
	bsc.Name = "RagdollBSC_" .. motor.Name

	return bsc, att0, att1
end

local function enableRagdoll(char)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.PlatformStand = true

		setAllCanCollide(char, true)

		for _, part in ipairs(char:GetDescendants()) do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
				part.CustomPhysicalProperties = PhysicalProperties.new(0.7, CONFIG.Friction, CONFIG.Restitution, 0.5, 0.5)
			end
		end

		local motors = getMotors(char)
		for _, motor in ipairs(motors) do
			if motor.Part0 and motor.Part1 then
				local bsc, att0, att1 = createBallSocket(motor.Part0, motor.Part1, motor)
				table.insert(ragdollObjects, bsc)
				table.insert(ragdollObjects, att0)
				table.insert(ragdollObjects, att1)
				motor.Enabled = false
			end
		end

		print("Ragdoll for: ", char.Name)
	else
		warn("No humanoid found.")
	end
end

local function disableRagdoll(char)
	local hum = char:FindFirstChildOfClass("Humanoid")
	
	if hum then
		hum.PlatformStand = false

		for _, motor in ipairs(getMotors(char)) do
			motor.Enabled = true
		end

		for _, obj in ipairs(ragdollObjects) do
			if obj and obj.Parent then
				obj:Destroy()
			end
		end
		
		ragdollObjects = {}
		setAllCanCollide(char, false)

		if char:FindFirstChild("HumanoidRootPart") then
			char.HumanoidRootPart.CanCollide = true
			char.HumanoidRootPart.Transparency = 0
		end

		print("Disabled Ragdoll for:", char.Name)
	else
		warn("No humanoid found.")
	end
end

local function setup(char)
	character = char
	ragdollObjects = {}

	local Humanoid = char:WaitForChild("Humanoid")

	for _, part in ipairs(char:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
		end
	end
	
	if char:FindFirstChild("HumanoidRootPart") then
		char.HumanoidRootPart.CanCollide = true
	else
		warn("No HumanoidRootPart found.")
	end
end

local function getFaceDimensions(hitPart, hitNormal)
	local cf = hitPart.CFrame
	local s  = hitPart.Size

	local axisX = cf.RightVector
	local axisY = cf.UpVector
	local axisZ = cf.LookVector

	local dotX = math.abs(hitNormal:Dot(axisX))
	local dotY = math.abs(hitNormal:Dot(axisY))
	local dotZ = math.abs(hitNormal:Dot(axisZ))

	if dotX >= dotY and dotX >= dotZ then
		return s.Y, s.Z
	elseif dotY >= dotX and dotY >= dotZ then
		return s.X, s.Z
	else
		return s.X, s.Y
	end
end

local function getStableReference(hitNormal)
	local candidates = {Vector3.new(0, 1, 0),Vector3.new(1, 0, 0),Vector3.new(0, 0, 1),}
	
	for _, ref in ipairs(candidates) do
		if math.abs(hitNormal:Dot(ref)) < 0.99 then
			return ref
		end
	end
	
	return Vector3.new(1, 0, 0)
end

local function placeSurfaceDecal(templateName, hitPosition, hitNormal, hitPart, lifetime, impactDirection)
	lifetime = lifetime or 15

	local template = game.ReplicatedStorage.Objects:FindFirstChild(templateName):GetChildren()[math.random(1, #game.ReplicatedStorage.Objects:FindFirstChild(templateName):GetChildren())]
	if not template then
		warn("Decal template not found:", templateName)
		return
	end

	local decal = template:Clone()
	decal.Parent = workspace.TempObjects

	local offset = 0.001
	local position = hitPosition + hitNormal * offset

	local forwardVector
	if impactDirection and impactDirection.Magnitude > 0.01 then
		local proj = impactDirection - hitNormal * impactDirection:Dot(hitNormal)
		if proj.Magnitude > 0.01 then
			forwardVector = proj.Unit
		end
	end

	if not forwardVector then
		local ref = getStableReference(hitNormal)
		local right = hitNormal:Cross(ref).Unit
		forwardVector = right:Cross(hitNormal).Unit
	end

	local rightVector = hitNormal:Cross(forwardVector).Unit
	forwardVector = rightVector:Cross(hitNormal).Unit

	local jitter = (math.random() - 0.5) * (math.pi / 4.5)
	local cosJ, sinJ = math.cos(jitter), math.sin(jitter)
	local rotRight = rightVector * cosJ - forwardVector * sinJ
	local rotFwd = rightVector * sinJ + forwardVector * cosJ

	if hitPart and hitPart:IsA("BasePart") then
		local faceW, faceH = getFaceDimensions(hitPart, hitNormal)
		local maxAllowed = math.min(faceW, faceH) * 0.85
		local footprint = math.max(decal.Size.X, decal.Size.Z)
		if footprint > maxAllowed and maxAllowed > 0 then
			local scale = maxAllowed / footprint
			decal.Size = Vector3.new(decal.Size.X * scale, decal.Size.Y, decal.Size.Z * scale)
		end
	end

	decal.CFrame = CFrame.fromMatrix(position, rotRight, hitNormal, -rotFwd)

	if hitPart and hitPart:IsA("BasePart") then
		if hitPart.Anchored then
			decal.Anchored = true
		else
			decal.Anchored = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = decal
			weld.Part1 = hitPart
			weld.Parent = decal
		end
	else
		warn("hitPart is not an existing part.")
	end

	task.delay(lifetime, function()
		TweenService:Create(decal:FindFirstChildWhichIsA("Decal"), TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0), {Transparency = 1}):Play()
		
		task.wait(0.5)
		if decal and decal.Parent then
			decal:Destroy()
		else
			warn("Decal or Decal.Parent has already been destroyed or has been deleted already.")
		end
	end)
end

local function spawnBloodParticle(origin, initialVelocity, sourceChar)
	local drop = game.ReplicatedStorage.Objects.BloodParticle:Clone()
	drop.Position = origin
	drop.Parent = workspace.TempObjects

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {sourceChar, workspace.CurrentCamera}

	local velocity = initialVelocity
	local position = origin
	local elapsed = 0
	local connection

	connection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt

		if elapsed >= BLOOD_PARTICLE_LIFETIME then
			connection:Disconnect()
			drop:Destroy()
			return
		end

		local oldPosition = position
		velocity = velocity + BLOOD_GRAVITY * dt
		position = position + velocity * dt

		local delta = position - oldPosition
		local result = workspace:Raycast(oldPosition, delta, params)

		if result then
			connection:Disconnect() 
			drop:Destroy()

			placeSurfaceDecal("BloodSplatter", result.Position, result.Normal, result.Instance, 12, velocity.Unit)
		else
			drop.Position = position

			if velocity.Magnitude > 0.01 then
				drop.CFrame = CFrame.new(position, position + velocity.Unit)
			end
		end
	end)
end

local function sprayBloodSplatter(hitPosition, hitNormal, rayCount, sourceChar)
	local referenceVector

	if math.abs(hitNormal:Dot(Vector3.new(0, 1, 0))) < 0.9 then
		referenceVector = Vector3.new(0, 1, 0)
	else
		referenceVector = Vector3.new(1, 0, 0)
	end 

	local tangent = hitNormal:Cross(referenceVector).Unit
	local bitangent = hitNormal:Cross(tangent).Unit

	for i = 1, rayCount do
		local theta  = math.random() * math.pi * 2
		local phi = math.acos(math.random())
		local sinPhi = math.sin(phi)

		local dir = (hitNormal * math.cos(phi) + tangent * (sinPhi * math.cos(theta)) + bitangent * (sinPhi * math.sin(theta))).Unit

		local biasedDir = (dir + Vector3.new(0, 1, 0) * 0.5).Unit

		local speed = math.random(BLOOD_SPEED_MIN * 10, BLOOD_SPEED_MAX * 10) / 10
		local initialVelocity = biasedDir * speed

		local jitter = Vector3.new((math.random() - 0.5) * 0.3, (math.random() - 0.5) * 0.3, (math.random() - 0.5) * 0.3)

		spawnBloodParticle(hitPosition + hitNormal * 0.15 + jitter, initialVelocity, sourceChar)
	end
end

local function createBulletHole(hitPosition, hitNormal, hitPart)
	local isBloodHit = hitPart.Parent and hitPart.Parent:FindFirstChild("Humanoid")
	local bulletHoleTemplate 
	
	if isBloodHit then
		bulletHoleTemplate = game.ReplicatedStorage.Objects:FindFirstChild("BloodBulletHole")
	else
		bulletHoleTemplate = game.ReplicatedStorage.Objects:FindFirstChild("BulletHole")
	end
	
	if not bulletHoleTemplate then
		warn("BulletHole object not found in the Objects folder.")
		return
	end

	local bulletHole = bulletHoleTemplate:Clone()
	bulletHole.Parent = workspace.TempObjects or workspace

	local offset = 0.001
	local position = hitPosition + hitNormal * offset

	local referenceVector

	if math.abs(hitNormal:Dot(Vector3.new(0, 1, 0))) < 0.9 then
		referenceVector = Vector3.new(0, 1, 0)
	else
		referenceVector = Vector3.new(1, 0, 0)
	end 

	local rightVector = hitNormal:Cross(referenceVector).Unit
	local forwardVector = rightVector:Cross(hitNormal).Unit

	bulletHole.CFrame = CFrame.fromMatrix(position, rightVector, hitNormal, -forwardVector)

	if hitPart and hitPart:IsA("BasePart") then
		if hitPart.Anchored then
			bulletHole.Anchored = true
		else
			bulletHole.Anchored = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = bulletHole
			weld.Part1 = hitPart
			weld.Parent = bulletHole
		end
	else
		warn("hitPart doesn't exist or isn't a BasePart.")
	end

	local impactPart = Instance.new("Part")
	impactPart.Size = Vector3.new(0.1, 0.1, 0.1)
	impactPart.Transparency = 1
	impactPart.CanCollide = false
	impactPart.Anchored = true
	impactPart.CFrame = CFrame.new(position, position + hitNormal)
	impactPart.Parent = workspace.TempObjects or workspace

	local repParticle = game.ReplicatedStorage.Objects.Particles:FindFirstChild(hitPart.Material.Name)
	
	if repParticle then
		local particle = repParticle
		particle.Parent = impactPart
		particle:Emit(5)
	else
		warn("repParticle doesn't exist.")
	end

	task.delay(15, function()
		TweenService:Create(bulletHole, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0), {Size = Vector3.new(0.001, 0.001, 0.001)}):Play()
		TweenService:Create(bulletHole:FindFirstChildWhichIsA("Decal"), TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0), {Transparency = 1}):Play()
		
		task.wait(0.5)
		if bulletHole and bulletHole.Parent then
			bulletHole:Destroy()
		else
			warn("bulletHole or bulletHole.Parent has already been destroyed or has been deleted already.")
		end
	end)

	if isBloodHit then
		local hitPartName = hitPart.Name
		local rayCount = VITAL_PARTS[hitPartName] or DEFAULT_BLOOD_RAY_COUNT

		task.defer(function()
			sprayBloodSplatter(hitPosition, hitNormal, rayCount, hitPart.Parent)
		end)
	end
end

local function getCurrentConfig()
	return getSlotConfig(currentSlot)
end

local function buildBackpackState()
	local slots = {}
	for slot = 1, 9 do
		local config = getSlotConfig(slot)
		if config then
			slots[slot] = {
				Slot = slot,
				WeaponName = config.Name,
				KeyCode = config.Key and config.Key.Name or nil,
			}
		end
	end

	local config = getCurrentConfig()
	return {
		SelectedSlot = currentSlot,
		WeaponName = config and config.Name or nil,
		IsEquipped = currentViewModel ~= nil and currentViewModel.CurrentBooleans.Equipped == true,
		IsBusy = switchBusy,
		Slots = slots,
	}
end

local function publishBackpackState()
	StateChangedEvent:Fire(buildBackpackState())
end

GetStateFunction.OnInvoke = buildBackpackState

local slotValueConnections = {}
local backpackConnections = {}

local function clearBackpackConnections()
	for _, connection in pairs(slotValueConnections) do
		connection:Disconnect()
	end
	table.clear(slotValueConnections)
	for _, connection in ipairs(backpackConnections) do
		connection:Disconnect()
	end
	table.clear(backpackConnections)
end

local function watchSlotValue(child)
	if not child:IsA("StringValue") then
		return
	end
	if slotValueConnections[child] then
		slotValueConnections[child]:Disconnect()
	end
	slotValueConnections[child] = child.Changed:Connect(publishBackpackState)
	publishBackpackState()
end

local function bindBackpack(newBackpack)
	if Backpack == newBackpack and #backpackConnections > 0 then
		return
	end
	clearBackpackConnections()
	Backpack = newBackpack
	for _, child in ipairs(Backpack:GetChildren()) do
		watchSlotValue(child)
	end
	table.insert(backpackConnections, Backpack.ChildAdded:Connect(watchSlotValue))
	table.insert(backpackConnections, Backpack.ChildRemoved:Connect(function(child)
		local connection = slotValueConnections[child]
		if connection then
			connection:Disconnect()
			slotValueConnections[child] = nil
		end
		publishBackpackState()
	end))
	publishBackpackState()
end

bindBackpack(Backpack)

function switchToSlot(slot, forceEquip)
	local config = getSlotConfig(slot)
	if switchBusy or not config then
		return
	end

	switchBusy = true
	publishBackpackState()
	isHoldingLeftMouse = false

	if currentViewModel and currentSlot == slot then
		local shouldEquip = forceEquip or not currentViewModel.CurrentBooleans.Equipped
		if shouldEquip and not currentViewModel.CurrentBooleans.Equipped then
			local ok, accepted = pcall(function()
				return SelectWeaponRemote:InvokeServer("Equip", slot)
			end)
			if ok and accepted then
				currentViewModel:equip()
			end
		elseif not shouldEquip and currentViewModel.CurrentBooleans.Equipped then
			local ok, accepted = pcall(function()
				return SelectWeaponRemote:InvokeServer("Unequip", slot)
			end)
			if ok and accepted then
				currentViewModel:unequip()
			end
		end
		switchBusy = false
		publishBackpackState()
		return
	end

	if currentViewModel then
		local oldSlot = currentSlot
		if currentViewModel.CurrentBooleans.Equipped then
			pcall(function()
				SelectWeaponRemote:InvokeServer("Unequip", oldSlot)
			end)
			currentViewModel:unequip()
		end
		if currentViewModel.destroy then
			currentViewModel:destroy()
		end
	end

	LoadViewModel = require(config.ViewModel)
	InterFaceModel = require(config.Interface)
	currentViewModel = LoadViewModel.new()
	currentSlot = slot

	local ok, accepted, message = pcall(function()
		return SelectWeaponRemote:InvokeServer("Equip", slot)
	end)
	if ok and accepted then
		currentViewModel:equip()
	else
		warn("[Backpack] Equip failed:", message)
	end

	switchBusy = false
	publishBackpackState()
end

SelectSlotEvent.Event:Connect(function(slot, forceEquip)
	if typeof(slot) ~= "number" then
		return
	end
	task.spawn(switchToSlot, math.floor(slot), forceEquip == true)
end)

local function onCharacterAdded(character)
	bindBackpack(player:WaitForChild("Backpack"))
	setup(character)
	isHoldingLeftMouse = false

	if currentViewModel and currentViewModel.destroy then
		currentViewModel:destroy()
	end
	currentViewModel = nil
	currentSlot = 0
	publishBackpackState()

	local Humanoid = character:WaitForChild("Humanoid")
	Humanoid.StateChanged:Connect(function(oldState, newState)
		if not currentViewModel then
			return
		end
		if newState == Enum.HumanoidStateType.Jumping then
			currentViewModel:jump()
		elseif newState == Enum.HumanoidStateType.Landed then
			local fallSpeed = math.abs(character.HumanoidRootPart.AssemblyLinearVelocity.Y)
			currentViewModel:land(fallSpeed > 30)
		end
	end)

	task.spawn(function()
		Backpack:WaitForChild("Slot1", 5)
		local firstSlot = getFirstAvailableSlot()
		if firstSlot then
			switchToSlot(firstSlot, true)
		else
			warn("[Backpack] No usable StringValue slots were found")
		end
	end)
end

local function raycastDownward(wallResult)
	if currentViewModel.CurrentBooleans.Climbing == false then 
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = {character, workspace.CurrentCamera}

		local humanoid = character:WaitForChild("Humanoid")
		local state = humanoid:GetState()

		if state == Enum.HumanoidStateType.Jumping then
			local root = character:WaitForChild("HumanoidRootPart")
			local aboveHit = Vector3.new(wallResult.Position.X, root.Position.Y + 10, wallResult.Position.Z)
			local downDirection = Vector3.new(0, -50, 0)
			local result = workspace:Raycast(aboveHit, downDirection, params)

			if result and result.Normal.Y > 0.7 then
				local root = character:WaitForChild("HumanoidRootPart")
				local wallNormal = wallResult.Normal
				local finalPosition = Vector3.new(wallResult.Position.X + wallNormal.X * 2, result.Position.Y, wallResult.Position.Z + wallNormal.Z * 2)

				--[[
				--Debug
				print("Result Position:", result.Position)
				print("Final Position:", finalPosition)
				print("Root Position:", root.Position)
				--]]
				
				task.wait(0.5)

				local runFunc = coroutine.wrap(function()
					currentViewModel:ledgeGrab(finalPosition, result.Position)
				end)

				runFunc()
				local sendPacket = {finalPosition, result.Position}
				OnLedgeGrab:FireServer(sendPacket)
			end
		end
	end
end

local function raycastForward()
	if currentViewModel and currentViewModel.CurrentBooleans.Climbing == false then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = {character, workspace.CurrentCamera}

		local head = character:WaitForChild("HumanoidRootPart")
		local lookVector = head.CFrame.LookVector

		local flat = Vector3.new(lookVector.X, 0, lookVector.Z) 
		if flat.Magnitude > 0.01 then
			local flatLook = flat.Unit

			local origin = head.Position + flatLook * 0.5
			local direction = flatLook * 2.5

			local result = workspace:Raycast(origin, direction, params)
			local kneeHit = workspace:Raycast(origin + Vector3.new(0, -2, 0), flatLook * 2.5, params)
			local hipHit = workspace:Raycast(origin, flatLook * 2.5, params)

			if kneeHit and not hipHit then
				if character.Humanoid:GetState() == Enum.HumanoidStateType.Jumping then
					local wallNormal = kneeHit.Normal
					local wallTopY = kneeHit.Instance.Position.Y + kneeHit.Instance.Size.Y / 2
					local finalPosition = Vector3.new(kneeHit.Position.X + lookVector.X * 2, wallTopY + head.Size.Y, kneeHit.Position.Z + lookVector.Z * 2)
					
					local sendPacket = {finalPosition, wallTopY, wallNormal}
					OnWallHop:FireServer(sendPacket)
					currentViewModel:wallHop(finalPosition, kneeHit.Position, wallNormal)
				end
			end   

			if result then
				local hitPart = result.Instance
				local model = hitPart:FindFirstAncestorOfClass("Model")
				local hitPlayer = game.Players:GetPlayerFromCharacter(model)

				if not hitPlayer then
					currentViewModel:pushUp(true)
					raycastDownward(result)
				end
			else
				currentViewModel:pushUp(false)
			end
		end
	end
end

OnDamage.OnClientEvent:Connect(function(enemy, weapon, hitPart, isDead)
	if enemy:FindFirstChild(hitPart.Name) then
		local humanoid = enemy:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
		if humanoid and animator then
			if isDead == false then
				local clearString = (string.gsub("Hit"..hitPart.Name, " ", ""))
				
				if game.ReplicatedStorage.Weapons:FindFirstChild(weapon).ServerAnimations:FindFirstChild(clearString) then
					local hitAnimation = enemy.Humanoid.Animator:LoadAnimation(game.ReplicatedStorage.Weapons:FindFirstChild(weapon).ServerAnimations:FindFirstChild(clearString))
					hitAnimation:Play()
				else
					print("HitAnim doesn't exist.")
				end
			else
				local hum = enemy:FindFirstChildOfClass("Humanoid")

				if hum and hum.PlatformStand then
					local clearString = (string.gsub("Death"..hitPart.Name, " ", ""))
					
					if game.ReplicatedStorage.Weapons:FindFirstChild(weapon).ServerAnimations:FindFirstChild(clearString) then 
						local deadAnimation = enemy.Humanoid.Animator:LoadAnimation(game.ReplicatedStorage.Weapons:FindFirstChild(weapon).ServerAnimations:FindFirstChild(clearString))

						if not deadAnimation.IsPlaying then
							deadAnimation:Play()

							task.wait(deadAnimation.Length)
							enableRagdoll(enemy)
						end
					else
						print("DeadAnim doesn't exist.")
					end
				else
					warn("Humanoid doesn't exist and Humanoid.PlatformStand doesn't exist.")
				end
			end
		else
			warn("Enemy doesn't have a Humanoid or an Animator")
		end
	end
end)

OnBulletImpact.OnClientEvent:Connect(function(hitPosition, hitNormal, hitPart, weaponName)
	if type(hitPosition) ~= "vector" or type(hitNormal) ~= "vector" then
		warn("Invalid bullet impact data from player:", player.Name)
		return
	end

	if player.Character and player.Character:FindFirstChild(weaponName) then
		createBulletHole(hitPosition, hitNormal, hitPart)
	end
end)

OnShoot.OnClientEvent:Connect(function(originalChar, weaponName)
	if player.Character ~= originalChar then
		for _, particle in pairs(originalChar:FindFirstChild(weaponName).FirePart:GetDescendants()) do
			if particle:IsA("ParticleEmitter") then
				particle:Emit(1)
			elseif particle:IsA("SpotLight") then
				particle.Enabled = true
			end
		end
	end
end)

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end

	local requestedSlot = KEY_TO_SLOT[input.KeyCode]
	if requestedSlot then
		task.spawn(switchToSlot, requestedSlot, false)
		return
	end

	if not currentViewModel or switchBusy then
		return
	end

	local config = getCurrentConfig()
	if input.KeyCode == Enum.KeyCode.R and config and config.SupportsReload and currentViewModel.reload then
		OnReload:FireServer(config.Name)
		currentViewModel:reload()
	elseif input.KeyCode == Enum.KeyCode.C or input.KeyCode == Enum.KeyCode.LeftControl then
		OnCrouch:FireServer()
		currentViewModel:crouch()
	elseif input.KeyCode == Enum.KeyCode.F and config and config.SupportsFireMode and currentViewModel.changeMode then
		currentViewModel:changeMode()
	elseif input.KeyCode == Enum.KeyCode.X then
		OnProne:FireServer()
		currentViewModel:prone()
	elseif input.KeyCode == Enum.KeyCode.LeftShift then
		if character.isTired.Value == false and character.Stamina.Value > 0 then
			OnSprint:FireServer(true)
			currentViewModel:sprint()
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
		if currentViewModel.CurrentBooleans.Equipped then
			isHoldingLeftMouse = true
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		if config and config.SupportsSecondary and currentViewModel.secondary then
			currentViewModel:secondary()
		elseif config and config.SupportsAim and currentViewModel.aim then
			currentViewModel:aim()
		end
	end
end)

UserInputService.InputEnded:Connect(function(input, gameProcessed)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		isHoldingLeftMouse = false
	elseif input.KeyCode == Enum.KeyCode.LeftShift and currentViewModel then
		OnSprint:FireServer(false)
		if currentViewModel:returnBooleans().Sprinting then
			currentViewModel:sprint()
		end
	end
end)

RunService.RenderStepped:Connect(function(deltaTime)
	local camCF = workspace.CurrentCamera.CFrame
	local character = player.Character
	local hrp = character:FindFirstChild("HumanoidRootPart")
	
	if character and hrp then
		local head = character:FindFirstChild("Head")
		local hum = character:FindFirstChild("Humanoid")
		local torso = character:FindFirstChild("Torso")

		local pitch = 0
		local yaw = 0

		if head and torso then
			local relative = hrp.CFrame:ToObjectSpace(camCF)
			local look = relative.LookVector

			pitch = math.asin(math.clamp(look.Y, -1, 1))
			yaw = math.atan2(-look.X, -look.Z)
		else
			warn("No Head or Torso detected.")
		end

		pitch = math.clamp(pitch, -math.pi / 2, math.pi / 2)
		yaw = math.clamp(yaw, -math.pi / 2, math.pi / 2)

		local pitchNorm = pitch / (math.pi / 2)
		local yawNorm = yaw / (math.pi / 2)

		local sendYaw = math.floor(yawNorm * 100) + 128

		local sendPitch = math.floor(pitchNorm * 100) + 128
		local bitSend =
			bit32.band(sendPitch, 0xFF) +
			bit32.lshift(bit32.band(sendYaw, 0xFF), 8)
		
		if bitSend > 0 then
			OnCameraInterpolation:FireServer(bitSend)
		else
			warn("Something went wrong with the head of the user, specifically the headCross and asinDiffDist in this function.")
		end
		
		if currentViewModel then
			local sway = currentViewModel:returnSprings().sway:update(deltaTime)
			local walkCycle = currentViewModel:returnSprings().walkCycle:update(deltaTime)
			local jump = currentViewModel:returnSprings().jumpCycle:update(deltaTime)
			local setOffset = CFrame.Angles(0, -sway.x * 0.2, sway.y * 0.2) * CFrame.Angles(0, walkCycle.y * 0.25, walkCycle.x * 0.25) * CFrame.Angles(jump.x * 0.25, jump.y * 0.25, jump.z * 0.25) * CFrame.new(walkCycle.x * 0.25, walkCycle.y * 0.25, 0)
			Comp3D.offset = CFrame.Angles(0, math.rad(-25), 0) * setOffset * CFrame.new(-50, 0, 0)
			InfoFrame3D.offset = CFrame.Angles(0, math.rad(25), 0) * setOffset:Inverse() * CFrame.new(-50, -25, 0)
			ButtonFrame3D.offset = CFrame.Angles(0, math.rad(25), 0) * setOffset:Inverse() * CFrame.new(-50, -25, 0)
			
			InterFaceModel:update(currentViewModel) 
			InterFaceModel:cacheOriginalPositions()
			raycastForward() 

			if isHoldingLeftMouse == true then
				currentViewModel:shoot(mouse.Hit.Position)
			end

			local velocity = hrp.Velocity
			local localVelocity = hrp.CFrame:VectorToObjectSpace(velocity)
			local x = localVelocity.X
			local z = localVelocity.Z
			local newDirection = nil

			if math.abs(x) < 0.5 and math.abs(z) < 0.5 then
				newDirection = nil
			elseif math.abs(z) >= math.abs(x) then
				if z < 0 then
					newDirection = "Forward"
				else
					newDirection = "Backward"
				end
			else
				if x < 0 then
					newDirection = "Left"
				else
					newDirection = "Right"
				end
			end 

			if newDirection ~= lastDirection then
				lastDirection = newDirection
				currentViewModel:directionalMovement(newDirection)
			end
		end
		
		if currentViewModel then
			local booleans = currentViewModel:returnBooleans()
			if player.Character.Stamina.Value <= 0 and booleans.Sprinting then
				OnSprint:FireServer(false)
				currentViewModel:sprint()
			end
			
			if player.Character.isClimbing.Value == true then
				if booleans.Sprinting then
					currentViewModel:sprint()
				end
				if booleans.Aiming and getCurrentConfig() and getCurrentConfig().SupportsAim then
					currentViewModel:aim()
				end
			end
			
			if booleans.Sprinting and UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) == false then
				currentViewModel:sprint()
			end
		end
	else
		warn("Character or HumanoidRootPart doesn't exist.")
	end
end)

RunService:BindToRenderStep("SyncRootToCamera", Enum.RenderPriority.Camera.Value + 1, function()
	local _, yaw, _ = workspace.CurrentCamera.CFrame:ToOrientation()
	character.HumanoidRootPart.CFrame = CFrame.new(character.HumanoidRootPart.Position) * CFrame.Angles(0, yaw, 0) 
end)

character.Humanoid:GetPropertyChangedSignal("Health"):Connect(function()
	if character.Humanoid.Health <= 0 then
		TweenService:Create(MainUI.BarFrame.BarFrame.HealthBar.UIGradient, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Offset = Vector2.new(1 * (character.Humanoid.Health / character.Humanoid.MaxHealth), 0)}):Play()
	end
end)

character.Stamina:GetPropertyChangedSignal("Value"):Connect(function()
	if character.Stamina.Value <= 0 then
		TweenService:Create(MainUI.BarFrame.BarFrame.SprintBar.UIGradient, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Offset = Vector2.new(1 * (character.Stamina.Value / 100), 0)}):Play()
	end
end) 

if character then
	onCharacterAdded(character)
end

player.CharacterAdded:Connect(onCharacterAdded)
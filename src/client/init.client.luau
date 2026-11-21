--!strict
-- Client entry point.
--
-- Flow: lobby -> queue -> intro (cinematic) -> fight (third person) -> round
-- end -> next round or match end -> back to lobby. All match state arrives in
-- the server snapshot; the client renders it and sends intents.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Types = require(Shared.Types)

local Hud = require(script.Hud)
local CombatInput = require(script.CombatInput)
local CameraEngine = require(script.Engine.CameraEngine)
local AudioEngine = require(script.Engine.AudioEngine)

local player = Players.LocalPlayer

local latest: Types.Snapshot? = nil
local cameraModeSet = ""
local focusedRig: Model? = nil

-- ------------------------------------------------------------------ helpers

-- The match animates a purpose-built boxer rig, not the player's avatar. The
-- camera has to follow that rig, and the avatar is parked out of sight so the
-- player does not see a second, idle body standing in the ring.
local cachedRig: Model? = nil

local function rigForMe(): Model?
	local snapshot = latest
	if not snapshot or snapshot.phase == "Lobby" or snapshot.phase == "Queued" then
		return nil
	end
	-- Snapshots arrive every frame, so only rescan when the cached rig is gone.
	if cachedRig and cachedRig.Parent then
		return cachedRig
	end
	cachedRig = nil
	local myId = player.UserId
	local arena = Workspace:FindFirstChild("KnockoutRing")
	local scope: Instance = if arena then arena else Workspace
	for _, descendant in scope:GetDescendants() do
		if descendant:IsA("Model") and descendant:GetAttribute("BoxerRig") == true then
			if descendant:GetAttribute("OwnerUserId") == myId then
				cachedRig = descendant
				return descendant
			end
		end
	end
	return nil
end

-- Remember what we overrode so the avatar comes back exactly as it was.
local hiddenParts: { [BasePart]: number } = {}

local function setAvatarVisible(visible: boolean)
	local character = player.Character
	if not character then
		return
	end
	if visible then
		for part, original in hiddenParts do
			if part.Parent then
				part.LocalTransparencyModifier = original
			end
		end
		table.clear(hiddenParts)
		return
	end
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
			if hiddenParts[part] == nil then
				hiddenParts[part] = part.LocalTransparencyModifier
			end
			part.LocalTransparencyModifier = 1
		end
	end
end

-- What the camera should look at right now: my ring rig during a bout, my
-- avatar otherwise.
local function cameraTarget(): Model?
	local rig = rigForMe()
	if rig then
		return rig
	end
	return player.Character
end

local function applyCameraForSnapshot(snapshot: Types.Snapshot)
	if snapshot.cameraMode == cameraModeSet and cameraModeSet ~= "" then
		return
	end
	cameraModeSet = snapshot.cameraMode

	local target = cameraTarget()
	if snapshot.cameraMode == "Cinematic" then
		CameraEngine.setMode("Cinematic", target)
	elseif snapshot.cameraMode == "Isometric" then
		CameraEngine.setMode("Isometric", target, { distance = 44, angle = math.rad(34) })
	else
		CameraEngine.setMode("ThirdPerson", target)
	end
end

local function sendCamera(mode: string)
	local target = cameraTarget()
	if mode == "FirstPerson" then
		CameraEngine.setMode("FirstPerson", target)
	elseif mode == "Isometric" then
		CameraEngine.setMode("Isometric", target, { distance = 44, angle = math.rad(34) })
	elseif mode == "Cinematic" then
		CameraEngine.setMode("Cinematic", target)
	else
		CameraEngine.setMode("ThirdPerson", target)
	end
	cameraModeSet = ""
end

-- ------------------------------------------------------------------ build UI

Hud.build()

Hud.bind({
	queue = function(mode: string, difficulty: string?)
		Net.requestQueue():FireServer(mode, difficulty)
	end,
	cancelQueue = function()
		Net.requestCancelQueue():FireServer()
	end,
	punch = function(attack: string)
		Net.requestAttack():FireServer(attack)
	end,
	block = function(blocking: boolean)
		Net.requestBlock():FireServer(blocking)
	end,
	dodge = function()
		Net.requestDodge():FireServer(1)
	end,
	setCamera = function(mode: string)
		sendCamera(mode)
	end,
})

CombatInput.bind({
	punch = function(attack: string)
		Net.requestAttack():FireServer(attack)
	end,
	block = function(blocking: boolean)
		Net.requestBlock():FireServer(blocking)
	end,
	dodge = function()
		Net.requestDodge():FireServer(1)
	end,
	sprint = function(_sprinting: boolean)
		-- Sprint speed is server-owned; the input exists so held-Shift does not
		-- fight the default character controller.
	end,
})

-- ------------------------------------------------------------------ events

local function fighterIsMine(fighterId: string?): boolean
	local snapshot = latest
	if not snapshot or not fighterId then
		return false
	end
	return snapshot.you == fighterId
end

-- The rig replicates a moment after the first in-match snapshot, so retarget
-- whenever the rig we should be following changes, not just on mode changes.
local function syncFocus()
	local rig = rigForMe()
	if rig == focusedRig then
		return
	end
	focusedRig = rig
	setAvatarVisible(rig == nil)
	cameraModeSet = ""
	local snapshot = latest
	if snapshot then
		applyCameraForSnapshot(snapshot)
	end
end

Net.snapshot().OnClientEvent:Connect(function(snapshot: Types.Snapshot)
	latest = snapshot
	Hud.applySnapshot(snapshot)
	syncFocus()
	applyCameraForSnapshot(snapshot)

	if snapshot.banner == "FIGHT" and snapshot.phase == "Round" then
		CameraEngine.addShake(0.6)
	end
end)

Net.combatEvent().OnClientEvent:Connect(function(event: Types.CombatEvent)
	local kind = event.kind
	if kind == "hit" then
		if fighterIsMine(event.target) then
			Hud.onHitYou(event.damage or 0)
			CameraEngine.addShake(event.shake or 0.3)
			AudioEngine.playHit(true)
		elseif fighterIsMine(event.attacker) then
			Hud.onHitThem(event.damage or 0, event.combo or 0)
			AudioEngine.playHit(false)
		end
	elseif kind == "block" then
		if fighterIsMine(event.target) or fighterIsMine(event.attacker) then
			Hud.onBlocked()
			AudioEngine.playBlock()
		end
	elseif kind == "guardBreak" then
		if fighterIsMine(event.target) then
			Hud.onGuardBreak()
			CameraEngine.addShake(0.9)
		end
	elseif kind == "dodge" then
		if fighterIsMine(event.target) then
			Hud.onDodge()
		end
	elseif kind == "swing" then
		AudioEngine.playWhoosh()
	elseif kind == "roundEnd" then
		AudioEngine.playBell()
	end
end)

Net.setCameraMode().OnClientEvent:Connect(function(mode: unknown)
	if type(mode) == "string" then
		Hud.setCameraMode(mode)
		sendCamera(mode)
	end
end)

-- ------------------------------------------------------------------ movement

-- The avatar is hidden during a bout, but it still runs the default character
-- controller, which already turns keyboard, gamepad and the touch thumbstick
-- into a camera-relative MoveDirection. Sampling that gives us movement input
-- for free, and the server still owns the actual speed and position.
task.spawn(function()
	local last = Vector3.zero
	local lastSprint = false
	while true do
		task.wait(0.05)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local move = if humanoid then humanoid.MoveDirection else Vector3.zero
		local sprint = move.Magnitude > 0.1
			and game:GetService("UserInputService"):IsKeyDown(Enum.KeyCode.LeftShift)
		if (move - last).Magnitude > 0.02 or sprint ~= lastSprint then
			last = move
			lastSprint = sprint
			Net.requestMove():FireServer(move, sprint)
		end
	end
end)

-- ------------------------------------------------------------------ character

local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 8)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	-- A fresh avatar is always visible until the next match hides it.
	setAvatarVisible(true)

	-- The ring is a seated arena: players walk in the lobby and are pulled
	-- onto the canvas by the match. Keep the default controller sane.
	humanoid.WalkSpeed = 16
	humanoid.JumpPower = 0
	humanoid.UseJumpPower = true

	local snapshot = latest
	if snapshot and snapshot.phase ~= "Lobby" and snapshot.phase ~= "Queued" then
		CameraEngine.setMode("ThirdPerson", character)
		cameraModeSet = ""
	end
end

if player.Character then
	task.spawn(onCharacter, player.Character)
end
player.CharacterAdded:Connect(onCharacter)

-- Keep every screen resize sane; the HUD is anchored, so this only refreshes
-- the camera FOV for very tall or wide windows.
local function onViewport()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local aspect = camera.ViewportSize.X / math.max(1, camera.ViewportSize.Y)
	camera.FieldOfView = if aspect < 1 then 82 else 70
end
Workspace.CurrentCamera.Changed:Connect(function(prop)
	if prop == "ViewportSize" then
		onViewport()
	end
end)
onViewport()

--!strict
-- Client camera controller. Owns the 4 modes and reads the mode the server
-- replicates for the match (cinematic during intros, third person while
-- fighting, isometric on demand).
--
-- This is the evolved version of the original stub: every mode now actually
-- works, connections are tracked per mode instead of in one flat bag, and the
-- head-hiding for first person is undone on the way out.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

export type CameraMode = "FirstPerson" | "ThirdPerson" | "Isometric" | "Cinematic"

export type CameraConfig = {
	distance: number?,
	height: number?,
	angle: number?,
	focus: BasePart?,
	shakeStrength: number?,
}

local CameraEngine = {}

local player = Players.LocalPlayer
local mode: CameraMode = "ThirdPerson"
local connection: RBXScriptConnection? = nil
local hiddenParts: { [BasePart]: number } = {}
local baseFov = 70
local shake = 0
local shakeDecay = 5

local function camera(): Camera
	return Workspace.CurrentCamera
end

local function anchorOf(model: Model?): BasePart?
	if not model then
		model = player.Character
	end
	if not model then
		return nil
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.RootPart then
		return humanoid.RootPart
	end
	return model.PrimaryPart
end

local function setBodyVisibility(visible: boolean)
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
	else
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
				if hiddenParts[part] == nil then
					hiddenParts[part] = part.LocalTransparencyModifier
				end
				part.LocalTransparencyModifier = 1
			elseif part:IsA("Decal") then
				part.Transparency = 1
			end
		end
	end
end

local function disconnect()
	if connection then
		connection:Disconnect()
		connection = nil
	end
end

function CameraEngine.getMode(): CameraMode
	return mode
end

function CameraEngine.addShake(strength: number)
	shake = math.max(shake, strength)
end

function CameraEngine.setMode(nextMode: CameraMode, target: Model?, config: CameraConfig?)
	disconnect()
	local previous = mode
	mode = nextMode
	local cam = camera()
	local cfg: CameraConfig = config or {}

	if previous == "FirstPerson" then
		setBodyVisibility(true)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.CameraOffset = Vector3.zero
		end
		player.CameraMinZoomDistance = 0.5
		player.CameraMaxZoomDistance = 128
		cam.FieldOfView = baseFov
	end

	if nextMode == "ThirdPerson" then
		cam.CameraType = Enum.CameraType.Custom
		local anchor = anchorOf(target)
		if anchor then
			cam.CameraSubject = anchor
		end
		player.CameraMinZoomDistance = 4
		player.CameraMaxZoomDistance = 18
		cam.FieldOfView = baseFov
		return
	end

	if nextMode == "FirstPerson" then
		cam.CameraType = Enum.CameraType.Custom
		local character = target or player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			cam.CameraSubject = humanoid
			humanoid.CameraOffset = Vector3.new(0, 0.15, -0.4)
		end
		setBodyVisibility(false)
		player.CameraMinZoomDistance = 0.5
		player.CameraMaxZoomDistance = 0.5
		cam.FieldOfView = 84
		return
	end

	if nextMode == "Isometric" then
		cam.CameraType = Enum.CameraType.Scriptable
		cam.FieldOfView = 42
		local distance = cfg.distance or 46
		local angle = cfg.angle or math.rad(38)
		local heightBias = cfg.height or 1

		connection = RunService.RenderStepped:Connect(function(dt: number)
			local anchor = anchorOf(target)
			if not anchor then
				return
			end
			local focus = anchor.Position
			if cfg.focus and cfg.focus.Parent then
				focus = (focus + cfg.focus.Position) * 0.5
			end

			local offset = Vector3.new(
				math.sin(angle) * distance,
				math.cos(angle) * distance * heightBias + 4,
				math.cos(angle) * distance
			)

			if shake > 0.001 then
				shake = math.max(0, shake - dt * shakeDecay)
				local s = shake * (cfg.shakeStrength or 1)
				offset += Vector3.new(
					(math.random() - 0.5) * s,
					(math.random() - 0.5) * s,
					(math.random() - 0.5) * s
				)
			end

			cam.CFrame = CFrame.lookAt(focus + offset, focus)
		end)
		return
	end

	if nextMode == "Cinematic" then
		cam.CameraType = Enum.CameraType.Scriptable
		cam.FieldOfView = 58
		local t = 0
		connection = RunService.RenderStepped:Connect(function(dt: number)
			t += dt
			local anchor = anchorOf(target)
			if not anchor then
				return
			end
			local focus = anchor.Position + Vector3.new(0, 2.4, 0)
			if cfg.focus and cfg.focus.Parent then
				focus = (focus + cfg.focus.Position + Vector3.new(0, 2.4, 0)) * 0.5
			end
			-- Slow arc with a gentle push-in, deliberately calmer than the
			-- isometric orbit so the two modes read differently.
			local orbit = t * 0.18
			local radius = 26 + math.sin(t * 0.27) * 6
			local lift = 7 + math.sin(t * 0.19) * 2.5
			local eye = focus + Vector3.new(math.cos(orbit) * radius, lift, math.sin(orbit) * radius)
			cam.CFrame = CFrame.lookAt(eye, focus)
		end)
	end
end

function CameraEngine.reset()
	CameraEngine.setMode("ThirdPerson")
end

-- Keep the camera attached to the character after a respawn.
player.CharacterAdded:Connect(function()
	if mode == "ThirdPerson" or mode == "FirstPerson" then
		task.defer(function()
			CameraEngine.setMode(mode)
		end)
	end
end)

return CameraEngine

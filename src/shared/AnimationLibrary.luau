--!strict
-- Poses for the boxers, expressed as rotations in torso space.
--
-- Every value is a CFrame rotation applied around a joint pivot. The Poser
-- composes these on top of the rest pose, so a "pose" is a sparse map of
-- joint name -> extra rotation. Angles are radians.
--
-- Conventions (torso-local, fighter facing -Z):
--   * Possible X rotation swings a hanging limb forward (toward -Z)
--   * Positive Z rotation swings a hanging limb toward +X (fighter's right)
--   * Y rotation twists around the spine

export type Pose = { [string]: CFrame }

local AnimationLibrary = {}

local function r(x: number, y: number, z: number): CFrame
	return CFrame.Angles(x, y, z)
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function clamp01(t: number): number
	return if t < 0 then 0 elseif t > 1 then 1 else t
end

local function smooth(t: number): number
	local c = clamp01(t)
	return c * c * (3 - 2 * c)
end

local function easeOut(t: number): number
	local c = clamp01(t)
	return 1 - (1 - c) * (1 - c) * (1 - c)
end

AnimationLibrary.easeOut = easeOut
AnimationLibrary.smooth = smooth

-- Shared fighting stance: lead (left) foot forward, both fists up by the jaw,
-- knees soft, torso bladed. This is the pose every other pose is built on.
local STANCE: Pose = {
	RootJoint = r(0, 0, 0) * CFrame.new(0, -0.12, 0),
	Waist = r(-0.04, -0.34, 0),
	Neck = r(-0.06, 0.24, 0),
	LeftShoulder = r(0.72, 0.28, -0.22),
	LeftElbow = r(2.02, 0, 0),
	LeftWrist = r(-0.18, 0.1, 0.1),
	RightShoulder = r(0.5, -0.2, 0.16),
	RightElbow = r(2.34, 0, 0),
	RightWrist = r(-0.2, -0.1, -0.1),
	LeftHip = r(0.14, 0, -0.06),
	LeftKnee = r(0.3, 0, 0),
	LeftAnkle = r(-0.2, 0, 0),
	RightHip = r(-0.16, 0, 0.1),
	RightKnee = r(0.42, 0, 0),
	RightAnkle = r(-0.16, 0, 0),
}

function AnimationLibrary.stance(): Pose
	local pose: Pose = {}
	for joint, cf in STANCE do
		pose[joint] = cf
	end
	return pose
end

-- Idle life: a small rhythmic bob plus a shoulder roll. Kept subtle so the
-- guard does not detach from the jaw.
function AnimationLibrary.idle(t: number, intensity: number?): Pose
	local k = intensity or 1
	local bob = math.sin(t * 5.2) * 0.035 * k
	local sway = math.sin(t * 2.1) * 0.03 * k
	local breath = math.sin(t * 3.6) * 0.05 * k
	return {
		RootJoint = CFrame.new(sway * 0.4, bob, 0),
		Waist = r(0, sway, 0),
		Neck = r(-bob * 0.6, -sway * 0.5, 0),
		LeftShoulder = r(breath * 0.25, 0, 0),
		RightShoulder = r(breath * 0.2, 0, 0),
		LeftElbow = r(breath * 0.3, 0, 0),
		RightElbow = r(breath * 0.3, 0, 0),
	}
end

-- Tight guard: elbows in, forearms vertical in front of the face.
function AnimationLibrary.guard(): Pose
	return {
		LeftShoulder = r(0.62, 0.34, -0.1),
		LeftElbow = r(0.28, 0, 0),
		RightShoulder = r(0.6, -0.24, 0.08),
		RightElbow = r(0.3, 0, 0),
		Waist = r(-0.1, 0, 0),
		Neck = r(-0.14, 0, 0),
		RootJoint = CFrame.new(0, -0.08, 0),
		LeftKnee = r(0.12, 0, 0),
		RightKnee = r(0.16, 0, 0),
	}
end

type Curve = { windup: number, active: number, recovery: number }

local function punchCurve(phase: number, curve: Curve): number
	local total = curve.windup + curve.active + curve.recovery
	local t = phase * total
	if t < curve.windup then
		-- Short coil backwards.
		return -0.22 * smooth(t / math.max(curve.windup, 0.001))
	end
	t -= curve.windup
	if t < curve.active then
		return lerp(-0.22, 1, easeOut(t / math.max(curve.active, 0.001)))
	end
	t -= curve.active
	return lerp(1, 0, smooth(t / math.max(curve.recovery, 0.001)))
end

local function sideScale(side: "Left" | "Right"): number
	return if side == "Left" then -1 else 1
end

-- Jab: the lead hand, straight out and back. Minimal shoulder turn.
function AnimationLibrary.jab(phase: number): Pose
	local e = punchCurve(phase, { windup = 0.18, active = 0.14, recovery = 0.68 })
	return {
		LeftShoulder = r(0.95 * e, 0.35 * e, -0.12 * e),
		LeftElbow = r(-1.78 * e, 0, 0),
		LeftWrist = r(0.16 * e, 0, 0),
		Waist = r(0, 0.16 * math.max(e, 0), 0),
		Neck = r(0, 0.1 * math.max(e, 0), 0),
	}
end

-- Cross: rear hand with a real hip/torso rotation behind it.
function AnimationLibrary.cross(phase: number): Pose
	local e = punchCurve(phase, { windup = 0.2, active = 0.14, recovery = 0.66 })
	return {
		RightShoulder = r(1.12 * e, -0.5 * e, 0.18 * e),
		RightElbow = r(-2.06 * e, 0, 0),
		RightWrist = r(0.2 * e, 0, 0),
		Waist = r(0.04 * e, 0.62 * math.max(e, 0), 0),
		Neck = r(0, -0.3 * math.max(e, 0), 0),
		RootJoint = CFrame.new(0, -0.05 * math.max(e, 0), 0),
		RightHip = r(0.24 * e, 0, 0),
	}
end

-- Hook: elbow stays folded at roughly 90 degrees and the punch travels on a
-- horizontal arc driven by the torso.
function AnimationLibrary.hook(phase: number, side: "Left" | "Right"?): Pose
	local e = punchCurve(phase, { windup = 0.24, active = 0.16, recovery = 0.6 })
	local dir = sideScale(side or "Left")
	local pose: Pose = {
		Waist = r(0, -0.5 * dir * math.max(e, 0), 0),
		Neck = r(0, 0.2 * dir * math.max(e, 0), 0),
		RootJoint = CFrame.new(0.06 * dir * math.max(e, 0), 0, 0),
	}
	if dir < 0 then
		pose.LeftShoulder = r(0.55 * e, 0.8 * e, -0.85 * e)
		pose.LeftElbow = r(-0.85 * e, 0.2 * e, 0)
		pose.LeftWrist = r(0, 0, 0.2 * e)
	else
		pose.RightShoulder = r(0.62 * e, -0.72 * e, 0.9 * e)
		pose.RightElbow = r(-0.9 * e, -0.2 * e, 0)
		pose.RightWrist = r(0, 0, -0.2 * e)
	end
	return pose
end

-- Uppercut: dip, then drive up through the middle with the legs.
function AnimationLibrary.uppercut(phase: number, side: "Left" | "Right"?): Pose
	local e = punchCurve(phase, { windup = 0.3, active = 0.14, recovery = 0.56 })
	local dir = sideScale(side or "Right")
	local dip = math.max(0, -e) / 0.22
	local drive = math.max(e, 0)
	local pose: Pose = {
		Waist = r(0.1 * drive, -0.36 * dir * drive, 0),
		Neck = r(-0.24 * drive, 0.14 * dir * drive, 0),
		RootJoint = CFrame.new(0, -0.24 * dip + 0.1 * drive, 0),
		LeftKnee = r(0.28 * dip, 0, 0),
		RightKnee = r(0.32 * dip, 0, 0),
	}
	if dir < 0 then
		pose.LeftShoulder = r(-0.35 * dip + 1.5 * drive, 0.1 * drive, 0)
		pose.LeftElbow = r(0.2 * dip - 1.15 * drive, 0, 0)
	else
		pose.RightShoulder = r(-0.35 * dip + 1.55 * drive, -0.1 * drive, 0)
		pose.RightElbow = r(0.2 * dip - 1.25 * drive, 0, 0)
	end
	return pose
end

-- Blocking: forearms crossed high, shoulders hunched, chin tucked.
function AnimationLibrary.block(): Pose
	return {
		LeftShoulder = r(0.28, 0.6, 0.18),
		LeftElbow = r(0.55, 0, 0),
		LeftWrist = r(-0.2, 0, 0),
		RightShoulder = r(0.24, -0.62, -0.18),
		RightElbow = r(0.6, 0, 0),
		RightWrist = r(-0.2, 0, 0),
		Waist = r(-0.16, 0.1, 0),
		Neck = r(-0.22, 0, 0),
		RootJoint = CFrame.new(0, -0.16, 0),
		LeftKnee = r(0.2, 0, 0),
		RightKnee = r(0.24, 0, 0),
	}
end

-- Dodge: an angled slip off the center line, then back.
function AnimationLibrary.dodge(phase: number, dir: number): Pose
	local out = math.sin(clamp01(phase) * math.pi)
	local lean = 0.5 * out * dir
	return {
		Waist = r(0.1 * out, lean * 0.5, lean),
		Neck = r(-0.1 * out, -lean * 0.4, -lean * 0.4),
		RootJoint = CFrame.new(0.35 * lean, -0.32 * out, 0.18 * out),
		LeftHip = r(0, 0, -0.2 * out * dir),
		RightHip = r(0, 0, -0.15 * out * dir),
		LeftKnee = r(0.4 * out, 0, 0),
		RightKnee = r(0.45 * out, 0, 0),
		LeftShoulder = r(-0.1 * out, 0, 0),
		RightShoulder = r(-0.12 * out, 0, 0),
	}
end

-- Taking a hit: head snaps, torso folds, guard drops for a beat.
function AnimationLibrary.hit(phase: number, severity: number): Pose
	local out = math.sin(clamp01(phase) * math.pi) * severity
	return {
		Waist = r(-0.45 * out, 0.2 * out, 0.1 * out),
		Neck = r(-0.6 * out, 0, 0.18 * out),
		RootJoint = CFrame.new(0, -0.1 * out, 0.16 * out),
		LeftShoulder = r(-0.4 * out, 0, 0),
		RightShoulder = r(-0.5 * out, 0, 0),
		LeftElbow = r(-0.3 * out, 0, 0),
		RightElbow = r(-0.35 * out, 0, 0),
		LeftKnee = r(0.15 * out, 0, 0),
		RightKnee = r(0.2 * out, 0, 0),
	}
end

-- Knockout: legs give out, body topples backwards over the heels.
function AnimationLibrary.ko(phase: number, dir: number): Pose
	local fall = smooth(phase)
	return {
		RootJoint = CFrame.new(0, -1.55 * fall, 0.6 * fall) * r(-1.42 * fall, 0.2 * fall * dir, 0.1 * fall * dir),
		Waist = r(0.25 * fall, 0, 0),
		Neck = r(-0.3 + 0.4 * fall, 0, 0),
		LeftShoulder = r(0.9 * fall, 0.3 * fall, -0.5 * fall),
		RightShoulder = r(0.85 * fall, -0.3 * fall, 0.5 * fall),
		LeftElbow = r(-0.6 * fall, 0, 0),
		RightElbow = r(-0.55 * fall, 0, 0),
		LeftHip = r(1.1 * fall, 0, -0.1 * fall),
		RightHip = r(1.05 * fall, 0, 0.1 * fall),
		LeftKnee = r(-0.9 * fall, 0, 0),
		RightKnee = r(-0.85 * fall, 0, 0),
	}
end

-- Victory: both gloves to the sky, chest open.
function AnimationLibrary.victory(phase: number): Pose
	local raise = smooth(phase)
	local bounce = math.sin(phase * 9) * 0.06 * raise
	return {
		LeftShoulder = r(-2.5 * raise, 0.35 * raise, -0.3 * raise),
		LeftElbow = r(-0.5 * raise, 0, 0),
		RightShoulder = r(-2.55 * raise, -0.35 * raise, 0.3 * raise),
		RightElbow = r(-0.45 * raise, 0, 0),
		Waist = r(0.12 * raise, 0.05 * raise, 0),
		Neck = r(0.2 * raise, 0, 0),
		RootJoint = CFrame.new(0, -0.1 + bounce, 0),
	}
end

-- Neutral "waiting in the lobby" pose so idle players do not stand in guard.
function AnimationLibrary.relaxed(t: number): Pose
	local breathe = math.sin(t * 1.7) * 0.04
	return {
		RootJoint = CFrame.new(0, breathe * 0.2, 0),
		Waist = r(0, math.sin(t * 0.6) * 0.05, 0),
		Neck = r(0.02, math.sin(t * 0.9) * 0.12, 0),
		LeftShoulder = r(0.04, 0, -0.08 - breathe),
		RightShoulder = r(0.04, 0, 0.08 + breathe),
		LeftElbow = r(0.14, 0, 0),
		RightElbow = r(0.16, 0, 0),
		LeftHip = r(0, 0, -0.04),
		RightHip = r(0, 0, 0.04),
		LeftKnee = r(0.05, 0, 0),
		RightKnee = r(0.06, 0, 0),
	}
end

-- Walk cycle used when a boxer shuffles around the canvas.
function AnimationLibrary.locomotion(t: number, speed: number, strafe: number): Pose
	local k = math.clamp(speed / 15, 0, 1)
	local phase = t * 9
	local swing = math.sin(phase) * 0.5 * k
	local lift = math.abs(math.cos(phase)) * 0.35 * k
	local sway = math.sin(phase) * 0.05 * k
	return {
		LeftHip = r(swing + 0.05, 0, -0.05),
		RightHip = r(-swing + 0.05, 0, 0.05),
		LeftKnee = r(math.max(0, -swing) * 0.9, 0, 0),
		RightKnee = r(math.max(0, swing) * 0.9, 0, 0),
		LeftAnkle = r(-math.max(0, -swing) * 0.5, 0, 0),
		RightAnkle = r(-math.max(0, swing) * 0.5, 0, 0),
		RootJoint = CFrame.new(strafe * 0.05 * k, math.abs(sway) + lift * 0.04, 0),
		Waist = r(0, -swing * 0.18, sway),
		Neck = r(0, swing * 0.12, 0),
		LeftShoulder = r(-swing * 0.12, 0, 0),
		RightShoulder = r(swing * 0.12, 0, 0),
	}
end

return AnimationLibrary

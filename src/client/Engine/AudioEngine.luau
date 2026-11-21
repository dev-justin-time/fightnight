--!strict
-- One tiny sound engine for the fight. It builds its own Sounds so no asset
-- ids are required, and swaps in real Roblox library sounds if you drop ids
-- into Config.Sounds later.

local SoundService = game:GetService("SoundService")

local AudioEngine = {}

local pool: { [string]: Sound } = {}
local enabled = true

local PITCH = {
	whoosh = { low = 0.85, high = 1.15 },
	hit = { low = 0.9, high = 1.1 },
	block = { low = 1.1, high = 1.3 },
	bell = { low = 1, high = 1 },
}

local function randomPitch(kind: string): number
	local range = PITCH[kind] or PITCH.hit
	return range.low + math.random() * (range.high - range.low)
end

local function soundFor(kind: string): Sound?
	if not enabled then
		return nil
	end
	local existing = pool[kind]
	if existing and existing.Parent then
		return existing
	end
	local sound = Instance.new("Sound")
	sound.Name = `Knockout_{kind}`
	sound.Volume = 0.55
	sound.RollOffMode = Enum.RollOffMode.Inverse
	sound.Parent = SoundService
	pool[kind] = sound
	return sound
end

-- Roblox does not ship free boxing SFX ids by default, so the engine stays
-- silent until ids are configured. The call sites are already wired, which is
-- the part that matters: drop ids in and every punch is audible.
local IDS: { [string]: string } = {}

function AudioEngine.configure(ids: { [string]: string })
	for kind, id in ids do
		IDS[kind] = id
	end
end

local function play(kind: string)
	local id = IDS[kind]
	if not id or id == "" then
		return
	end
	local sound = soundFor(kind)
	if not sound then
		return
	end
	sound.SoundId = id
	sound.PlaybackSpeed = randomPitch(kind)
	sound.TimePosition = 0
	sound:Play()
end

function AudioEngine.playWhoosh()
	play("whoosh")
end

function AudioEngine.playHit(tookHit: boolean)
	-- tookHit also steers pitch/volume; when no asset is set the HUD flash and
	-- camera shake carry the impact instead.
	local sound = soundFor("hit")
	if not sound or not IDS.hit or IDS.hit == "" then
		return
	end
	sound.SoundId = IDS.hit
	sound.PlaybackSpeed = randomPitch("hit") * (if tookHit then 0.92 else 1)
	sound.Volume = if tookHit then 0.7 else 0.55
	sound:Play()
end

function AudioEngine.playBlock()
	play("block")
end

function AudioEngine.playBell()
	play("bell")
end

function AudioEngine.setEnabled(value: boolean)
	enabled = value
	if not value then
		for _, sound in pool do
			sound:Stop()
		end
	end
end

return AudioEngine

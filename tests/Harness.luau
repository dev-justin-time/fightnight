--!nonstrict
-- Headless harness for the project's Luau modules.
--
-- Lune cannot load a Roblox tree directly, so this file does the minimum needed
-- to run the pure modules outside Studio:
--
--   * `require(script.Parent.X)` is rewritten to a relative require, resolved
--     against the requiring file's folder
--   * CFrame / Vector3 / Color3 come from @lune/roblox, so the real pose math
--     runs unchanged
--   * `game:GetService(...)` returns a stub that exposes just enough
--
-- Only the pure modules (Config, CombatCore, AIBrain, Poser,
-- AnimationLibrary) are intended to run here. Modules that touch Instances or
-- RemoteEvents are not loaded.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local Harness = {}

local cache: { [string]: any } = {}

local function normalize(path: string): string
	local parts = {}
	for segment in string.gmatch(path, "[^/]+") do
		if segment == ".." then
			table.remove(parts)
		elseif segment ~= "." then
			table.insert(parts, segment)
		end
	end
	return table.concat(parts, "/")
end

local function dirOf(path: string): string
	local slash = string.find(path, "/[^/]*$")
	if not slash then
		return ""
	end
	return string.sub(path, 1, slash - 1)
end

local function modulePath(id: string): string?
	for _, candidate in { `{id}.luau`, `{id}/init.luau` } do
		if fs.isFile(candidate) then
			return candidate
		end
	end
	return nil
end

-- Rewrite Roblox-style requires into relative ones the harness can resolve.
local function rewriteRequires(source: string): string
	local rewritten = string.gsub(source, "require%s*%(%s*script%.Parent%.([%w_]+)%s*%)", 'require("./%1")')
	rewritten = string.gsub(rewritten, "require%s*%(%s*script%.Parent%.Parent%.Scripts%.([%w_]+)%s*%)", 'require("../%1")')
	return rewritten
end

local gameStub = {
	GetService = function(_self: any, _name: string): any
		return {}
	end,
	WaitForChild = function(_self: any, _name: string): any
		return {}
	end,
}

local function load(id: string): any
	local normalized = normalize(id)
	local cached = cache[normalized]
	if cached ~= nil then
		return cached
	end

	local path = modulePath(normalized)
	if not path then
		error(`module not found: {normalized}`, 3)
	end

	local dir = dirOf(normalized)
	local function relativeRequire(request: string): any
		if string.sub(request, 1, 2) ~= "./" and string.sub(request, 1, 3) ~= "../" then
			error(`only relative requires are supported here (got {request})`, 2)
		end
		return load(normalize(`{dir}/{request}`))
	end

	local source = rewriteRequires(fs.readFile(path))
	local environment: { [string]: any } = {
		require = relativeRequire,
		game = gameStub,
		CFrame = roblox.CFrame,
		Vector3 = roblox.Vector3,
		Color3 = roblox.Color3,
		Enum = roblox.Enum,
		script = { Parent = {} },
	}

	local chunk = luau.load(source, {
		debugName = path,
		environment = environment,
		injectGlobals = true,
	})

	cache[normalized] = false
	local result = chunk()
	cache[normalized] = result
	return result
end

function Harness.require(path: string): any
	return load(path)
end

return Harness

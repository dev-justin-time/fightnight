--!strict
local VFXEngine = {}
local pools: {[string]: {Instance}} = {}

local function getFromPool(template: Instance): Instance
	local name = template.Name
	if not pools[name] then
		pools[name] = {}
	end

	local pool = pools[name]
	local recycled: Instance? = table.remove(pool)

	if recycled then
		return recycled
	end

	return template:Clone()
end

local function returnToPool(templateName: string, instance: Instance)
	if not pools[templateName] then
		pools[templateName] = {}
	end
	
	instance.Parent = nil
	table.insert(pools[templateName], instance)
end

function VFXEngine.playVFX(vfxTemplate: Model, cframe: CFrame, duration: number?)
	local instance = getFromPool(vfxTemplate)
	if not instance:IsA("Model") then
		instance:Destroy()
		return
	end
	local vfx: Model = instance
	vfx:PivotTo(cframe)
	vfx.Parent = workspace
	
	-- Play all sounds and particle emitters inside the pooled model
	for _, child in ipairs(vfx:GetDescendants()) do
		if child:IsA("Sound") then
			child:Play()
		elseif child:IsA("ParticleEmitter") then
			local count = child:GetAttribute("EmitCount")
			child:Emit(if type(count) == "number" then count else 10)
		end
	end
	
	-- Return to pool after duration instead of destroying
	task.delay(duration or 3, function()
		if vfx.Parent then
			returnToPool(vfxTemplate.Name, vfx)
		end
	end)
end

function VFXEngine.crossfadeSounds(soundA: Sound, soundB: Sound, duration: number)
	task.spawn(function()
		soundB.Volume = 0
		soundB:Play()
		
		local start = os.clock()
		while os.clock() - start < duration do
			local alpha = (os.clock() - start) / duration
			soundA.Volume = math.clamp(1 - alpha, 0, 1)
			soundB.Volume = math.clamp(alpha, 0, 1)
			task.wait()
		end
		
		soundA:Stop()
		soundA.Volume = 1
	end)
end

return VFXEngine
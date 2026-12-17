-- One clock for all directions. Lift is visual only, in world pixels.
local Float = {}
local transition = .48
local function smooth(x)
    return x*x*(3-2*x)
end

function Float.reset(p)
    p.floatEnabled = false
    p.floatProgress, p.floatPhase, p.floatLift = 0, 0, 0
    p.floatClip, p.floatFrame = nil, nil
end

function Float.update(p, dt)
    local enabled = p.floatEnabled
    local t = p.floatProgress
    if not enabled and t == 0 then return end
    -- Retrace partial starts on a second tap. Turning never resets the clock.
    t = math.min(1, math.max(0, t + (enabled and dt or -dt)/transition))
    if t < 1e-7 then return Float.reset(p) end
    if t > 1-1e-7 then t = 1 end
    if t == 1 and p.floatProgress == 1 then
        p.floatPhase = (p.floatPhase + dt) % 1
    end
    p.floatProgress = t
    local bob = math.sin(2*math.pi*p.floatPhase)
    p.floatLift = p.spriteScale * (30 + 3*bob) * smooth(math.max(0,(t-.15)/.85))
    if t == 1 then
        p.floatClip, p.floatFrame = "glide", 1 + math.floor(p.floatPhase*8)
    else
        local i = math.min(7, math.floor(t*8))
        p.floatClip = enabled and "rise" or "land"
        p.floatFrame = enabled and i+1 or 8-i
    end
end
return Float

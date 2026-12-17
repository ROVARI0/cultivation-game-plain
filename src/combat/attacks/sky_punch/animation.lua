local C = require("src.combat.attacks.sky_punch.config")
local A = {frames=require("src.sky_punch_frames")}
A.launch=C.anticipation
A.charge=A.launch+C.takeoff
A.dive=A.charge+C.charge
A.hit=A.dive+C.dive
A.recover=A.hit+C.impact
A.finish=A.recover+C.recovery
local function segment(first,count,t,d)
    return first+math.min(count-1,math.floor(t/d*count+1e-7))
end
function A.index(t)
    if t<A.launch then return segment(1,6,t,C.anticipation) end
    if t<A.charge then return segment(7,18,t-A.launch,C.takeoff) end
    if t<A.dive then return segment(25,21,t-A.charge,C.charge) end
    if t<A.hit then return segment(46,7,t-A.dive,C.dive) end
    if t<A.hit+C.hitStop then return 54 end
    if t<A.recover then return segment(54,16,t-A.hit-C.hitStop,C.impact-C.hitStop) end
    return segment(70,21,t-A.recover,C.recovery)
end

-- Select once per cast. The visual direction never changes the world target.
function A.direction(dx,dy,previous)
    if math.abs(dx)<.001 then
        if dy>=-.001 then return "south","down" end
        dx=(previous and previous:find("left")) and -1 or 1
    elseif dy>math.abs(dx) then
        return "south","down"
    end
    if dx<0 then return "west","left" end
    return "east","right"
end

A.idle=A.finish-.045
function A.pose(a)
    local t=a.time
    if t<A.launch then return t<C.anticipation*.38 and 0 or 1 end
    if t<A.charge then
        local u=(t-A.launch)/C.takeoff
        return u<.22 and 2 or u<.60 and 3 or 4
    end
    if t<A.dive then return t<A.charge+C.charge*.5 and 4 or 5 end
    if t<A.hit then
        local u=(t-A.dive)/C.dive
        return u<.36 and 5 or u<.82 and 6 or 7
    end
    -- Recover through the low guard without replaying the airborne poses.
    if t<A.hit+C.impact*.74 then return 8 end
    if t<A.recover then return 7 end
    local u=(t-A.recover)/C.recovery
    return u<.32 and 2 or u<.67 and 1 or 0
end
return A

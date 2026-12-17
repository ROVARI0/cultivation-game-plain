local Projection=require("src.world.projection")
local function clamp(t) return math.max(0,math.min(1,t)) end
local function ease(t) t=clamp(t) return t*t*(3-2*t) end
local M={}
function M.advance(a,p,chunks,dt,C,A,camera)
    local t,b=a.time,a.target
    local u=clamp((t-A.dive)/C.dive)
    local d=t>=A.hit and 1 or u*u*(1.38-.38*u)
    local lift=1-(1-clamp((t-A.launch)/C.takeoff))^2
    local function mix(x,y) return d==1 and y or x+(y-x)*d end
    p.gridX,p.gridY=mix(a.gx,b.gx),mix(a.gy,b.gy)
    local ground=chunks:get(math.floor(p.gridX+.5),math.floor(p.gridY+.5))
    p.elevation=ground and ground.height or mix(a.z,b.z)
    p.x,p.y=Projection.toWorld(p.gridX,p.gridY,p.elevation)
    -- The body follows one continuous curve over stepped ground.
    local height=lift*(1-d)*a.height
    local settle=(a.initialLift or 0)*(1-ease(t/C.anticipation))
    a.bodyY=mix(a.y,b.y)-height-settle
    p.punchClearance=math.max(0,p.y-a.bodyY)
    a.progress=d
    local contact=not a.landed and t>=A.hit
    if contact then
        p.tileX,p.tileY=b.tx,b.ty
        p.gridX,p.gridY,p.x,p.y,p.elevation=b.gx,b.gy,b.x,b.y,b.z
        a.landed=true
    end
    -- Keep the targeted world point beneath the original mouse click.
    -- Ease back to the player during recovery, finishing at rest.
    a.camX,a.camY=a.camX or camera.x,a.camY or camera.y
    local start=A.hit+C.hitStop
    local follow=ease((t-start)/(A.finish-start))
    camera.x=a.camX+(b.x-a.camX)*follow
    camera.y=a.camY+(b.y-a.camY)*follow
    camera.velocityX,camera.velocityY=0,0
    camera.offsetX,camera.offsetY=0,0
    camera.offsetVelocityX,camera.offsetVelocityY=0,0
    return contact
end
return M
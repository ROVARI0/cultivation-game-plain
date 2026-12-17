local Target=require("src.combat.targeting")
local Flight=require("src.combat.trajectory")
local C=require("src.combat.attacks.sky_punch.config")
local A=require("src.combat.attacks.sky_punch.animation")
local Draw=require("src.render.sky_punch")
local M={}
function M.reset(p)
    M.active=nil
    p.punchClearance=nil
end
function M.start(p,chunks,camera,x,y)
    if M.active or p.step then return end
    local wx,wy=camera:screenToWorld(x,y)
    local b=Target.find(chunks,wx,wy,C.searchRadius,p)
    if not b then return false end
    local direction,facing=A.direction(b.x-p.x,b.y-p.y,p.facing)
    -- Preserve the viewport that supplied the pointer coordinates.
    local headroom=(love.graphics.getHeight()/2-24)/camera.zoom+p.y-camera.y
    local height=math.max(48,math.min(headroom-78,math.max(C.height,p.y-b.y+48)))
    local lift = p.floatLift or 0
    require("src.levitation").reset(p)
    p.stopWalk()
    p.landingTime=0
    p.idleTime=0
    p.facing=facing
    M.active={x=p.x,y=p.y,z=p.elevation,gx=p.gridX,gy=p.gridY,
        target=b,sign=direction=="west" and 1 or -1,direction=direction,time=0,initialLift=lift,bodyY=p.y-lift,progress=0,
        height=height,camX=camera.x,camY=camera.y}
    return true
end
function M.update(dt,p,chunks,camera,renderer)
    local a=M.active
    a.time=a.time+dt
    if math.abs(a.time-A.hit)<1e-8 then a.time=A.hit end
    -- Start the live idle clip on its neutral first frame.
    if a.time<A.idle then p.idleTime=0 end
    if Flight.advance(a,p,chunks,dt,C,A,camera) then
        renderer:pressLandingTile(p.tileX,p.tileY)
    end
    if a.time>=A.finish-1e-8 then M.reset(p) end
end
function M.shake()
    local t=M.active and M.active.time-A.hit or -1
    if t<=1e-8 or t>=C.shakeDuration then return 0,0 end
    local s=C.shake*(1-t/C.shakeDuration)^2
    return s*math.sin(160*t),s*math.cos(126*t)
end
M.draw=Draw.draw
M.load=Draw.load
return M
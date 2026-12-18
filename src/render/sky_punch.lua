local C=require("src.combat.attacks.sky_punch.config")
local A=require("src.combat.attacks.sky_punch.animation")
local g=love.graphics
local R={}
-- Four corner ticks mark the actual landing point, including safe fallback.
local function markTarget(a)
    local x,y=a.target.x,a.target.y
    local r=12+3*math.cos(a.time*10)
    g.push("all")
    g.setBlendMode("alpha")
    g.translate(x,y)
    g.scale(1,.60)
    for pass=1,2 do
        if pass==1 then
            g.setColor(.02,.12,.23,.86)
            g.setLineWidth(5)
        else
            g.setColor(.54,.98,1,.98)
            g.setLineWidth(2.2)
        end
        for i=1,4 do
            g.line(r-5,-5,r,0,r-5,5)
            g.rotate(math.pi*.5)
        end
    end
    g.pop()
end
local textures,sets,quads={},{},{}
local hands=require("src.combat.attacks.sky_punch.hands")
local function load(path)
    if not textures[path] then
        local im=g.newImage("assets/attack/sky_punch/"..path)
        if path:match("^motion/") then im:setFilter("linear","linear") else im:setFilter("nearest","nearest") end
        textures[path]=im
    end
    return textures[path]
end
function R.load()
    for _,name in ipairs({"south","east","west"}) do
        sets[name]=load("motion/"..name..".png")
    end
    for i=0,8 do
        quads[i]=g.newQuad(i*256,0,256,256,2304,256)
    end
    for n,frame in ipairs(A.frames) do
        if frame and (n<46 or n>=54) then
            for i=2,3 do if frame[i] then load(frame[i][1]) end end
        end
    end
end
local function effect(layer,x,y,sign)
    if not layer then return end
    g.setBlendMode("alpha","premultiplied")
    g.setColor(1,1,1,1)
    g.draw(textures[layer[1]],x+sign*layer[2],y+layer[3],0,sign,1)
end

-- The tapered trail follows the locked trajectory, including uphill dives.
local function trail(a,x,y)
    local dx,dy=a.target.x-a.x,a.target.y-a.y+a.height
    local length=math.sqrt(dx*dx+dy*dy)
    local span=math.min(105,10+a.progress*length)
    local envelope=math.min(1,a.progress*9,(1-a.progress)*6)
    if envelope<=0 then return end
    g.push()
    g.translate(x,y)
    g.rotate(math.atan2(dy,dx))
    g.translate(-15,0)
    g.setBlendMode("alpha")
    for i=1,3 do
        local r=14-i*2.7
        g.setColor(.03,.48+.11*i,1,.095*i*envelope)
        g.polygon("fill",0,-r,-span,0,0,r)
    end
    g.setLineWidth(1.5)
    g.setColor(.82,1,1,.75*envelope)
    for i=-1,1 do
        g.line(-3,i*7,-span*.74,i*4,-span*(i==0 and 1 or .83),0)
    end
    g.pop()
end

-- Analytic trajectories reuse the same particles without per-frame allocation.
local function debris(a,t)
    if not C.particles or t<0 or t>.51 then return end
    local sand=a.target.material=="sand"
    g.setBlendMode("alpha")
    for i=1,22 do
        local theta=i*2.39996
        local life=.27+(i%7)*.04
        local u=math.min(1,t/life)
        local r=12+u*(52+i%5*18)
        local x=a.target.x+r*math.cos(theta)
        local y=a.target.y+r*.36*math.sin(theta)-u*(1-u)*(56+16*(i%6))
        local size=(1-u)*(2+i%4)
        if i%3==0 then g.setColor(.74,1,1,1-u)
        elseif sand then g.setColor(.79,.43,.14,1-u)
        else g.setColor(.36,.41,.13,1-u) end
        g.polygon("fill",x-size,y,x,y-size*.8,x+size,y,x,y+size*.55)
    end
end
function R.draw(a,p,camera,renderer)
    local t=a.time
    local n=A.index(t)
    local f=A.frames[n]
    if t>=A.idle then return renderer:drawPlayer(p,camera) end
    local k=A.pose(a)
    local side=a.direction
    local sheet=sets[side]
    local dive=t>=A.dive and t<A.hit
    local x,y=p.x,p.y
    local base=a.bodyY
    if t>=A.hit then base=y+(renderer.playerSquash or 0) end
    -- Use the same joint and rotation for the impact glint and fist.
    local point=hands[side][k+1]
    local transform=p.attackTransform(base)
    local sx,sy=transform:transformPoint(point[1],point[2])
    local fxX,fxY=x,y
    if t>=A.launch and t<A.dive then
        local blend=math.max(0,math.min(1,(t-A.launch)/C.takeoff))
        fxX=x+blend*(sx-x+4*a.sign)
        fxY=y+blend*(sy-y+226)
    end
    g.push("all")
    g.setShader()
    if C.flash and t>=A.hit and t<A.hit+.075 then
        g.setBlendMode("alpha")
        g.setColor(.8,.97,1,.38*(1-(t-A.hit)/.075))
        g.rectangle("fill",0,0,g.getDimensions())
    end
    camera:attach()
    if t<A.hit then markTarget(a) end
    if dive then trail(a,x,base-31)
    elseif f then effect(f[2],fxX,fxY,a.sign) end
    g.setBlendMode("alpha")
    g.setColor(1,1,1,1)
    p.drawAttackPose(sheet,quads[k],transform)
    if f and not dive then effect(f[3],fxX,fxY,a.sign) end
    if C.glow and (dive or (n>=33 and n<=45)) then
        g.setBlendMode("add")
        for i=1,8 do
            g.setColor(.02,.36,.65,.14)
            g.circle("fill",sx,sy,i*2.4)
        end
        g.setColor(.7,1,1,.95)
        g.circle("fill",sx,sy,3.4)
    end
    debris(a,t-A.hit-C.hitStop)
    camera:detach()
    g.pop()
end
return R

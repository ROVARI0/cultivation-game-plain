-- A shared flexible strip and four analytic particle paths per visible bloom.
-- No persistent emitters: loading a chunk midway through a cycle is seamless.
local Bloom = {}
Bloom.__index = Bloom
local g = love.graphics
local sin, pi = math.sin, math.pi
local amplitude, period = 2.5, 3.5
local perFlower, limit = 4, 64
local segments = 10

function Bloom.new(texture, sprite)
    if not texture then return end
    local w,h = texture:getDimensions()
    local mesh = g.newMesh((segments+1)*2, "strip", "stream")
    mesh:setTexture(texture)
    return setmetatable({mesh=mesh, width=w, height=h,
        ox=sprite.originX+1, oy=sprite.originY+1}, Bloom)
end

-- World canvas uses a translation at native scale. Include the rising motes.
function Bloom:beginFrame(time)
    local canvas = g.getCanvas()
    local w,h
    if canvas then w,h=canvas:getDimensions() else w,h=g.getDimensions() end
    self.left,self.top = g.inverseTransformPoint(0,0)
    self.right,self.bottom = g.inverseTransformPoint(w,h)
    self.time,self.remaining = time,limit
end

function Bloom:prepare(c)
    local x,y = c.bloomX,c.bloomY
    c.bloomVisible = x+self.width+8 >= self.left and x-8 <= self.right
        and y+self.height >= self.top and y-40 <= self.bottom
    if not c.bloomVisible then return false end
    local a = self.time*2*pi/period + c.bloomPhase
    c.bend = amplitude*(0.86*sin(a)+0.14*sin(2*a+c.bloomPhase))
    c.motes = math.min(perFlower,self.remaining)
    self.remaining = self.remaining-c.motes
    return true
end

local function flex(v)
    local u = math.max(0, 1-v/0.90)
    return u*u
end

-- Draw the exact same pose and particles in the player occlusion pass.
function Bloom:draw(c)
    if not c.bloomVisible then return end
    local w,h,mesh = self.width,self.height,self.mesh
    for row=0,segments do
        local v = row/segments
        local shift = c.bend*flex(v)
        mesh:setVertex(2*row+1,shift,v*h,0,v,1,1,1,1)
        mesh:setVertex(2*row+2,w+shift,v*h,1,v,1,1,1,1)
    end
    g.setBlendMode("alpha","premultiplied")
    g.draw(mesh,c.bloomX,c.bloomY)
    g.setBlendMode("alpha","alphamultiply")

    for i=0,c.motes-1 do
        local phase = c.bloomPhase + i*2.4
        local age = (self.time/1.75 + c.bloomPhase/(2*pi) + i/perFlower)%1
        local pink = i==3
        local u,v = 0.24,0.68
        if pink then u,v=0.35,0.17
        elseif i==1 then u,v=0.77,0.53 end
        local drift = 4.5*(sin(phase+age*3.5)-sin(phase)) * (0.45+0.55*age)
        local x = c.bloomX + w*u + c.bend*flex(v) + drift
        local y = c.bloomY + h*v - age*(29+5*sin(phase))
        local alpha = sin(pi*age)^0.65 * (0.78+0.17*sin(phase+age*13))
        local radius = 1.55-0.65*age
        if pink then g.setColor(1,0.38,0.68,alpha*0.26)
        else g.setColor(0.12,0.95,1,alpha*0.30) end
        g.circle("fill",x,y,radius+1,8)
        if pink then g.setColor(1,0.73,0.88,alpha)
        else g.setColor(0.71,1,1,alpha) end
        g.circle("fill",x,y,radius,8)
    end
    g.setColor(1,1,1,1)
end

return Bloom
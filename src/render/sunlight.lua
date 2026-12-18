-- World-space silhouettes. Canopies share one max-coverage layer so that
-- overlapping trees stay emerald and never accumulate into black patches.
local g=love.graphics
local Sun={}
Sun.__index=Sun
local silhouette=[[
    vec4 effect(vec4 tint, Image tex, vec2 uv, vec2 pixel) {
        return vec4(Texel(tex,uv).a*.94);
    }
]]
local shade=[[
    vec4 effect(vec4 tint, Image layer, vec2 uv, vec2 px) {
        float k=Texel(layer,uv).r;
        return vec4(.094,.44,.3,k);
    }
]]
function Sun.new()
    local masks={}
    for _,name in ipairs({"pine","gold","green","red"}) do
        masks[name]=g.newImage("assets/terrains/shadows/"..name.."-canopy.png")
        masks[name]:setFilter("nearest","nearest")
    end
    return setmetatable({masks=masks,
        silhouette=g.newShader(silhouette),shade=g.newShader(shade)},Sun)
end

function Sun:draw(renderer)
    local w,h=g.getCanvas():getDimensions()
    if not self.layer or self.layer:getWidth()~=w or self.layer:getHeight()~=h then
        self.layer=g.newCanvas(w,h,{dpiscale=1})
    end
    local l,t=g.inverseTransformPoint(0,0)
    g.push("all")
    g.setCanvas(self.layer)
    g.clear(0,0,0,0)
    g.setBlendMode("lighten","premultiplied")
    g.setShader()
    for _,c in ipairs(renderer.trees) do
        local x,y=c.sx,c.sy
        if x>l-100 and x<l+w+190 and y>t-110 and y<t+h+80 then
            
            g.draw(self.masks[c.tile.tree],x-34,y+20,0,3,3,38,21)
        end
    end
    g.setShader(self.silhouette)
    for _,c in ipairs(renderer.details) do
        local d=c.tile.detail
        local x,y=c.sx+d.dx,c.sy+d.dy
        if x>l-80 and x<l+w+150 and y>t-90 and y<t+h+60 then
            local s=renderer.sprites["detail/"..d.key]
            local lift=c.hoverLift or 0
            if s.shadowAngle then
                g.draw(renderer.atlas,s.quad,x-10,y+5,0,.97,.78,s.originX,s.originY)
            else
                -- Shear the local height axis toward screen lower left.
                g.draw(renderer.atlas,s.quad,x-lift,y+.43*lift,0,.78,-.43,s.originX,s.originY,1.26,-.72)
            end
        end
    end
    g.pop()
    g.push("all")
    g.origin()
    g.setShader(self.shade)
    g.draw(self.layer)
    g.pop()
end
return Sun

local Projection = require("src.world.projection")
local Terrain = require("src.world.terrain")
local Config = require("src.world.config")
local Target = {}

local function resolve(chunks,x,y,tile,wx,wy)
    if not Terrain.walkable(tile) then return end
    local gx,gy = Projection.toTile(wx,wy,tile.height)
    local function limit(d) return math.max(-.499,math.min(.499,d)) end
    gx,gy = Terrain.jumpLanding(chunks,x,y,limit(gx-x),limit(gy-y),tile.height)
    local px,py = Projection.toWorld(gx,gy,tile.height)
    local sx,sy = Terrain.pick(chunks,px,py)
    if sx~=x or sy~=y then return end
    return {tx=x,ty=y,gx=gx,gy=gy,z=tile.height,x=px,y=py,material=tile.material}
end

-- A safe edge offset may shorten the move, but must not reverse it.
local function aligned(p,origin,dx,dy,len)
    if not p then return false end
    if not origin or len < .001 then return true end
    local x,y=p.x-origin.x,p.y-origin.y
    local forward=(x*dx+y*dy)/len
    local lateral=math.abs(x*dy-y*dx)/len
    return forward>0 and forward<=len+.001 and lateral < .001
end

function Target.find(chunks,wx,wy,radius,origin)
    local dx,dy=0,0
    if origin then dx,dy=wx-origin.x,wy-origin.y end
    local len=math.sqrt(dx*dx+dy*dy)
    local x,y,tile = Terrain.pick(chunks,wx,wy)
    local direct = resolve(chunks,x,y,tile,wx,wy)
    if aligned(direct,origin,dx,dy,len) then return direct end
    if origin then
        -- Search back along the actual click ray. Never hop past a blocker
        -- or select a sideways tile simply because its center is closer.
        -- Refuse a negligible fallback for a distant click.
        local minTravel=math.min(24,len*.35)
        local limit=math.min(radius*Config.tileHeight,len-minTravel)
        for distance=2,limit,2 do
            local px,py=wx-dx*distance/len,wy-dy*distance/len
            local u,v,t=Terrain.pick(chunks,px,py)
            local candidate=resolve(chunks,u,v,t,px,py)
            if aligned(candidate,origin,dx,dy,len)
                and (candidate.x-origin.x)*dx+(candidate.y-origin.y)*dy>=len*minTravel
                and (candidate.x-origin.x)*dx+(candidate.y-origin.y)*dy<=len*len then
                return candidate
            end
        end
        return nil
    end
    -- On a vertical face there may be no top diamond under the pointer.
    -- Search projections at all possible heights, ranking in screen space.
    local best,score = nil, (radius*Config.tileHeight)^2
    local seen = {}
    for h=0,Config.maxElevation do
        local cx,cy = Projection.toTile(wx,wy,h)
        cx,cy=math.floor(cx+.5),math.floor(cy+.5)
        for u=cx-radius,cx+radius do
            for v=cy-radius,cy+radius do
                local t=chunks:get(u,v)
                if t and t.height==h and not seen[t] then
                    seen[t]=true
                    local p=resolve(chunks,u,v,t,wx,wy)
                    if p then
                        local d=(p.x-wx)^2+(p.y-wy)^2
                        if d<score then best,score=p,d end
                    end
                end
            end
        end
    end
    return best
end
return Target
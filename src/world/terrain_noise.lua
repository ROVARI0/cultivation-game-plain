-- Seeded two-dimensional gradient Perlin. Permutation and feature points
-- never consume the game's random stream.
local Config = require("src.world.config")
local floor, abs, max, min = math.floor, math.abs, math.max, math.min
local simplex = love.math.noise
local r = math.sqrt(0.5)
local gx,gy = {1,r,0,-r,-1,-r,0,r},{0,r,1,r,0,-r,-1,-r}
local function fade(t) return t*t*t*(t*(t*6-15)+10) end
local function mix(a,b,t) return a+(b-a)*t end

return function(seed)
    local perm = {}
    local state = seed%2147483646+1
    for i=0,255 do perm[i]=i end
    for i=255,1,-1 do
        state = state*48271%2147483647
        local j=state%(i+1)
        perm[i],perm[j]=perm[j],perm[i]
    end
    for i=0,255 do perm[i+256]=perm[i] end
    local function dot(index,x,y)
        local g=perm[index]%8+1
        return gx[g]*x+gy[g]*y
    end
    local function perlin(x,y)
        local i,j=floor(x),floor(y)
        local u,v=x-i,y-j
        local a,b=perm[i%256]+j%256,perm[i%256+1]+j%256
        local s=fade(u)
        return mix(mix(dot(a,u,v),dot(b,u-1,v),s),
                   mix(dot(a+1,u,v-1),dot(b+1,u-1,v-1),s),fade(v))
    end
    -- Distance to the nearest jittered Voronoi site. Only the smooth
    -- distance modulates relief, never a hard cell boundary.
    local function region(x,y)
        local best=2
        for j=floor(y)-1,floor(y)+1 do
            for i=floor(x)-1,floor(x)+1 do
                local k=perm[i%256]+j%256
                local dx=x-i-0.2-perm[k]/425
                local dy=y-j-0.2-perm[(k+73)%256]/425
                best=min(best,dx*dx+dy*dy)
            end
        end
        return 0.32-best
    end
    return function(p,q)
        local x,y=p*0.55,q*0.55
        local base=0.50*perlin(x,y)+0.30*perlin(x*2+13,y*2-37)
                  +0.15*perlin(x*4-17,y*4+9)+0.05*perlin(x*8+5,y*8+83)
        local hills=simplex(p*3.65-14,q*3.65+27)
        local zone=simplex(p*1.28+19,q*1.28-125)
        local ridge=1-abs(2*simplex(p*2.65+82,q*2.65-91)-1)
        local mass=base*0.85+(hills-0.5)*0.55+Config.regionStrength*region(p*2,q*2)
        mass=mass+Config.ridgeStrength*(ridge-0.5)*zone
        return min(Config.maxElevation,1+floor(max(0,mass+0.128)*max(0,zone-0.16)*29))
    end
end
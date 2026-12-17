-- Sample in world coordinates. Two slow displacements bend biome boundaries
-- independently of the hills, including across negative chunk coordinates.
local noise, abs, max = love.math.noise, math.abs, math.max
return function(seed)
    local sx = (seed % 32749) * 0.173
    local sy = (math.floor(seed / 32749) % 65521) * 0.147
    return function(x,y)
        local a,b = sx+x/49,sy+y/49
        local u = x + 12*(noise(a,b)-0.5)+2*(noise(a*2,b*2)-0.5)
        local v = y + 12*(noise(a+67,b-29)-0.5)+2*(noise(a*2+23,b*2-9)-0.5)
        local p,q = sx+u/88,sy+v/88
        local dry = noise(p+18,q-45)*0.75 + noise(p*2.4,q*2.4)*0.25
        local wet = noise(p*1.6-101,q*1.6+47)
        local river = abs(noise(p+37,q+82)-0.5)
        local pond = ((x-32)/8)^2+((y-14)/5)^2
        local home = max(abs(x-16)-17,abs(y-25)-9)
        local lake = (wet<0.125 or (river<0.019 and wet<0.44)) and home>4
        if lake or pond<1 then return 0,p,q end
        if home>4 and dry>0.585 then return 2,p,q end
        if pond<1.34 or (home>4 and wet<0.16) then return 3,p,q end
        return 1,p,q
    end
end
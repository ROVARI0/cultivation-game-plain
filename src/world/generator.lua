local bit = require("bit")

local Generator = {}

local function hash(seed, x, y, salt)
    local value = (seed + x * 73856093 + y * 19349663 + salt * 83492791) % 2147483647
    value = bit.bxor(value, bit.rshift(value, 16))
    value = (value * 48271) % 2147483647
    value = bit.bxor(value, bit.rshift(value, 13))
    return (value * 69621) % 2147483647
end

local cfg=require("src.world.config")
local views={"front-left","front-center","front-right"}
local function decorate(tile,key,phase)
    if key=="pine" or key=="red" or key=="gold" or key=="green" then
        tile.tree=key
    else
        local d={key=key,dx=0,dy=0}
        if key=="spirit-crystal" then d.hoverPhase=phase end
        if key:match("^stele") then
            d.stele=true
            d.azure=key:match("azure")~=nil
            d.turn=key:match("left") and -1 or key:match("right") and 1 or 0
        end
        tile.detail=d
    end
    return tile
end

-- Author the opening grove in reference pixels. Snap each root to the
-- nearest walk grid cell so that collision, depth and the trunk agree.
local start={}
local function place(key,points)
    for _,v in ipairs(points) do
        local u,w=(v[1]-594)/46.72,(v[2]-336)/23.36
        local x,y=math.floor((w+u)/2+.5),math.floor((w-u)/2+.5)
        local id=x..","..y
        assert(not start[id],id.." duplicate "..key)
        start[id]={key=key,ox=math.floor((u-x+y)*56+.5),oy=math.floor((w-x-y)*28+.5)}
    end
end
place("gold",{{14,75},{863,729}})
place("red",{{66,103},{116,57},{300,174},{494,132},{257,629}})
place("pine",{{161,102},{205,175},{251,78},{306,100},{65,339},{156,426},{255,337},{354,389},{104,509},{1155,738}})
place("green",{{446,75},{568,37},{644,63},{780,36},{580,175},{18,317},{254,383},{305,413},{208,460},{157,487},{19,604},{207,596},{1158,692},{1006,755}})
place("mushroom-log-up-right",{{624,98}})
place("mushrooms",{{431,203},{304,458},{108,603},{258,667}})
place("spirit-bloom",{{679,219}})
place("spirit-crystal",{{817,248},{960,554},{676,605}})
place("stele-moon-front-center-2",{{966,43}})

local function woods(seed,x,y)
    local a=seed%991
    return .73*love.math.noise(a+x*.057,y*.057+81)
        +.27*love.math.noise(y*.147,a+x*.147)
end
-- Local minima cross chunk boundaries without depending on loading order.
local function rare(seed,x,y,salt,radius,odds)
    local rank=hash(seed,x,y,salt)
    if rank%2147483647>2147483647*odds then return false end
    for i=-radius,radius do
        for j=-radius,radius do
            if i*i+j*j<=radius*radius and hash(seed,x+i,y+j,salt)<rank then return false end
        end
    end
    return true
end
function Generator.sample(seed,x,y)
    local t={height=1,material="grass",variant=1}
    local i,j=x-cfg.spawnX,y-cfg.spawnY
    local a=start[i..","..j]
    local phase=hash(seed,x,y,551)/2147483647
    if a then
        t.ox,t.oy=a.ox,a.oy
        return decorate(t,a.key,phase)
    end
    if math.abs(i-j)<=14 and math.abs(i+j)<=18 then return t end
    local strength=woods(seed,x,y)
    local r=hash(seed,x,y,523)%10000
    local species=hash(seed,x,y,557)%100
    if r<math.min(3250,24000*math.max(0,strength-.36)^2) then
        return decorate(t,species<7 and "gold" or species<22 and "red" or species<57 and "pine" or "green",phase)
    end
    local key
    if strength<.5 and (i-j)^2+(i+j+12)^2>400 and rare(seed,x,y,611,17,.002) then
        key="stele-"..(species<50 and "azure-" or "moon-")..views[1+r%3]..(species<50 and "" or "-"..(1+species%3))
    elseif strength>.49 and rare(seed,x,y,623,4,.024) then
        key=species<50 and "mushroom-log-down-right" or "mushroom-log-up-right"
    elseif strength>.43 and rare(seed,x,y,541,2,.044) then
        key="mushrooms"
    elseif strength<.54 and rare(seed,x,y,571,4,.018) then
        key="spirit-crystal"
    elseif strength<.51 and rare(seed,x,y,731,9,.006) then
        key="spirit-bloom"
    end
    if key then return decorate(t,key,phase) end
    return t
end
return Generator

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
        d.solid=key=="oak-stump" or key=="moss-rocks" or key=="moss-pair"
        d.plant=key=="flower-cluster"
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
place("gold",{{157,49},{481,236},{1078,238},{61,574},{976,586}})
place("green",{{45,80},{230,57},{323,119},{473,196},{469,41},{360,54},{1159,102},{979,505},{1181,641},{113,686}})
place("red",{{51,172},{268,105},{414,119},{1023,190},{1045,666},{1218,521}})
place("pine",{{103,96},{329,254},{420,254},{961,121},{1150,209},{54,672},{152,674},{247,700}})
place("mushroom-log-down-right",{{664,86},{907,550}})
place("mushrooms",{{16,230},{464,279},{961,211},{109,565},{963,633}})
place("moss-rocks",{{166,378},{764,600}})
place("moss-pair",{{803,167}})
place("oak-stump",{{293,441}})
place("spirit-crystal",{{569,555}})
place("flower-cluster",{{328,626},{869,278},{599,143},{863,59},{1074,56}})

local function rare(seed,x,y,salt,radius,odds)
    local rank=hash(seed,x,y,salt)
    if rank>2147483647*odds then return false end
    for i=-radius,radius do
        for j=-radius,radius do
            if i*i+j*j<=radius*radius and hash(seed,x+i,y+j,salt)<rank then return false end
        end
    end
    return true
end
local function meadow(t,seed,x,y)
    if rare(seed,x,y,819,3,.013) then
        local key="flower-cluster"
        t.ox=hash(seed,x,y,821)%31-15
        t.oy=hash(seed,x,y,822)%15-7
        decorate(t,key)
    end
    return t
end

local function woods(seed,x,y)
    local a=seed%991
    return .73*love.math.noise(a+x*.057,y*.057+81)
        +.27*love.math.noise(y*.147,a+x*.147)
end
-- Local minima cross chunk boundaries without depending on loading order.
local function sampleBase(seed,x,y)
    -- These 256 diamonds form one seamless 16 by 16 field in map coordinates.
    -- Preserve adjacency across chunks, even at negative coordinates.
    local t={height=1,material="grass",variant=1+(x%16)+16*(y%16)}
    local i,j=x-cfg.spawnX,y-cfg.spawnY
    local a=start[i..","..j]
    local phase=hash(seed,x,y,551)/2147483647
    if a then
        t.ox,t.oy=a.ox,a.oy
        return decorate(t,a.key,phase)
    end
    if math.abs(i-j)<=14 and math.abs(i+j)<=18 then
        return t
    end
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
        -- Thin only existing log sites. Leave other prop positions intact.
        if hash(seed,x,y,947) % 100 < 15 then return t end
        key=species<50 and "mushroom-log-down-right" or "mushroom-log-up-right"
    elseif strength>.43 and rare(seed,x,y,541,2,.044) then
        key="mushrooms"
    elseif strength<.54 and rare(seed,x,y,571,4,.018) then
        key="spirit-crystal"
    end
    if not key and rare(seed,x,y,778,4,.008) then
        key=species<35 and "oak-stump" or species<70 and "moss-rocks" or "moss-pair"
    end
    if key then return decorate(t,key,phase) end
    return meadow(t,seed,x,y)
end

-- Only resolve close pairs. Keep isolated sites and the opening grove intact.
-- Minimum center-to-center distance in grid tiles, separately for each type.
local minSpacing = {mushrooms=3, ["spirit-crystal"]=5}
local function propKey(t)
    return t.detail and t.detail.key
end

function Generator.sample(seed,x,y)
    local t=sampleBase(seed,x,y)
    local key=propKey(t)
    local spacing=minSpacing[key]
    if not spacing or t.ox then return t end

    local radius=spacing-1
    local priority=hash(seed,x,y,1559)
    for dx=-radius,radius do
        for dy=-radius,radius do
            local dist=dx*dx+dy*dy
            if dist>0 and dist<spacing*spacing then
                local neighbor=sampleBase(seed,x+dx,y+dy)
                local other=propKey(neighbor)
                if other==key then
                    local rank=hash(seed,x+dx,y+dy,1559)
                    if neighbor.ox or rank<priority or
                        (rank==priority and (dx<0 or (dx==0 and dy<0))) then
                        t.detail=nil
                        return t
                    end
                end
            end
        end
    end
    return t
end
return Generator
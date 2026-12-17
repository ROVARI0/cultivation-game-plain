local Config=require("src.world.config")
local biomes=require("src.world.biomes")
local makeRelief=require("src.world.terrain_noise")
local cleanup=require("src.world.terrain_cleanup")
local abs,min,max,floor=math.abs,math.min,math.max,math.floor
local size,gap,peak=Config.chunkSize,Config.terrainGap,Config.maxElevation
-- Halo includes the smoothing pass, the entire gap and the maximum
-- influence of a lower neighbor on the final slope.
local pad=2*gap+peak+17
local n=size+2*pad
local relief

-- Two sweeps compute a bounded Chebyshev distance transform. With
-- elevation as input this also cuts walkable stairways into abrupt jumps.
local function relax(a)
    for _,d in ipairs({1,-1}) do
        local lo,hi=2,n-1
        if d<0 then lo,hi=hi,lo end
        for y=lo,hi,d do
            local row=(y-1)*n
            for x=lo,hi,d do
                local i=row+x
                local j=i-d*n
                a[i]=min(a[i],1+min(a[i-d],a[j-1],a[j],a[j+1]))
            end
        end
    end
end
local function build(sample,x0,y0)
    local kind,raw,dist,water,h={},{},{},{},{}
    for y=1,n do
        for x=1,n do
            local i=(y-1)*n+x
            local wx,wy=x0+x-pad-1,y0+y-pad-1
            local k,p,q=sample(wx,wy)
            local z=relief(p,q)
            local home=max(abs(wx-16)-17,abs(wy-25)-9)
            if k==3 or home<=0 then z=1 end
            kind[i],raw[i]=k,z
            water[i]=k==0 and 0 or 100
            dist[i]=100
        end
    end
    -- Seal pinholes, remove slivers in the desert mask, then enforce
    -- shore, slope and spacing constraints before the final opening.
    local mask={}
    for i=1,n*n do mask[i]=kind[i]==2 and 1 or 0 end
    mask=cleanup.open(cleanup.close(mask,n),n)
    for i=1,n*n do
        if kind[i]==2 and mask[i]==0 then kind[i]=1 end
        if kind[i]==1 and mask[i]==1 then kind[i]=2 end
    end
    raw=cleanup.close(raw,n)
    relax(water)
    for y=2,n-1 do
        for x=2,n-1 do
            local i=(y-1)*n+x
            local z=raw[i]
            local a,b,c,d=raw[i-1],raw[i+1],raw[i-n],raw[i+n]
            z=max(min(a,b,c,d),min(z,max(a,b,c,d)))
            if kind[i]==0 then z=0
            elseif kind[i]==3 then z=1
            elseif kind[i]==2 then
                if water[i]<=gap then z=1 end
                if z>1 then dist[i]=0 end
            end
            h[i]=z
        end
    end
    for i=1,n*n do h[i]=h[i] or 1 end
    relax(dist)
    for i=1,n*n do
        if kind[i]==1 and dist[i]<=gap then h[i]=1 end
    end
    relax(h) -- remove unsupported shoreline cells before measuring the base
    cleanup.foundation(h,n)
    relax(h)
    h=cleanup.support(h,n)
    local out={}
    for y=1,size do
        for x=1,size do
            local i=(y+pad-1)*n+x+pad
            local k=kind[i]
            local material=k==0 and "water" or k==1 and "grass" or "sand"
            out[(y-1)*size+x]={material,h[i],dist[i]<=gap and h[i]==1}
        end
    end
    return out
end

-- Return fresh tile tables because decoration mutates its input.
local cache,keys,cursor={}, {},1
local active,sample
return function(seed,x,y,variant)
    if active~=seed then active,sample,relief=seed,biomes(seed),makeRelief(seed) end
    local cx,cy=floor(x/size),floor(y/size)
    local id=seed..":"..cx..":"..cy
    local page=cache[id]
    if not page then
        page=build(sample,cx*size,cy*size)
        if keys[cursor] then cache[keys[cursor]]=nil end
        keys[cursor],cache[id]=id,page
        cursor=cursor%96+1
    end
    local cell=page[(y%size)*size+x%size+1]
    return {material=cell[1],height=cell[2],crossing=cell[3],
        variant=cell[1]=="water" and (variant==1 and 2 or 1) or variant}
end
-- A grayscale min/max filter works on all elevation thresholds at once.
-- Separable passes keep the cost independent of the number of levels.
local function filter(src,n,op)
    local row,out={},{}
    for i=1,n*n do
        row[i]=op(src[i-1] or src[i],src[i],src[i+1] or src[i])
    end
    for i=1,n*n do
        out[i]=op(row[i-n] or row[i],row[i],row[i+n] or row[i])
    end
    return out
end

local M={}
function M.close(a,n)
    return filter(filter(a,n,math.max),n,math.min)
end
function M.open(a,n)
    return filter(filter(a,n,math.min),n,math.max)
end
-- A square plus cardinal expansions gives a stepped, chamfered footprint.
-- Only use values in the interior of the padded sample.
local function cross(a,n,op)
    local b={}
    for i=1,n*n do
        local v=a[i]
        b[i]=op(v,a[i-1] or v,a[i+1] or v,a[i-n] or v,a[i+n] or v)
    end
    return b
end
local function rounded(a,n,r)
    local b=filter(a,n,math.min)
    for _=1,r do b=cross(b,n,math.min) end
    for _=1,r do b=cross(b,n,math.max) end
    return filter(b,n,math.max)
end

-- Keep the original elevations only where a broad hill can fit. Before
-- building upper tiers, allow the slope pass to descend at newly cut edges.
function M.foundation(h,n)
    local base=rounded(h,n,3)
    for i=1,n*n do
        if base[i]<2 and h[i]>1 then h[i]=1 end
    end
end

function M.support(a,n)
    local out=rounded(a,n,1)
    for i=1,n*n do
        if a[i]<=2 then out[i]=a[i] else out[i]=math.max(2,out[i]) end
    end
    return out
end
return M
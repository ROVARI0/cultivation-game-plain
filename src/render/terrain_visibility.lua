local Config = require("src.world.config")
local Visibility = {}

local halfWidth, halfHeight = Config.tileWidth / 2, Config.tileHeight / 2
local rise = Config.elevationStep
local fadeTime, holdTime, restoreTime = 0.12, 0.08, 0.22
local singleOpacity, stackOpacity = 0.22, 0.38

-- A tiny halo is allowed only on the same surface as a confirmed obstruction.
local halo = {}
for y = -68, 4, 8 do
    for x = -22, 22, 11 do halo[#halo + 1] = {x, y} end
end

local function scan(cell, points, x, y, depth, elevation, sample, record)
    local hits = {}
    for i, pt in ipairs(points) do
        for _, face in ipairs(cell.faces) do
            local d, level = sample(cell, face, x + pt[1], y + pt[2])
            if d and d > depth and level > elevation then
                local hit = hits[level]
                if not hit then
                    hit = {cell = cell, level = level, count = 0}
                    hits[level] = hit
                end
                hit.count = hit.count + 1
                if record then hit[hit.count] = i end
                break
            end
        end
    end
    return hits
end

local function mark(active, hit, target)
    local id, level = hit.cell.id, hit.level
    local levels = active[id] or {}
    active[id] = levels
    local state = levels[level] or {progress = 0, opacity = target}
    levels[level] = state
    state.hit, state.wait, state.target = true, holdTime, target
end

local function selectFaces(renderer, p, body, sample, support, bias)
    local depth = p.gridX + p.gridY + bias
    local foot = p.y + (renderer.playerSquash or 0)
    local candidates, direct, layers = {}, {}, {}
    local threshold = math.max(3, math.ceil(#body * 0.05))
    for _, cell in ipairs(renderer.nearby) do
        if not support(cell, p) and cell.z > p.elevation and cell.x + cell.y + 1 > depth
            and math.abs(cell.sx - p.x) <= halfWidth + 26 and cell.sy - halfHeight <= foot + 6
            and cell.sy + halfHeight + cell.z * rise >= foot - 76 then
            candidates[#candidates + 1] = cell
            local hits = scan(cell, body, p.x, foot, depth, p.elevation, sample, true)
            for _, hit in pairs(hits) do
                if hit.count >= threshold then
                    direct[#direct + 1] = hit
                    for j = 1, hit.count do
                        local i = hit[j]
                        layers[i] = (layers[i] or 0) + 1
                    end
                end
            end
        end
    end
    if #direct == 0 then return end

    -- Count shared silhouette samples, not the number of nearby tiles.
    -- Ignore isolated seam pixels. For n layers solve 1-(1-alpha)^n = target.
    for _, hit in ipairs(direct) do
        local histogram, peak = {}, 1
        for j = 1, hit.count do
            local n = layers[hit[j]]
            histogram[n] = (histogram[n] or 0) + 1
            if histogram[n] >= 2 then peak = math.max(peak, n) end
        end
        mark(renderer.active, hit, math.min(singleOpacity, 1 - (1 - stackOpacity)^(1 / peak)))
    end

    for _, cell in ipairs(candidates) do
        local hits = scan(cell, halo, p.x, foot, depth, p.elevation, sample, false)
        for level, hit in pairs(hits) do
            local levels = renderer.active[cell.id]
            if hit.count >= 2 and not (levels and levels[level] and levels[level].hit) then
                for _, other in ipairs(direct) do
                    local distance = math.abs(cell.x-other.cell.x) + math.abs(cell.y-other.cell.y)
                    if distance <= 1 and math.abs(level-other.level) <= 1 then
                        mark(renderer.active, hit, 0.42)
                        break
                    end
                end
            end
        end
    end
end

function Visibility.update(renderer, p, body, dt, sample, support, bias)
    selectFaces(renderer, p, body, sample, support, bias)
    for id, levels in pairs(renderer.active) do
        local cell = renderer.cells[id]
        if not cell or support(cell, p) or cell.z <= p.elevation then
            renderer.active[id] = nil
        else
            for level, state in pairs(levels) do
                if state.hit then
                    state.progress = math.min(1, state.progress + dt / fadeTime)
                    state.hit = false
                    state.opacity = state.opacity + (state.target-state.opacity) * (1-math.exp(-24*dt))
                else
                    local held = math.min(dt, state.wait)
                    state.wait = state.wait - held
                    state.progress = math.max(0, state.progress - (dt-held) / restoreTime)
                end
                local t = state.progress
                state.reveal = t*t*(3-2*t)
                state.alpha = 1 - (1-state.opacity)*state.reveal
                if t == 0 or level <= p.elevation then levels[level] = nil end
            end
            if next(levels) then
                renderer.changes[#renderer.changes + 1] = cell
            else
                renderer.active[id] = nil
            end
        end
    end
end

return Visibility
local Config = require("src.world.config")
local Props = {}

local tileAngle = math.atan(Config.tileHeight / Config.tileWidth)
-- The PNGs already contain most of the tilt. Correct only the difference
-- between their trunk axes and the projected ground directions.
local downKey, upKey = "mushroom-log-down-right", "mushroom-log-up-right"
local logRotation = {
    [downKey] = tileAngle - math.rad(21),
    [upKey] = math.rad(21.5) - tileAngle,
}

-- Scale each sprite to its intended in-world height when building the atlas.
Props.sprites = {
    {key = "spirit-bloom", file = "spirit-bloom-clean", height = 48,
        autoCrop = true, edgeBoost = 0.78, groundOrigin = 0.98},
    {
        key = "mushrooms",
        file = "red-golden-mushrooms",
        x = 8, y = 9, w = 558, h = 470,
        height = 36,
    },
    {
        key = "spirit-crystal",
        file = "red-violet-spirit-crystal",
        downloadFilename = "exec-e608bd44-304c-452b-b7eb-cf6202b32496.png",
        height = 54,
        hover = true,
    },
    {
        key = downKey,
        file = "mushroom-log-down-right",
        height = 58, groundOrigin = 0.81, shadowAngle = tileAngle,
        atlasAngle = logRotation[downKey],
        autoCrop = true, optional = true, edgeBoost = 0.94,
    },
    {
        key = upKey,
        file = "mushroom-log-up-right",
        height = 58, groundOrigin = 0.80, shadowAngle = -tileAngle,
        atlasAngle = logRotation[upKey],
        autoCrop = true, optional = true, edgeBoost = 0.94,
    },
}

local groundChance = 0.10
local spacingRadius = 2

-- Using world coordinates keeps spacing consistent across chunk boundaries.
local function isMushroomCandidate(seed, x, y, hash)
    local rank = hash(seed, x, y, 1301)
    if rank >= groundChance * 2147483647 then return false end
    for ny = y - spacingRadius, y + spacingRadius do
        -- Leave extra space along each axis while allowing staggered groups.
        local reach = math.min(spacingRadius, 4 - math.abs(ny - y))
        for nx = x - reach, x + reach do
            local other = hash(seed, nx, ny, 1301)
            if other < rank or (other == rank and (ny < y or (ny == y and nx < x))) then
                return false
            end
        end
    end
    return true
end

local neighbors = {
    {1, 0}, {0, 1}, {1, 1}, {-1, 0}, {0, -1}, {-1, -1}, {-1, 1}, {1, -1},
}

local function sampleMushrooms(seed, x, y, tile, hash, terrain, tree)
    if tile.height ~= 1 or not isMushroomCandidate(seed, x, y, hash) then return end

    -- Accept a ground-level tree on a neighboring edge or corner.
    -- Reject foreground cliffs that would hide the mushroom sprite.
    local wooded = false
    for _, direction in ipairs(neighbors) do
        local dx, dy = direction[1], direction[2]
        local nx, ny = x + dx, y + dy
        local neighbor = terrain(seed, nx, ny)
        if dx + dy > 0 and neighbor.height > tile.height then return end
        if not wooded and neighbor.height == tile.height and neighbor.material == "grass"
            and tree(seed, nx, ny, neighbor) then
            wooded = true
        end
    end
    if not wooded then return end

    return {
        key = "mushrooms",
        dx = hash(seed, x, y, 1307) % 25 - 12,
        dy = hash(seed, x, y, 1319) % 11 - 5,
    }
end

local function sampleCrystal(seed, x, y, tile, hash, terrain, tree)
    local rank = hash(seed, x, y, 1501)
    local chance = tile.height == 1 and 0.023 or 0.016
    if rank >= chance * 2147483647 then return end

    -- Compare world coordinates so adjacent chunks follow the same spacing.
    for dy = -4, 4 do
        for dx = -4, 4 do
            if dx * dx + dy * dy <= 16 then
                local otherRank = hash(seed, x + dx, y + dy, 1501)
                if otherRank < rank or (otherRank == rank and (dy < 0 or (dy == 0 and dx < 0))) then
                    return
                end
            end
        end
    end

    local levelSides = 0
    for _, direction in ipairs(neighbors) do
        local dx, dy = direction[1], direction[2]
        local nx, ny = x + dx, y + dy
        local neighbor = terrain(seed, nx, ny)
        local cardinal = dx == 0 or dy == 0
        if cardinal and neighbor.material == "water" then return end
        if dx + dy > 0 and neighbor.height > tile.height then return end
        if cardinal and neighbor.height == tile.height and neighbor.material == "grass" then
            if tree(seed, nx, ny, neighbor) then return end
            levelSides = levelSides + 1
        end
    end
    -- Favor broad surfaces and leave narrow ledges clear.
    if levelSides < (tile.height == 1 and 2 or 3) then return end

    return {
        key = "spirit-crystal",
        dx = 0,
        dy = 0,
        hoverPhase = hash(seed, x, y, 1511) / 2147483647,
    }
end

local LOG_RANK_SALT = 1747
local LOG_CHANCE = 0.18
local LOG_SPACING = 6

local function starterRoute(x, y)
    return (x >= 18 and x <= 34 and math.abs(y - 25) <= 2)
        or (math.abs(x - 32) <= 2 and y >= 15 and y <= 25)
end

local LOG_AXES = {
    {key = downKey, dx = 1, dy = 0},
    {key = upKey, dx = 0, dy = 1},
}

local function neighborIndex(dx, dy)
    return (dy + 1) * 3 + (dx + 1) + 1
end

local function logAxisScore(axis, nearby, x, y)
    local dx, dy = axis.dx, axis.dy
    local sideX, sideY = dy, dx
    if nearby[neighborIndex(-dx, -dy)] ~= "open"
        or nearby[neighborIndex(dx, dy)] ~= "open"
        or starterRoute(x - dx, y - dy) or starterRoute(x + dx, y + dy) then
        return
    end

    local front = nearby[neighborIndex(sideX, sideY)]
    local back = nearby[neighborIndex(-sideX, -sideY)]
    -- Leave a side clear and avoid a raised face immediately in front.
    if front == "ledge" or (front ~= "open" and back ~= "open") then return end

    -- Prefer an edge running along the trunk, with open grass on the
    -- clearing side. A tree behind the trunk also keeps the sprite visible.
    local score = front == "open" and 2 or 0
    if back == "tree" then score = score + 4
    elseif back == "ledge" then score = score + 3 end
    if front == "tree" then score = score + 2 end

    for endSign = -1, 1, 2 do
        local behindEnd = nearby[neighborIndex(endSign * dx - sideX, endSign * dy - sideY)]
        if behindEnd == "tree" or (back == "ledge" and behindEnd == "ledge") then
            score = score + 1
        end
    end
    return score
end

local function logSite(seed, x, y, cell, hash, terrain, tree)
    if starterRoute(x, y) or cell.height ~= 1 or cell.material ~= "grass" or cell.tree then
        return
    end

    local nearby, nearTree = {}, false
    local cornerRise = 0
    for _, side in ipairs(neighbors) do
        local dx, dy = side[1], side[2]
        local nx, ny = x + dx, y + dy
        local tile = terrain(seed, nx, ny)
        local kind = "other"
        if dx == 1 and dy == 1 then cornerRise = tile.height - cell.height end
        if tile.height > 1 then
            kind = "ledge"
        elseif tile.height == 1 and tile.material == "grass" then
            if tree(seed, nx, ny, tile) then
                kind, nearTree = "tree", true
            else
                kind = "open"
            end
        end
        nearby[neighborIndex(dx, dy)] = kind
    end
    -- The (1,1) corner projects straight toward the viewer. A two-level
    -- rise leaves no safe room for either sprite on the lower tile.
    if not nearTree or cornerRise > 1 then return end

    local first = logAxisScore(LOG_AXES[1], nearby, x, y)
    local second = logAxisScore(LOG_AXES[2], nearby, x, y)
    if not first and not second then return end
    local key
    if first == second then
        key = LOG_AXES[hash(seed, x, y, 1753) % 2 + 1].key
    else
        key = (first or 0) > (second or 0) and downKey or upKey
    end
    return key, cornerRise == 1
end

local function sampleLog(seed, x, y, tile, hash, terrain, tree)
    if tile.height ~= 1 then return end
    local rank = hash(seed, x, y, LOG_RANK_SALT)
    if rank >= LOG_CHANCE * 2147483647 then return end
    local key, raisedCorner = logSite(seed, x, y, tile, hash, terrain, tree)
    if not key then return end

    -- Compare only lower-ranked eligible sites. Stable across chunk loading
    -- and prevents adjacent trees from each getting a log.
    for dy = -LOG_SPACING, LOG_SPACING do
        for dx = -LOG_SPACING, LOG_SPACING do
            if dx * dx + dy * dy <= LOG_SPACING * LOG_SPACING then
                local nx, ny = x + dx, y + dy
                local other = hash(seed, nx, ny, LOG_RANK_SALT)
                if other < rank or (other == rank and (dy < 0 or (dy == 0 and dx < 0))) then
                    local neighbor = terrain(seed, nx, ny)
                    if neighbor.height == 1 and neighbor.material == "grass" then
                        neighbor.tree = tree(seed, nx, ny, neighbor)
                        if logSite(seed, nx, ny, neighbor, hash, terrain, tree) then return end
                    end
                end
            end
        end
    end
    -- Move the entire footprint (including its shadow) away from the
    -- tip of a raised diamond. Mirror the shift for the opposite axis.
    local dx = raisedCorner and (key == downKey and 12 or -12) or 0
    return {key = key, dx = dx, dy = raisedCorner and -15 or -9}
end

function Props.sample(seed, x, y, tile, hash, terrain, tree)
    if tile.material ~= "grass" or tile.tree then return end
    -- Leave the tutorial ledge and pond approach open.
    if starterRoute(x, y) then return end

    return sampleCrystal(seed, x, y, tile, hash, terrain, tree)
        or sampleLog(seed, x, y, tile, hash, terrain, tree)
        or sampleMushrooms(seed, x, y, tile, hash, terrain, tree)
end

-- Candidate probabilities before spacing and visibility checks.
local groundBloomChance = 0.018
local raisedBloomChance = 0.00032
local bloomSpacing = 13 -- exclusion radius in tiles, across chunk boundaries

-- Sample only the established landscape, never another bloom recursively.
function Props.sampleBloom(seed, x, y, tile, hash, landscape)
    if starterRoute(x,y) or tile.material ~= "grass" or tile.tree or tile.detail then return end
    local chance = tile.height == 1 and groundBloomChance or raisedBloomChance
    local rank = hash(seed,x,y,5101)
    if rank >= chance * 2147483647 then return end

    -- A shared world-space rank keeps blooms apart across chunk seams.
    for dy = -bloomSpacing, bloomSpacing do
        for dx = -bloomSpacing, bloomSpacing do
            if dx*dx + dy*dy <= bloomSpacing*bloomSpacing then
                local other = hash(seed,x+dx,y+dy,5101)
                if other < rank or (other == rank and (dy < 0 or (dy == 0 and dx < 0))) then return end
            end
        end
    end

    local level = 0
    for _, dir in ipairs(neighbors) do
        local dx,dy = dir[1],dir[2]
        local a = landscape(seed,x+dx,y+dy)
        if a.detail then return end
        -- A raised face or canopy closer to the camera can hide the flower.
        if dx+dy > 0 and (a.height > tile.height or a.tree) then return end
        if (dx == 0 or dy == 0) and a.height == tile.height
            and a.material == "grass" and not a.tree then level = level + 1 end
    end
    if level < (tile.height == 1 and 2 or 3) then return end
    return {key = "spirit-bloom", dx = hash(seed,x,y,5107)%19-9,
        dy = hash(seed,x,y,5113)%7-3}
end

Props.starterRoute = starterRoute
require("src.world.steles").register(Props.sprites)

return Props
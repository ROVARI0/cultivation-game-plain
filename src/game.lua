local Config = require("src.world.config")
local Input = require("src.input")
local Chunks = require("src.world.chunks")
local Projection = require("src.world.projection")
local Terrain = require("src.world.terrain")
local Camera = require("src.camera")
local AnimalManager = require("src.animals.animal_manager")
local Renderer = require("src.render.world_renderer")
local AmbientMotes = require("src.render.ambient_motes")
local Player = require("src.player")
local Save = require("src.save")

local Game = {}
local aimStatus = "Right-click open ground"
local camera, renderer, chunks, state, animals, motes
local streamBounds
local message, messageTime = "", 0
local showDebug = false
local worldCanvas, worldResample
local jumpBuffer = 0
local jumpX, jumpY = 0, 0
local MAX_MOVEMENT_STEP = 1 / 120
local JUMP_BUFFER_TIME = 0.16
-- Keep a 1424 x 800 world view at the reference aspect ratio.
local function framing()
    local w,h = love.graphics.getDimensions()
    return math.max(.56, math.min(1.16,w/1424,h/800))
end

local Combat = require("src.combat.attack_manager")

local function stream()
    local width, height = love.graphics.getDimensions()
    local x0, y0 = camera:screenToWorld(0, 0)
    local x1, y1 = camera:screenToWorld(width, height)
    local minX, minY = Projection.toTile(x0, y0, 0)
    local maxX, maxY = Projection.toTile(x1, y1, Config.maxElevation + 1)
    minY = select(2, Projection.toTile(x1, y0, 0))
    maxY = select(2, Projection.toTile(x0, y1, Config.maxElevation + 1))

    -- Snap drawing bounds so movement between tiles can reuse the terrain batch.
    local left = math.floor((minX - 4) / 8) * 8
    local top = math.floor((minY - 4) / 8) * 8
    local right = math.ceil((maxX + 5) / 8) * 8
    local bottom = math.ceil((maxY + 5) / 8) * 8
    local size = Config.chunkSize
    local cx0, cy0 = math.floor(left / size) - 1, math.floor(top / size) - 1
    local cx1, cy1 = math.floor(right / size) + 1, math.floor(bottom / size) + 1
    local bounds = cx0 .. "," .. cy0 .. "," .. cx1 .. "," .. cy1

    if bounds ~= streamBounds then
        chunks:prioritize(cx0, cy0, cx1, cy1, Player.tileX, Player.tileY)
        streamBounds = bounds
    end

    return left, top, right, bottom
end

local function prepareWorld(dt, left, top, right, bottom)
    renderer:prepare(chunks, left, top, right, bottom)
    animals:update(dt, camera, chunks)
    renderer:queueAnimals(animals.active)
end

local function notify(text)
    message, messageTime = text, 2
end

local function findSavedTile()
    local x, y = state.x, state.y
    -- A chunk boundary must not look like the edge of a trapped area.
    local size = Config.chunkSize
    for cy = math.floor((y - 16) / size), math.floor((y + 16) / size) do
        for cx = math.floor((x - 16) / size), math.floor((x + 16) / size) do
            chunks:request(cx, cy)
        end
    end
    while chunks:hasRequest() do chunks:generate(size, 0.02) end
    local tile = chunks:get(x, y)
    if Terrain.hasOpenRoute(chunks, x, y) then return tile end

    -- Prefer the closest connected ground at the previous elevation.
    for distance = 1, 4 do
        local fallback
        for dx = -distance, distance do
            local dy = distance - math.abs(dx)
            for sign = -1, 1, 2 do
                local nx, ny = x + dx, y + dy * sign
                if Terrain.hasOpenRoute(chunks, nx, ny) then
                    local candidate = chunks:get(nx, ny)
                    if candidate.height == tile.height then
                        state.x, state.y = nx, ny
                        return candidate
                    end
                    fallback = fallback or {nx, ny, candidate}
                end
                if dy == 0 then break end
            end
        end
        if fallback then
            state.x, state.y = fallback[1], fallback[2]
            return fallback[3]
        end
    end

    state.x, state.y = Config.spawnX, Config.spawnY
    chunks:request(math.floor(state.x / size), math.floor(state.y / size))
    while chunks:hasRequest() do chunks:generate(size, 0.02) end
    return chunks:get(state.x, state.y)
end

function Game.load()
    Combat.reset(Player)
    Combat.load()
    love.graphics.setBackgroundColor(0.16, 0.23, 0.20)
    state = Save.load()
    chunks = Chunks.new(state.seed)

    local size = Config.chunkSize
    local tile = findSavedTile()
    assert(Terrain.walkable(tile), "Saved spawn tile is blocked")
    Player.load(state.x, state.y, tile)

    Player.facing = "right"
    camera = Camera.new(Player.x, Player.y, framing())
    animals = AnimalManager.new(state.seed)
    renderer = Renderer.new()
    motes = AmbientMotes.new(state.seed)

    local left, top, right, bottom = stream()
    local neededX, neededY = math.floor(left / size), math.floor(top / size)
    local endX, endY = math.floor(right / size), math.floor(bottom / size)

    -- Finish the first visible chunks during loading.
    -- Later chunks are generated within the update budget.
    chunks:prioritize(neededX, neededY, endX, endY, state.x, state.y)
    while chunks:hasRequest() do chunks:generate(size, 0.02) end

    streamBounds = nil
    stream()
    prepareWorld(0, left, top, right, bottom)

    jumpBuffer = 0
end

local function drive()
    local dx, dy = Input.moveDirection()
    -- Keep a late airborne press until touchdown. A blocked attempt is
    -- consumed too, so walking or turning cannot trigger it later.
    if jumpBuffer > 0 and not (Player.step and Player.step.jumping) then
        jumpBuffer = 0
        Player.move(chunks, jumpX, jumpY, true)
        return jumpX, jumpY
    end

    if dx ~= 0 or dy ~= 0 then
        Player.move(chunks, dx, dy, false)
        return dx, dy
    end

    Player.stopWalk()
    return 0, 0
end

local function updateMovement(step)
    if Combat.active then
        Player.update(step)
        Combat.update(step, Player, chunks, camera, renderer)
        return step, 0, 0, false
    end
    local dx, dy = drive()
    local startedMotion = Player.step
    -- Spend any time left after landing on the next input.
    if startedMotion then
        step = math.min(step, startedMotion.duration - startedMotion.elapsed)
    end
    local touchingLedge = Player.update(step)
    if touchingLedge and messageTime <= 0 then
        notify("Press Space to jump across the ledge.")
    end
    local landedUpward = startedMotion and startedMotion.jumping
        and startedMotion.endZ > startedMotion.startZ and not Player.step
    if landedUpward then
        renderer:pressLandingTile(Player.tileX, Player.tileY)
    end
    jumpBuffer = math.max(0, jumpBuffer - step)
    local lookX, lookY = Projection.toWorld(dx, dy, 0)

    local motion = Player.step
    local cameraY = Player.y
    if motion and motion.jumping then
        local progress = motion.elapsed / motion.duration
        local height = motion.startZ + (motion.endZ - motion.startZ) * progress
        cameraY = select(2, Projection.toWorld(Player.gridX, Player.gridY, height))
    end
    camera:update(step, Player.x, cameraY, lookX, lookY)
    return step, dx, dy, landedUpward
end

function Game.update(dt)
    camera.zoom = framing()
    -- Bound catch-up work after a stall. Render and stream once per frame.
    local step = math.min(dt, 0.10)
    local remaining = step
    local dx, dy, landedUpward
    repeat
        local used, landed
        used, dx, dy, landed = updateMovement(math.min(remaining, MAX_MOVEMENT_STEP))
        landedUpward = landedUpward or landed
        remaining = remaining - used
    until remaining < 1e-9
    local moving = Player.walking or Player.step ~= nil
    renderer:updateLandingTiles(Player, step, moving and not landedUpward)

    local left, top, right, bottom = stream()
    chunks:generate(24, 0.0018)
    prepareWorld(step, left, top, right, bottom)
    renderer:updateVisibility(chunks, Player, dx, dy, step)
    motes:update(dt)

    messageTime = math.max(0, messageTime - dt)
end

-- Reconstruct the pixel-aligned scene with a cubic filter. Pair adjacent
-- weights so hardware bilinear sampling does the work in four texture reads.
local worldResampleSource = [[
    extern vec2 canvasSize;

    vec4 cubicWeights(float phase) {
        float inverse = 1.0 - phase;
        float square = phase * phase;
        float cube = square * phase;
        return vec4(inverse * inverse * inverse,
            4.0 - 6.0 * square + 3.0 * cube,
            1.0 + 3.0 * phase + 3.0 * square - 3.0 * cube,
            cube) / 6.0;
    }

    vec4 effect(vec4 tint, Image scene, vec2 uv, vec2 screen) {
        vec2 pixel = uv * canvasSize - 0.5;
        vec2 base = floor(pixel);
        vec4 x = cubicWeights(fract(pixel.x));
        vec4 y = cubicWeights(fract(pixel.y));
        vec2 low = vec2(x.x + x.y, y.x + y.y);
        vec2 high = vec2(x.z + x.w, y.z + y.w);
        vec2 a = (base - 0.5 + vec2(x.y, y.y) / low) / canvasSize;
        vec2 b = (base + 1.5 + vec2(x.w, y.w) / high) / canvasSize;
        return tint * (
            Texel(scene, a) * low.x * low.y +
            Texel(scene, vec2(b.x, a.y)) * high.x * low.y +
            Texel(scene, vec2(a.x, b.y)) * low.x * high.y +
            Texel(scene, b) * high.x * high.y
        );
    }
]]

-- Keep the terrain raster aligned to world pixels as the camera moves.
-- Fractional camera motion and zoom are applied to the world before drawing the player.
local function beginWorld()
    local width, height = love.graphics.getDimensions()
    local left = camera.x - width / (2 * camera.zoom)
    local top = camera.y - height / (2 * camera.zoom)
    local originX, originY = math.floor(left) - 2, math.floor(top) - 2
    local canvasWidth = math.ceil(width / camera.zoom) + 5
    local canvasHeight = math.ceil(height / camera.zoom) + 5

    if not worldCanvas or worldCanvas:getWidth() ~= canvasWidth
        or worldCanvas:getHeight() ~= canvasHeight then
        worldCanvas = love.graphics.newCanvas(canvasWidth, canvasHeight, {dpiscale = 1})
        worldCanvas:setFilter("linear", "linear")
        worldResample = worldResample or love.graphics.newShader(worldResampleSource)
        worldResample:send("canvasSize", {canvasWidth, canvasHeight})
    end

    local previousCanvas = love.graphics.getCanvas()
    love.graphics.push("all")
    love.graphics.setCanvas(worldCanvas)
    love.graphics.clear(love.graphics.getBackgroundColor())
    love.graphics.origin()
    love.graphics.translate(-originX, -originY)

    return previousCanvas, (originX - left) * camera.zoom,
        (originY - top) * camera.zoom
end

function Game.draw()
    local cx, cy = camera.x, camera.y
    local sx, sy = Combat.shake()
    camera.x, camera.y = cx + sx, cy + sy
    local previousCanvas, offsetX, offsetY = beginWorld()
    renderer:draw(Player)

    love.graphics.setCanvas(previousCanvas)
    love.graphics.pop()

    love.graphics.push("all")
    love.graphics.setBlendMode("alpha", "premultiplied")
    love.graphics.setColor(1, 1, 1, 1)
    love.graphics.setShader(worldResample)
    love.graphics.draw(worldCanvas, offsetX, offsetY, 0, camera.zoom)
    love.graphics.pop()

    if Combat.active then Combat.draw(Combat.active,Player,camera,renderer) else renderer:drawPlayer(Player, camera) end
    renderer:drawAirborne(animals.active, camera)
    motes:draw(camera, Player)
    camera.x, camera.y = cx, cy

    love.graphics.setColor(0.09, 0.13, 0.10, 0.86)
    if showDebug then
    local controls = "WASD / Arrows   Space Jump   RMB Sky Punch   F5 Save   F1 Debug"
    love.graphics.rectangle("fill", 12, 12, love.graphics.getFont():getWidth(controls) + 18, 28, 4, 4)
    love.graphics.setColor(0.96, 0.95, 0.86, 1)
    love.graphics.print(controls, 21, 18)

    end
    love.graphics.setColor(1,1,1)
    if messageTime > 0 then
        love.graphics.print(message, 21, 50)
    end

    if showDebug then
        love.graphics.setColor(0, 0, 0, 0.78)
        love.graphics.rectangle("fill", 12, 68, 610, 69, 4, 4)
        love.graphics.setColor(1,1,1,1)
        love.graphics.print(aimStatus, 21, 94)
        love.graphics.printf("Source " .. love.filesystem.getSource(),21,114,590)
        love.graphics.print(("Seed %d   Tile %d, %d   Height %.1f   Chunks %d   Queued %d   FPS %d"):format(
            state.seed, Player.tileX, Player.tileY, Player.elevation, chunks.count,
            #chunks.requests, love.timer.getFPS()
        ), 21, 73)
    end
end

-- main.lua forwards mouse presses here. Movement is keyboard-only.
function Game.mousepressed(x, y, button)
    if button == 2 and camera then
        local started = Combat.start(Player,chunks,camera,x,y)
        if started then
            jumpBuffer = 0
            local a = Combat.active
            aimStatus = ("Click %.0f, %.0f   Target tile %d, %d   Travel %+.0f, %+.0f px"):format(
                x, y, a.target.tx, a.target.ty,
                (a.target.x-a.x)*camera.zoom, (a.target.y-a.y)*camera.zoom)
        elseif started == false then
            aimStatus = "Blocked destination"
            notify("No safe landing along this line.")
        else
            aimStatus = "Already jumping or attacking"
        end
        return
    end
end

function Game.save()
    return Save.write(state.seed, Player.tileX, Player.tileY, state.removed)
end

local function returnToSpawn()
    Combat.reset(Player)
    local x, y = Config.spawnX, Config.spawnY
    local size = Config.chunkSize
    chunks:prioritize(math.floor(x / size), math.floor(y / size),
        math.floor(x / size), math.floor(y / size), x, y)
    while chunks:hasRequest() do chunks:generate(size, 0.02) end
    local tile = chunks:get(x, y)
    if not Terrain.walkable(tile) then return notify("Spawn is blocked.") end
    Player.load(x, y, tile)
    Player.facing = "right"
    camera = Camera.new(Player.x, Player.y, framing())
    streamBounds = nil
    jumpBuffer = 0
    local left, top, right, bottom = stream()
    while chunks:hasRequest() do chunks:generate(size, 0.02) end
    prepareWorld(0, left, top, right, bottom)
    notify("Returned to spawn.")
end

function Game.keypressed(key)
    if key == "f6" then return returnToSpawn() end
    local action = Input.actionForKey(key)
    if action == "jump" then
        if Combat.active then return end
        jumpX, jumpY = Input.moveDirection()
        jumpBuffer = JUMP_BUFFER_TIME
        return
    end
    if action == "toggleDebug" then showDebug = not showDebug end
    if action == "save" then notify(Game.save() and "World saved." or "Save failed.") end
    if action == "quit" then love.event.quit() end

end

return Game
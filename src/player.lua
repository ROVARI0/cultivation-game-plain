local Projection = require("src.world.projection")
local Terrain = require("src.world.terrain")

local Player = {}

local WALK_SPEED = 130
local ACCEL_TIME = 0.075
local JUMP_SPEED = 215
local JUMP_TIME = 0.40
local JUMP_ARC = 0.58
local LEDGE_CLEARANCE = 0.16
local CLIFF_TIME = 0.32

local WALK_FRAME_COUNT = 15
local FRAME_TRAVEL = 104 / WALK_FRAME_COUNT
local Float = require("src.levitation")
local IDLE_FRAME_COUNT = 15
local JUMP_FRAME_COUNT = 15
local JUMP_APEX_FRAME = 10
local LANDING_HOLD = 0.055
-- One breath every 1.5 seconds. The five visible faces blink on alternate
-- breaths for one exposure (100 ms). Rear views use every pose every cycle.
local IDLE_LOOP_TIME = 1.5
local BLINK_FRAME = 11
local BLINK_CYCLE = 2 * IDLE_LOOP_TIME

local IDLE_FOOT_Y = 243
local FRAME_SIZE = 256
local SPRITE_SCALE = 0.29
Player.spriteScale = SPRITE_SCALE
local CHARACTER_DIR = "assets/characters/cultivators/"

local sharpenShader
local SHARPEN_SOURCE = [[
    vec4 premultipliedSample(Image sheet, vec2 uv)
    {
        vec4 sampleColor = Texel(sheet, uv);
        return vec4(sampleColor.rgb * sampleColor.a, sampleColor.a);
    }

    vec4 effect(vec4 tint, Image sheet, vec2 uv, vec2 screenPosition)
    {
        vec2 dx = dFdx(uv);
        vec2 dy = dFdy(uv);
        // Each display pixel spans roughly four source pixels per axis.
        // Average the covered area in premultiplied color to smooth the silhouette.
        vec4 average = vec4(0.0);
        for (int y = 0; y < 4; ++y) {
            for (int x = 0; x < 4; ++x) {
                vec2 offset = (vec2(float(x), float(y)) - 1.5) * 0.25;
                average += premultipliedSample(sheet, uv + dx * offset.x + dy * offset.y);
            }
        }
        average *= 0.0625;
        vec3 color = average.rgb / max(average.a, 0.0001);

        // Sharpen only opaque interior pixels. Keep alpha equal to area coverage.
        vec4 around = (
            premultipliedSample(sheet, uv - dx) +
            premultipliedSample(sheet, uv + dx) +
            premultipliedSample(sheet, uv - dy) +
            premultipliedSample(sheet, uv + dy)
        ) * 0.25;
        float interior = smoothstep(0.95, 1.0, min(average.a, around.a));
        vec3 neighbors = around.rgb / max(around.a, 0.0001);
        color += (color - neighbors) * (0.30 * interior);
        return vec4(clamp(color, 0.0, 1.0), average.a) * tint;
    }
]]

local directions = {
    up = {"north", 128, 246},
    down = {"south", 128, 244},
    left = {"west", 127, 243},
    right = {"east", 129, 243},
    ["top-left"] = {"north-west", 137, 242},
    ["top-right"] = {"north-east", 119, 242},
    ["bottom-left"] = {"south-west", 128, 243},
    ["bottom-right"] = {"south-east", 128, 242},
}

local function loadClip(kind, pose, frameCount, footY)
    local path = CHARACTER_DIR .. kind .. "/" .. kind .. "-" .. pose[1] .. ".png"
    local image = love.graphics.newImage(path)
    image:setFilter("linear", "linear")

    local width, height = image:getDimensions()
    assert(
        width == FRAME_SIZE * frameCount and height == FRAME_SIZE,
        ("Expected a %d x %d strip: %s"):format(
            FRAME_SIZE * frameCount, FRAME_SIZE, path
        )
    )

    local frames = {}
    for index = 0, frameCount - 1 do
        frames[index + 1] = love.graphics.newQuad(
            index * FRAME_SIZE, 0,
            FRAME_SIZE, FRAME_SIZE,
            width, height
        )
    end

    return {
        image = image,
        path = path,
        frames = frames,
        footX = pose[2],
        footY = footY,
        scale = SPRITE_SCALE,
    }
end

local function facing(dx, dy)
    if math.abs(dx) <= math.abs(dy) * 0.4142 then
        return dy < 0 and "up" or "down"
    end

    if math.abs(dy) <= math.abs(dx) * 0.4142 then
        return dx < 0 and "left" or "right"
    end

    local vertical = dy < 0 and "top-" or "bottom-"
    local horizontal = dx < 0 and "left" or "right"
    return vertical .. horizontal
end

-- Keep texture and clip identities stable across respawns. The renderer
-- uses each clip as the key for its cached silhouette samples.
local function loadAnimations()
    if Player.jumpClips then return end
    sharpenShader = love.graphics.newShader(SHARPEN_SOURCE)
    Player.walkClips = {}
    Player.floatClips, Player.idleClips, Player.jumpClips = {}, {}, {}

    for direction, pose in pairs(directions) do
        Player.walkClips[direction] = loadClip("walk", pose, WALK_FRAME_COUNT, pose[3])
        local clips = {}
        for _, kind in ipairs({"rise","glide","land"}) do
            clips[kind] = loadClip(kind, pose, 8, IDLE_FOOT_Y)
        end
        Player.floatClips[direction] = clips

        local idle = loadClip("idle", pose, IDLE_FRAME_COUNT, IDLE_FOOT_Y)
        idle.hasBlink = pose[1]:sub(1, 5) ~= "north"
        Player.idleClips[direction] = idle

        -- Jump strips start in the idle pose. Keep a fixed pivot throughout
        -- the sequence so the physics arc supplies the vertical motion.
        Player.jumpClips[direction] = loadClip("jump", pose, JUMP_FRAME_COUNT, IDLE_FOOT_Y)
    end
end

function Player.load(x, y, tile)
    loadAnimations()
    Player.landingTime = 0

    Player.tileX, Player.tileY = x, y
    Player.gridX, Player.gridY = x, y
    Player.elevation = tile.height
    Player.x, Player.y = Projection.toWorld(x, y, Player.elevation)

    Player.facing, Player.stride = "right", 0
    Float.reset(Player)
    Player.idleFacing, Player.idleTime = nil, 0
    Player.walking, Player.step = false, nil
    Player.keyboard = nil
    Player.walkSpeed = 0
end

-- The ground under the feet changes at a tile boundary. A diagonal
-- jump can cross two boundaries, with an intermediate tile between.
local function ledgeDistance(chunks, step, x, y)
    local function crossing(start, finish, tile, target)
        if tile == target then return 1 end
        return ((tile + target) * 0.5 - start) / (finish - start)
    end
    local crossX = crossing(step.startX, step.endX, x, step.tx)
    local crossY = crossing(step.startY, step.endY, y, step.ty)
    local midX = crossX < crossY and step.tx or x
    local midY = crossX < crossY and y or step.ty
    if chunks:get(midX, midY).height == step.endZ then
        return math.min(crossX, crossY)
    end
    return math.max(crossX, crossY)
end

local function planCliffJump(chunks, step, x, y)
    -- A click route can be interrupted exactly on a tile boundary.
    local edge = math.max(0.001, math.min(0.999, ledgeDistance(chunks, step, x, y)))
    local up = step.endZ > step.startZ
    -- Keep constant speed where possible. Near a lip, vary the speed
    -- smoothly so the feet clear the higher surface while moving.
    local time = up and math.max(edge, 0.32) or math.min(edge, 0.64)
    step.edgeTime = time
    step.speedRatio = time * (1 - edge) / (edge * (1 - time))
    local drop = step.startZ - step.endZ
    local verticalTime = CLIFF_TIME * math.sqrt(math.max(1, drop))
    step.duration = math.max(verticalTime, math.min(0.50, step.length / JUMP_SPEED))
    step.peakTime = up and 0.48 or math.max(0.20, time * 0.81)
    if drop == 2 then step.peakTime = math.max(step.peakTime, time - 0.06) end
    step.peakZ = math.max(step.startZ, step.endZ) + (up and LEDGE_CLEARANCE or 0.08)
end

local function cliffPosition(step, t)
    local travel = t / (t + step.speedRatio * (1 - t))
    -- Ease out after crossing the lip. The correction has zero slope
    -- at the crossing and cancels the forward velocity at touchdown.
    if step.endZ > step.startZ and t > step.edgeTime then
        local settle = (t - step.edgeTime) / (1 - step.edgeTime)
        travel = travel + (1 - travel) * settle * settle
    end
    local peak = step.peakTime
    if t < peak then
        local remaining = 1 - t / peak
        return travel, step.peakZ - (step.peakZ - step.startZ) * remaining ^ 2
    end
    local fall = (t - peak) / (1 - peak)
    return travel, step.peakZ - (step.peakZ - step.endZ) * fall ^ 2
end

local function startMotion(chunks, x, y, tx, ty, jumping, keyboardJump)
    local source = chunks:get(x, y)
    if not Terrain.walkable(source) then return false end

    local sameTile = tx == x and ty == y
    if sameTile then
        if not jumping then return false end
    elseif not Terrain.canStep(chunks, x, y, tx, ty) then
        return false
    end

    local destination = chunks:get(tx, ty)
    if not jumping and source.height ~= destination.height then
        return false, "ledge"
    end

    -- Path waypoints use tile centers. Preserve lateral alignment for keyboard jumps.
    local endX, endY = tx, ty
    if sameTile then
        endX, endY = Player.gridX, Player.gridY
    elseif keyboardJump then
        local offsetX, offsetY = Player.gridX - x, Player.gridY - y
        if destination.height > source.height then
            -- A takeoff against a wall must not carry the player past
            -- the center of the upper tile in the direction of travel.
            if offsetX * (tx - x) > 0 then offsetX = 0 end
            if offsetY * (ty - y) > 0 then offsetY = 0 end
        end
        endX, endY = Terrain.jumpLanding(chunks, tx, ty, offsetX, offsetY, destination.height)
    end

    local vx, vy = Projection.toWorld(
        endX - Player.gridX, endY - Player.gridY, 0
    )
    local length = math.sqrt(vx * vx + vy * vy)
    if length < 0.0001 and not jumping then return false end

    if not sameTile then
        local dx, dy = Projection.toWorld(tx - x, ty - y, 0)
        Player.facing = facing(dx, dy)
    end

    -- Isometric steps span 56 to 112 pixels. Keep short hops responsive
    -- and give longer jumps a little more air time.
    local duration = length / WALK_SPEED
    if jumping then
        duration = sameTile and JUMP_TIME or math.max(0.34, math.min(0.48, length / JUMP_SPEED))
    end
    Player.keyboard = nil
    Player.walkSpeed = 0

    Player.tileX, Player.tileY = x, y
    Player.landingTime = 0
    local lift = Player.floatLift
    if jumping then Float.reset(Player) end
    Player.step = {
        initialLift = lift,
        tx = tx,
        ty = ty,
        startX = Player.gridX,
        startY = Player.gridY,
        endX = endX,
        endY = endY,
        startZ = source.height,
        endZ = destination.height,
        jumping = jumping,
        length = length,
        duration = duration,
        elapsed = 0,
    }
    if jumping and source.height ~= destination.height then
        planCliffJump(chunks, Player.step, x, y)
    end

    return true
end

function Player.startStep(chunks, tx, ty, jumping)
    if Player.step then return false end
    return startMotion(chunks, Player.tileX, Player.tileY, tx, ty, jumping)
end

function Player.stopWalk()
    Player.walkSpeed = 0
    Player.keyboard = nil
    if Player.step and Player.step.jumping then return end
    Player.tileX = math.floor(Player.gridX + 0.5)
    Player.tileY = math.floor(Player.gridY + 0.5)
    Player.step = nil
    Player.walking = false
end

function Player.move(chunks, dx, dy, jumping)
    if Player.step and Player.step.jumping then return false end
    if Player.step then Player.stopWalk() end
    local x, y = Player.tileX, Player.tileY
    if jumping then
        Player.keyboard = nil
        -- Only the requested tile is eligible, even beside a reachable stair.
        return startMotion(chunks, x, y, x + dx, y + dy, true, true)
    end

    if dx == 0 and dy == 0 then return false end
    local vx, vy = Projection.toWorld(dx, dy, 0)
    local scale = 1 / math.sqrt(vx * vx + vy * vy)
    Player.keyboard = {chunks = chunks, vx = dx * scale, vy = dy * scale}
    Player.facing = facing(vx, vy)
    return true
end

local function walk(input, dt)
    -- Integrate the acceleration ramp, including frames that reach top speed.
    local speed = Player.walkSpeed
    local acceleration = WALK_SPEED / ACCEL_TIME
    local ramp = math.min(dt, (WALK_SPEED - speed) / acceleration)
    local travel = (speed + 0.5 * acceleration * ramp) * ramp + WALK_SPEED * (dt - ramp)
    Player.walkSpeed = math.min(WALK_SPEED, speed + acceleration * ramp)
    local x, y, ledge = Terrain.walk(input.chunks, Player.gridX, Player.gridY,
        Player.elevation, input.vx * travel, input.vy * travel)
    local dx, dy = Projection.toWorld(x - Player.gridX, y - Player.gridY, 0)
    local distance = math.sqrt(dx * dx + dy * dy)
    if distance > 0.000001 then
        Player.gridX, Player.gridY = x, y
        Player.tileX, Player.tileY = math.floor(x + 0.5), math.floor(y + 0.5)
        Player.x, Player.y = Projection.toWorld(x, y, Player.elevation)
        Player.landingTime = 0
        Player.walking = true
        Player.stride = (Player.stride + distance / FRAME_TRAVEL) % WALK_FRAME_COUNT
        Player.idleFacing, Player.idleTime = nil, 0
    end
    return ledge
end

local function updateMotion(dt)
    Player.landingTime = math.max(0, Player.landingTime - dt)
    local step = Player.step
    Player.walking = step ~= nil and not step.jumping
    local ledge
    if not step and Player.keyboard then
        ledge = walk(Player.keyboard, dt)
        Player.keyboard = nil
        if Player.walking then return ledge end
    end

    if not step then
        if Player.idleFacing == Player.facing then
            local clip = Player.idleClips[Player.facing]
            local duration = clip.hasBlink and BLINK_CYCLE or IDLE_LOOP_TIME
            Player.idleTime = (Player.idleTime + dt) % duration
        else
            Player.idleFacing, Player.idleTime = Player.facing, 0
        end
        return ledge
    end

    Player.idleFacing, Player.idleTime = nil, 0

    local elapsed = math.min(step.duration, step.elapsed + dt)
    local fraction = elapsed / step.duration
    if Player.walking then
        local travel = (elapsed - step.elapsed) / step.duration * step.length
        Player.stride = (Player.stride + travel / FRAME_TRAVEL) % WALK_FRAME_COUNT
    end
    step.elapsed = elapsed

    local z = step.startZ + (step.endZ - step.startZ) * fraction
    local horizontal = fraction

    if step.edgeTime then
        horizontal, z = cliffPosition(step, fraction)
    elseif step.jumping then
        z = z + 4 * JUMP_ARC * fraction * (1 - fraction)
    end

    Player.gridX = step.startX + (step.endX - step.startX) * horizontal
    Player.gridY = step.startY + (step.endY - step.startY) * horizontal
    -- Walking compares against integer tile heights. Finish on the exact
    -- destination even when the arc calculation rounds a little high or low.
    if elapsed == step.duration then
        Player.gridX, Player.gridY = step.endX, step.endY
        z = step.endZ
    end
    Player.elevation = z
    Player.x, Player.y = Projection.toWorld(Player.gridX, Player.gridY, z)


    if elapsed == step.duration then
        Player.tileX, Player.tileY = step.tx, step.ty
        if step.jumping then Player.landingTime = LANDING_HOLD end
        -- Keep the walking rhythm if movement continues after touchdown.
        if step.length > 0 then Player.walkSpeed = WALK_SPEED end
        Player.step = nil
    end
end

function Player.update(dt)
    local ledge = updateMotion(dt)
    local step = Player.step
    if step and step.jumping then
        -- The jump takes over from the current visual height.
        Player.floatLift = step.initialLift * math.max(0, 1-step.elapsed/.15)^2
    else
        Float.update(Player, dt)
        -- Keep the walk cycle at its first frame until the feet touch down.
        if Player.floatClip then Player.idleTime, Player.stride = 0, 0 end
    end
    return ledge
end

-- Use the same motion clock for drawing and visibility. The seven source
-- poses sit at 1, 3, 5, 8, 10, 12, 15. This strip plays once per jump.
local function jumpFrame(step)
    local t = step.elapsed / step.duration
    -- Corner climbs include a linear height change in the parabolic arc.
    local peak = step.peakTime or (0.5 + (step.endZ - step.startZ) / (8 * JUMP_ARC))
    -- On early drops, allow time for the arm swing before the falling pose.
    local lift = math.max(0.42, math.min(0.72, peak))
    if t < lift then
        return 1 + math.floor((t / lift) * (JUMP_APEX_FRAME - 1))
    end
    local descent = (t - lift) / (1 - lift)
    local count = JUMP_FRAME_COUNT - JUMP_APEX_FRAME + 1
    return math.min(JUMP_FRAME_COUNT, JUMP_APEX_FRAME + math.floor(descent * count))
end

function Player.animationFrame()
    local step = Player.step
    if step and step.jumping then
        return Player.jumpClips[Player.facing], jumpFrame(step)
    end

    if Player.floatClip then
        return Player.floatClips[Player.facing][Player.floatClip], Player.floatFrame
    end

    if step or Player.walking then
        return Player.walkClips[Player.facing], math.floor(Player.stride) + 1
    end

    -- Hold the contact pose only at rest. Walking or jumping can resume
    -- immediately, even on the landing update.
    if Player.landingTime > 0 then
        return Player.jumpClips[Player.facing], JUMP_FRAME_COUNT
    end

    local clip = Player.idleClips[Player.facing]
    local time = Player.idleTime

    local phase = (time % IDLE_LOOP_TIME) / IDLE_LOOP_TIME
    -- Distribute the open poses evenly so skipping the blink never freezes
    -- the character for a second exposure or changes the breathing rate.
    local skipBlink = clip.hasBlink and time < IDLE_LOOP_TIME
    local count = skipBlink and IDLE_FRAME_COUNT - 1 or IDLE_FRAME_COUNT
    local frame = math.min(count, math.floor(phase * count) + 1)
    if skipBlink and frame >= BLINK_FRAME then frame = frame + 1 end
    return clip, frame
end

function Player.drawShadow()
    local shadowX, shadowY = Player.x, Player.y
    local step = Player.step
    if step and step.jumping then
        local ground = step.elapsed < step.duration * (step.edgeTime or 0.5) and step.startZ or step.endZ
        shadowX, shadowY = Projection.toWorld(Player.gridX, Player.gridY, ground)
    end

    love.graphics.setColor(0.14, 0.22, 0.04, 0.13)
    love.graphics.ellipse("fill", shadowX + 2, shadowY + 1, 13, 5)
    love.graphics.setColor(0.14, 0.22, 0.04, 0.19)
    love.graphics.ellipse("fill", shadowX + 1, shadowY, 9, 3)

    love.graphics.setColor(1, 1, 1, 1)
end

-- Attack artwork uses the walking sprite's native pixel density.
-- The uploaded frames already contain the facing and body lean.
function Player.attackTransform(groundY)
    local clip = Player.idleClips[Player.facing]
    return love.math.newTransform(Player.x, groundY, 0,
        SPRITE_SCALE, SPRITE_SCALE, clip.footX, IDLE_FOOT_Y)
end

function Player.drawAttackPose(image, quad, transform)
    local g = love.graphics
    local previous = g.getShader()
    g.setShader(sharpenShader)
    g.draw(image, quad, transform)
    g.setShader(previous)
end

function Player.drawBody()
    local clip, frame = Player.animationFrame()
    love.graphics.setColor(1, 1, 1, 1)
    local previousShader = love.graphics.getShader()
    love.graphics.setShader(sharpenShader)
    love.graphics.draw(
        clip.image, clip.frames[frame],
        Player.x, Player.y - Player.floatLift, 0,
        clip.scale, clip.scale, clip.footX, clip.footY
    )
    love.graphics.setShader(previousShader)
end

function Player.draw()
    Player.drawShadow()
    Player.drawBody()
end

return Player
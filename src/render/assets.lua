local Config = require("src.world.config")

local SmallProps = require("src.world.small_props")
local Assets = {}
local root = "assets/terrains/"
local detailDirectory = root .. "small elements/"
-- Run once per sprite while building the atlas. Average the source in
-- premultiplied space to keep transparent RGB out of the outlines.
local detailFilter = [[
    extern vec2 footprint;
    extern bool trimHalo;
    extern float sharpen;

    // Only detailed sprites use the wider, load-time filter. Average a
    // one-pixel footprint and restore contrast against a two-pixel neighborhood.
    #ifdef WIDE_FILTER
        const int samples = 16;
        const int inset = 4;
        const float span = 2.0;
    #else
        const int samples = 6;
        const int inset = 1;
        const float span = 1.0;
    #endif

    vec4 effect(vec4 tint, Image source, vec2 uv, vec2 screen) {
        vec4 sum = vec4(0.0);
        vec4 center = vec4(0.0);
        for (int j = 0; j < samples; ++j) {
            for (int i = 0; i < samples; ++i) {
                vec2 offset = ((vec2(float(i), float(j)) + 0.5) / float(samples) - 0.5) * span;
                vec4 c = Texel(source, uv + footprint * offset);
                if (trimHalo) c.a = smoothstep(0.16, 0.58, c.a);
                c.rgb *= c.a;
                sum += c;
                if (i >= inset && i < samples - inset && j >= inset && j < samples - inset)
                    center += c;
            }
        }
        vec4 average = sum / float(samples * samples);
        float inner = float(samples - 2 * inset);
        center /= inner * inner;
        #ifdef WIDE_FILTER
            vec4 sharp = center + sharpen * (center - average);
        #else
            vec4 sharp = average + sharpen * (center - average);
        #endif
        float alpha = clamp(sharp.a, 0.0, 1.0);
        return vec4(clamp(sharp.rgb / max(alpha, 0.001), 0.0, 1.0), alpha);
    }
]]

local function detailPath(spec)
    if spec.path then return root .. spec.path end
    local path = detailDirectory .. spec.file .. ".png"
    if love.filesystem.getInfo(path, "file") then return path end
    if spec.optional then return end
    if not spec.hover then return path end

    if spec.downloadFilename then
        local downloaded = detailDirectory .. spec.downloadFilename
        if love.filesystem.getInfo(downloaded, "file") then return downloaded end
    end

    -- The download title may wrap the color and sprite words differently.
    for _, name in ipairs(love.filesystem.getDirectoryItems(detailDirectory)) do
        local lower = name:lower()
        if lower:sub(-4) == ".png" and lower:find("crystal", 1, true)
            and lower:find("red", 1, true) and lower:find("violet", 1, true)
            and love.filesystem.getInfo(detailDirectory .. name, "file") then
            return detailDirectory .. name
        end
    end
end

local function alphaBounds(data)
    local width, height = data:getDimensions()
    local left, top, right, bottom = width, height, -1, -1
    -- Ignore faint fringe pixels. A transparent guard keeps the atlas filter
    -- inside the source image while preserving the antialiased outline.
    for y = 0, height - 1 do
        for x = 0, width - 1 do
            local _, _, _, alpha = data:getPixel(x, y)
            if alpha > 0.16 then
                if x < left then left = x end
                if x > right then right = x end
                if y < top then top = y end
                bottom = y
            end
        end
    end
    if right < 0 then return end
    local guard = math.max(1, math.floor((bottom - top + 1) / 155))
    left, top = math.max(0, left - guard), math.max(0, top - guard)
    right = math.min(width - 1, right + guard)
    bottom = math.min(height - 1, bottom + guard)
    return left, top, right - left + 1, bottom - top + 1
end

function Assets.load()
    local g=love.graphics
    local atlasWidth, atlasHeight = 1024, 1024
    local atlas = love.graphics.newCanvas(atlasWidth, atlasHeight, {dpiscale = 1})
    atlas:setFilter("nearest", "nearest")
    local sprites = {}
    local x, y, rowHeight = 2, 2, 0

    local function reserve(path, width, height, originX, originY, heightHint)
        if x + width + 2 > atlasWidth then
            x, y, rowHeight = 2, y + rowHeight + 4, 0
        end
        assert(y + height + 2 <= atlasHeight, "Terrain atlas is full")
        sprites[path] = {
            quad = love.graphics.newQuad(x, y, width, height, atlasWidth, atlasHeight),
            originX = originX or Config.tileWidth / 2,
            originY = originY or Config.tileHeight / 2,
            scale = heightHint and heightHint / height or 1,
        }
        local px, py = x, y
        x = x + width + 4
        rowHeight = math.max(rowHeight, height)
        return px, py
    end

    local function image(path)
        return love.graphics.newImage(root .. path .. ".png")
    end

    local function add(path, originX, originY, heightHint)
        local texture = image(path)
        local width, height = texture:getDimensions()
        local px, py = reserve(path, width, height, originX, originY, heightHint)
        love.graphics.draw(texture, px, py)
    end

    local function addTree(name)
        local path = "trees/tree-" .. name
        local texture = image(path)
        local scale = 0.25
        local breadth = name=="pine" and .267 or .274
        -- Snap the shared root of the 416 × 608 sprites to atlas pixels.
        -- Half-pixel origins can make nearest sampling switch rows during a pan.
        local originX = math.floor(208 * breadth + 0.5)
        local originY = math.floor(586 * scale + 0.5)
        local width, height = texture:getDimensions()
        local px, py = reserve(path, math.ceil(width * breadth), math.ceil(height * scale),
            originX, originY)
        texture:setFilter("linear", "linear")
        love.graphics.draw(texture, px, py, 0, breadth, scale)
        texture:release()
    end

    -- Reuse the atlas detail filter at load time. Its center samples cover
    -- one output pixel, with a wider neighborhood for gentle sharpening.
    local wideFilter = love.graphics.newShader("#define WIDE_FILTER 1\n" .. detailFilter)
    local budWidth, budHeight = 54, 32
    wideFilter:send("footprint", {1 / budWidth, 1 / budHeight})
    wideFilter:send("trimHalo", false)
    wideFilter:send("sharpen", 0.32)
    local offsets = {{-5, 2}, {6, -2}, {2, 4}, {-4, -3}}
    local buds = {}
    for i = 1, #offsets do
        local path = detailDirectory .. ("grass-buds/grass-bud-%02d.png"):format(i)
        if not love.filesystem.getInfo(path, "file") then path = detailDirectory .. ("grass-bud-%02d.png"):format(i) end
        local sprite = love.graphics.newImage(path)
        -- The shader handles coverage and alpha before averaging texels.
        sprite:setFilter("nearest", "nearest")
        buds[i] = sprite
    end

    local function addGround(material, variant, layout)
        local name = ("land/%s-%02d"):format(material, variant)
        local texture = image(name)
        if layout then name = name .. "-buds-" .. layout end
        local width, height = texture:getDimensions()
        local function paint(px, py)
            local g = love.graphics
            g.draw(texture, px, py)
            if not layout then return end
            local dx, dy = unpack(offsets[layout])
            local sprite = buds[layout]
            local w, h = sprite:getDimensions()
            g.push("all")
            g.setShader(wideFilter)
            g.setBlendMode("alpha", "alphamultiply")
            g.draw(sprite, px + width/2 + dx, py + height/2 + dy,
                0, budWidth/w, budHeight/h, w/2, h/2)
            g.pop()
        end
        local px, py = reserve(name, width, height)
        paint(px, py)

        texture:release()
    end

    g.push("all")
    g.setCanvas(atlas)
    g.clear(0,0,0,0)
    g.setBlendMode("replace")
    g.setColor(1,1,1,1)
    for i=1,9 do addGround("grass",i) end
    for i,sprite in ipairs(buds) do
        addGround("grass",1,i)
        sprite:release()
    end
    for _, name in ipairs({"pine", "green", "gold", "red"}) do
        addTree(name)
    end
    -- Filter each large source once during loading. The atlas and batch
    -- keep the same pixel scale as the rest of the terrain.
    local standardFilter = love.graphics.newShader(detailFilter)
    -- Reuse each source for its consecutive size variants during atlas creation.
    local previous
    for index, spec in ipairs(SmallProps.sprites) do
        local path = detailPath(spec)
        local texture
        local cropX, cropY, cropWidth, cropHeight = spec.x, spec.y, spec.w, spec.h
        if previous then
            texture = previous.texture
            cropX, cropY, cropWidth, cropHeight = unpack(previous.crop)
            previous = nil
        elseif path and (spec.hover or spec.autoCrop) then
            local data = love.image.newImageData(path)
            cropX, cropY, cropWidth, cropHeight = alphaBounds(data)
            if cropWidth then texture = love.graphics.newImage(data) end
            data:release()
        elseif path then
            texture = love.graphics.newImage(path)
        end
        if texture then
            local filter = spec.edgeBoost and wideFilter or standardFilter
            love.graphics.setShader(filter)
            texture:setFilter("linear", "linear")
            local sourceWidth, sourceHeight = texture:getDimensions()
            local crop = love.graphics.newQuad(cropX, cropY, cropWidth, cropHeight,
                sourceWidth, sourceHeight)
            local width = math.max(1, math.floor(cropWidth * spec.height / cropHeight + 0.5))
            filter:send("footprint", {
                cropWidth / (sourceWidth * width),
                cropHeight / (sourceHeight * spec.height),
            })
            filter:send("trimHalo", spec.hover == true or spec.autoCrop == true)
            filter:send("sharpen", spec.edgeBoost or (spec.hover and 0.75 or 0.45))
            local key = "detail/" .. spec.key
            local originY = spec.groundOrigin and math.floor(spec.height * spec.groundOrigin + 0.5)
                or spec.height - (spec.hover and 1 or 2)
            local originX = math.floor(width / 2)
            local angle = spec.atlasAngle or 0
            -- Rotate the high-resolution crop as it is filtered into the atlas.
            -- Symmetric padding keeps the original ground pivot on a whole pixel.
            local padX, padY = 0, 0
            if angle ~= 0 then
                local sine = math.abs(math.sin(angle))
                padX = math.ceil(math.max(originY, spec.height - originY) * sine) + 1
                padY = math.ceil(math.max(originX, width - originX) * sine) + 1
            end
            local px, py = reserve(key, width + 2 * padX, spec.height + 2 * padY,
                originX + padX, originY + padY)
            sprites[key].stele = spec.stele
            sprites[key].shadowAngle = spec.shadowAngle
            sprites[key].contactWidth = width
            local sx, sy = width / cropWidth, spec.height / cropHeight
            love.graphics.draw(texture, crop, px + padX + originX, py + padY + originY,
                angle, sx, sy, originX / sx, originY / sy)
            crop:release()
            local nextSpec = SmallProps.sprites[index + 1]
            if spec.stele and nextSpec and nextSpec.path == spec.path then
                previous = {texture = texture, crop = {cropX, cropY, cropWidth, cropHeight}}
            else
                texture:release()
            end
        end
    end
    love.graphics.setShader()
    standardFilter:release()
    wideFilter:release()
    local px, py = reserve("detail/contact", 32, 10, 16, 5)
    love.graphics.setColor(0.12, 0.16, 0.06, 0.24)
    love.graphics.ellipse("fill", px + 16, py + 5, 15, 4, 24)
    px, py = reserve("detail/hover-shadow", 32, 14, 16, 7)
    -- Bake a feathered black oval once, using alpha alone for the falloff.
    for ring = 8, 1, -1 do
        local radius = ring / 8
        love.graphics.setColor(0, 0, 0, 0.36 * (1 - radius * radius))
        love.graphics.ellipse("fill", px + 16, py + 7, 15 * radius, 6 * radius, 32)
    end
    love.graphics.setColor(1, 1, 1, 1)

    love.graphics.setCanvas()
    love.graphics.pop()
    return atlas, sprites
end

return Assets
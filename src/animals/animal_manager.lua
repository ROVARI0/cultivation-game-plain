local AnimalManager = {}
AnimalManager.__index = AnimalManager

function AnimalManager.new(seed)
    return setmetatable({
        rng = love.math.newRandomGenerator(seed),
        species = {}, -- Add one instance per species here.
        active = {},
    }, AnimalManager)
end

-- Keep animal state independent of terrain batch rebuilds. Each species owns
-- its own timing and movement. The manager enforces its population limit.
function AnimalManager:update(dt, camera, chunks)
    if #self.species == 0 and #self.active == 0 then return end
    local width, height = love.graphics.getDimensions()
    local halfW, halfH = width / (2 * camera.zoom), height / (2 * camera.zoom)
    local active = self.active
    for i = #active, 1, -1 do
        local animal = active[i]
        local species = animal.species
        species:update(animal, dt, chunks)
        if species:hasLeft(animal, camera, halfW, halfH) then
            table.remove(active, i)
            species.count = species.count - 1
            species.cooldown = species:nextDelay(self.rng)
        end
    end

    for _, species in ipairs(self.species) do
        if species.count < species.limit then
            species.cooldown = species.cooldown - dt
            if species.cooldown <= 0 then
                local animal = species:spawn(self.rng, camera, halfW, halfH)
                animal.species = species
                species:update(animal, 0, chunks)
                active[#active + 1] = animal
                species.count = species.count + 1
            end
        end
    end
end

return AnimalManager
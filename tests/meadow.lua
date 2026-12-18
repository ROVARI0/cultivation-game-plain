function love.errorhandler(e) print(e,debug.traceback()); os.exit(1) end
function love.load()
    local terrain = require("src.world.terrain")
    local gen = require("src.world.generator")
    local config = require("src.world.config")
    local forbidden = {["grass-fan"]=true,["grass-sprig"]=true,["white-daisy"]=true,["pink-daisy"]=true,["pink-bloom"]=true,["spirit-bloom"]=true}
    local variants, props = {}, {}
    for i=-72,72 do
        for j=-72,72 do
            local t = gen.sample(config.seed,i,j)
            assert(t.variant >= 1 and t.variant <= 256)
            variants[t.variant] = true
            if t.detail then
                local d = t.detail
                assert(not forbidden[d.key], d.key)
                props[d.key] = true
                if d.solid then assert(not terrain.walkable(t)) end
                if d.plant then assert(terrain.walkable(t)) end
            end
        end
    end
    for i=1,256 do assert(variants[i]) end
    for _,k in ipairs({"moss-rocks","moss-pair","oak-stump","flower-cluster"}) do
        assert(props[k],k)
    end
    print("PASS 256 meadow tiles, no standalone grass or single blooms, clusters and walkability")
    love.event.quit()
end

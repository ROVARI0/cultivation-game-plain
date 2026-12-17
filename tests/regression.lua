function love.errorhandler(e) print(e,debug.traceback()); os.exit(1) end
function love.load()
    local Game=require("src.game")
    local Generator=require("src.world.generator")
    local Combat=require("src.combat.attack_manager")
    local Player=require("src.player")
    local Save=require("src.save")
    local cfg=require("src.world.config")
    for _,seed in ipairs({1,74831,918283}) do
        local count=0
        for i=-96,96 do
            for j=-96,96 do
                local t=Generator.sample(seed,i,j)
                assert(t.material=="grass" and t.height==1)
                if t.tree then count=count+1 end
            end
        end
        assert(count>200 and count<10000)
    end
    Game.load()
    local function frame()
        Game.update(1/60)
        Game.draw()
    end
    frame()
    local w,h=love.graphics.getDimensions()
    Game.mousepressed(w*.67,h*.5,1)
    assert(not Combat.active)
    local x=Player.x
    Game.mousepressed(w*.67,h*.5,2)
    assert(Combat.active and Combat.active.target.x>x)
    for i=1,145 do
        Game.update(1/60)
        if i%18==0 then Game.draw() end
    end
    assert(not Combat.active and Player.x>x)
    Game.keypressed("space")
    frame()
    assert(not Player.step and Player.floatClip=="rise")
    for i=1,60 do Game.update(1/60) end
    assert(not Player.step and Player.floatClip=="glide")
    Game.keypressed("space")
    for i=1,35 do Game.update(1/60) end
    assert(not Player.floatClip and Player.floatLift==0)
    local old=love.keyboard.isDown
    love.keyboard.isDown=function(key) return key=="d" end
    local start=Player.x
    for i=1,900 do
        Game.update(1/60)
        if i%180==0 then Game.draw() end
    end
    assert(Player.x>start)
    love.keyboard.isDown=old
    assert(Game.save())
    local loaded=Save.load()
    assert(loaded.x==Player.tileX and loaded.y==Player.tileY)
    Game.keypressed("f6")
    frame()
    assert(Player.tileX==cfg.spawnX and Player.tileY==cfg.spawnY)
    for _,s in ipairs({{800,500},{1600,900}}) do
        assert(love.window.updateMode(s[1],s[2],{resizable=true}))
        frame()
    end
    print("PASS meadow, inputs, camera, draw, float, combat, streaming, save and spawn")
    love.event.quit()
end

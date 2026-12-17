function love.errorhandler(e) print(e,debug.traceback()); os.exit(1) end
function love.load()
    local game = require("src.game")
    local player = require("src.player")
    local combat = require("src.combat.attack_manager")
    game.load()
    game.keypressed("f6")
    local original = love.keyboard.isDown
    local keys
    love.keyboard.isDown = function(k) return keys[k] or false end
    local function advance(n, pressed, draw)
        keys=pressed
        for i=1,n do
            local lift=player.floatLift
            game.update(1/60)
            assert(math.abs(player.floatLift-lift)<2.2)
            local clip,index=player.animationFrame()
            if player.floatClip then assert(player.stride == 0) end
            assert(clip.frames[index] and not player.step)
            local kind = player.floatClip or (player.walking and "walk" or "idle")
            assert(clip.path:find("/"..kind.."/"),clip.path)
        end
        if draw then game.draw() end
    end
    local function checkDirections(floating)
        local seen={}
        for _,k in ipairs({"w","wa","a","as","s","sd","d","dw"}) do
            local pressed={}
            for ch in k:gmatch(".") do pressed[ch]=true end
            advance(5,pressed,true)
            assert(player.walking and (player.floatClip=="glide")==floating)
            assert(not seen[player.facing],player.facing)
            seen[player.facing]=true
        end
    end
    checkDirections(false)
    assert(player.stride > 0 and not player.floatEnabled)
    advance(32,{},true)
    assert(not player.walking and player.floatLift==0)
    game.keypressed("space")
    advance(12,{d=true},true)
    assert(player.floatClip=="rise")
    game.keypressed("space")
    advance(5,{d=true},true)
    assert(player.floatClip=="land")
    game.keypressed("space")
    advance(36,{d=true},true)
    assert(player.floatClip=="glide" and player.floatLift>7)
    checkDirections(true)
    local x,y=player.x,player.y
    advance(65,{},true)
    assert(player.floatClip=="glide" and player.x==x and player.y==y)
    game.keypressed("space")
    advance(34,{d=true},true)
    assert(player.walking and player.floatLift==0 and not player.floatClip)
    game.keypressed("f6")
    game.keypressed("space")
    advance(40,{})
    assert(player.floatClip=="glide")
    game.keypressed("f6")
    assert(not player.floatEnabled and player.floatLift==0)
    game.keypressed("space")
    advance(40,{d=true})
    local height=player.floatLift
    game.mousepressed(850,370,2)
    assert(combat.active and height>7 and combat.active.initialLift==height)
    advance(1,{},true)
    advance(145,{},true)
    assert(not combat.active and player.floatLift==0)
    love.keyboard.isDown=original
    print("PASS walk, float toggle, reversal, eight directions, hover, landing, respawn and punch")
    love.event.quit()
end

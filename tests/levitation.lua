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
            assert(clip.frames[index] and not clip.path:find("/walk/"))
        end
        if draw then game.draw() end
    end
    advance(12,{d=true},true)
    assert(player.floatClip=="rise")
    advance(5,{},true)
    assert(player.floatClip=="land")
    advance(36,{d=true},true)
    assert(player.floatClip=="glide" and player.floatLift>7)
    local seen={}
    for _,k in ipairs({"w","wa","a","as","s","sd","d","dw"}) do
        local pressed={}
        for ch in k:gmatch(".") do pressed[ch]=true end
        advance(5,pressed,true)
        assert(player.floatClip=="glide")
        assert(not seen[player.facing],player.facing)
        seen[player.facing]=true
    end
    advance(32,{},true)
    assert(player.floatLift==0 and not player.floatClip)
    advance(34,{d=true})
    game.keypressed("space")
    advance(1,{d=true},true)
    assert(player.step and player.step.jumping)
    advance(40,{})
    assert(not player.step and player.floatLift==0)
    game.keypressed("f6")
    advance(40,{d=true})
    local height=player.floatLift
    game.mousepressed(850,370,2)
    assert(combat.active and height>7 and combat.active.initialLift==height)
    advance(1,{},true)
    advance(145,{},true)
    assert(not combat.active and player.floatLift==0)
    love.keyboard.isDown=original
    print("PASS levitation, early reversal, eight turns, landing, mid-glide jump and punch")
    love.event.quit()
end

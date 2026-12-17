local Combat=require("src.combat.attack_manager")
local Camera=require("src.camera")
local Target=require("src.combat.targeting")
local Terrain=require("src.world.terrain")
local w,h=love.graphics.getDimensions()
function love.load()
    local map={}
    function map:get(x,y)
        if x==2 and y==-2 and self.block then return self.block end
        return {material="grass",height=0}
    end
    local hits=0
    local renderer={pressLandingTile=function() hits=hits+1 end}
    for i=0,7 do
        local camera=Camera.new(-14,9,.9)
        local p={x=0,y=0,gridX=0,gridY=0,elevation=0,stopWalk=function() end}
        local dx,dy=161*math.cos(i*math.pi/4),161*math.sin(i*math.pi/4)
        local x,y=w/2+14*.9+dx,h/2-9*.9+dy
        assert(Combat.start(p,map,camera,x,y))
        for step=1,168 do
            Combat.update(1/120,p,map,camera,renderer)
            assert(camera.x==-14 and camera.y==9)
            if step<=114 then assert(p.x==0 and p.y==0) end
        end
        assert(math.abs((p.x-camera.x)*camera.zoom+w/2-x)<.001)
        assert(math.abs((p.y-camera.y)*camera.zoom+h/2-y)<.001)
        for step=1,102 do Combat.update(1/120,p,map,camera,renderer) end
        assert(not Combat.active and math.abs(camera.x-p.x)<.001 and math.abs(camera.y-p.y)<.001)
    end
    assert(hits==8)
    for _,block in ipairs({{material="water"},{tree=true},{detail={key="mushroom-log-down-right"}}}) do
        block.height=0
        map.block=block
        local b=assert(Target.find(map,224,0,3,{x=0,y=0}))
        assert(b.x>0 and b.x<224 and math.abs(b.y)<.001 and Terrain.walkable(map:get(b.tx,b.ty)))
    end
    print("PASS: 8 bearings, zoom, offset camera, impact alignment, recenter, blocked targets")
    love.event.quit()
end
function love.errorhandler(e) print(e,debug.traceback());os.exit(1) end

local Target=require("src.combat.targeting")
local Terrain=require("src.world.terrain")
local Proj=require("src.world.projection")
local C=require("src.combat.attacks.sky_punch.config")
local A=require("src.combat.attacks.sky_punch.animation")
local Flight=require("src.combat.trajectory")
local Camera=require("src.camera")
local hands=require("src.combat.attacks.sky_punch.hands")
local function checkMotion()
 for _,side in ipairs({"east","west","south"}) do
  assert(#hands[side]==9)
  local im=love.graphics.newImage("assets/attack/sky_punch/motion/"..side..".png")
  assert(im:getWidth()==2304 and im:getHeight()==256)
 end
 assert(A.direction(0,1)=="south" and A.direction(1,0)=="east")
 assert(A.direction(-1,0)=="west" and A.direction(0,-1,"left")=="west")
 for _,fps in ipairs({30,60,120,144}) do
  local last,seen=0,{}
  for j=0,math.ceil(fps*A.finish) do
   local t=j/fps
   local k=A.pose({time=t})
   assert(hands.south[k+1] and (t<A.hit and k>=last or t>=A.hit and (k==8 or k<=last)))
   last,seen[k]=k,true
  end
  for k=0,8 do assert(seen[k]) end
  assert(last==0 and A.pose({time=A.hit})==8)
 end
end
function love.load()
 checkMotion()
 local map={cells={}}
 function map:get(x,y) return self.cells[x..":"..y] end
 for x=-15,15 do for y=-15,15 do
  map.cells[x..":"..y]={height=0,material="sand"}
 end end
 local p=Target.find(map,12.25,-5.5,3)
 assert(math.abs(p.x-12.25)<1e-6 and math.abs(p.y+5.5)<1e-6)
 for _,obstacle in ipairs({{material="water"},{tree=true},{detail={stele=true}},
  {detail={key="mushroom-log-down-right"}},{detail={key="mushroom-log-up-right"}}}) do
  obstacle.height=0
  map.cells['0:0']=obstacle
  p=Target.find(map,0,0,3)
  assert(p and Terrain.walkable(map:get(p.tx,p.ty)) and (p.tx~=0 or p.ty~=0))
 end
 map.cells["0:0"]={height=3,material="grass"}
 assert(Target.find(map,0,-126,3).z==3)
 assert(Target.find(map,0,-101,3).z==3)
 assert(Target.find(map,0,-80,3))
 assert(not Target.find(map,8000,0,3))
 for _,fps in ipairs({30,60,120,144}) do
  for _,b in ipairs({{gx=0,gy=0,z=3},{gx=8,gy=-2,z=0},{gx=-5,gy=5,z=0}}) do
   b.tx,b.ty=b.gx,b.gy
   b.x,b.y=Proj.toWorld(b.gx,b.gy,b.z)
   local a={x=0,y=-126,gx=0,gy=0,z=3,height=175,target=b}
   local player={}
   local count=0
   local cam=Camera.new(0,-126,.9)
   for n=1,math.ceil(fps*A.finish) do
    a.time=n/fps
    if Flight.advance(a,player,map,1/fps,C,A,cam) then count=count+1 end
    if a.time<A.dive then assert(player.gridX==0 and player.gridY==0) end
   end
   assert(count==1 and player.gridX==b.gx and player.gridY==b.gy and player.elevation==b.z)
  end
 end
 print('PASS: off-center sand, water, trees, steles, both logs, elevation, cliff, no landing, vertical and diagonal paths at four step rates')
 love.event.quit()
end
function love.errorhandler(e) print(e,debug.traceback());os.exit(1) end

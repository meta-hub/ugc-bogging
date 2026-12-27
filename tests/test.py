"""python tests/test.py: the model in a made-up car, and the client in a made-up game. Needs lupa."""
import pathlib
from lupa import lua54

root = pathlib.Path(__file__).parent.parent
read = lambda n: (root / n).read_text(encoding="utf-8")
JOAAT = """Hash={joaat=function(s) local h=0 for i=1,#s do h=(h+s:lower():byte(i))&0xffffffff h=(h+(h<<10))&0xffffffff h=h~(h>>6) end
h=(h+(h<<3))&0xffffffff h=h~(h>>11) return (h+(h<<15))&0xffffffff end}"""

L = lua54.LuaRuntime()
L.execute(JOAAT)
for f in ("config.lua", "surfaces.lua", "tyres.lua", "model.lua"):
    L.execute(read(f))
L.execute(r"""
T={} for _,d in ipairs(SLIDERS) do T[d.id]=d.value end
Y={} for _,d in ipairs(TYRES) do Y[d.id]=d end
G={} for _,d in ipairs(SURFACES) do L=L or (function() for _,x in ipairs(SURFACES) do if x.id=="liquidmud" then return x end end end)() G[d.id]=Model.ground(d,d.on,Y.road,0,L,T) for k in pairs(G[d.id]) do assert(math.abs(G[d.id][k]-d[k])<1e-9,"standard tyres change nothing") end end
function on(id,tyres,deep) for _,d in ipairs(SURFACES) do if d.id==id then return Model.ground(d,d.on,Y[tyres],deep or 0,L,T) end end end
assert(select(1,tyresAmong{5,Hash.joaat("tyre_preset_offroad_extreme_klutz_002")})=="extreme" and tyresAmong{Hash.joaat("tyre_preset_offroad_extreme_atomic_001a")}=="extreme")
assert(tyresAmong{Hash.joaat("tyre_mud_001")-2^32|0}=="extreme" and tyresAmong{Hash.joaat("vehiclemod_tyre_preset_car_race_hawk_001")}=="slick" and tyresAmong{}=="road")
assert(on("liquidmud","extreme").grip>on("liquidmud","allterrain").grip and on("liquidmud","allterrain").grip>0.3 and on("liquidmud","slick").grip<0.3 and on("hard","extreme").grip==0.85 and on("loosesand","paddle").grip>on("loosesand","extreme").grip)
-- names seen in game
for n,want in pairs{terrain_mud_soft="softmud",deform_mud_wet="wetmud",terrain_sand_loose="loosesand",terrain_sand_compact="sand",
  deform_sand_dry="loosesand",road_concrete="hard",road_tarmac_old="hard",track_dirt_compact="dirt",path_dirt_track="dirt",
  terrain_dirt_loose="loosedirt",deform_mud_dry="hardmud",terrain_mud_hard="hardmud",terrain_gravel_large="gravel",
  terrain_grass_dead="grass",terrain_leaves="grass",terrain_seaweed="grass",track_grass_short="grass"} do
  local s,name=materialOf(Hash.joaat(n),4097) assert(s==want and name==n,n.." is "..s) end
assert(materialOf(0x6AFA0A2F,513)=="wetmud" and materialOf(0xEF035B2F,513)=="hardmud" and select(3,materialOf(123,4097)) and materialOf(123,513)=="loosedirt" and materialOf(123,1)=="hard")
-- A car: the engine gives up to 6 m/s2, the tyres as much as their grip holds.
function drive(o)
  local s,v,x,dt=o.s or Model.new(),o.v or 0,0,1/60
  local t=0 deepest=0
  while t<o.secs do
    local throttle=type(o.throttle)=="function" and o.throttle(t,s,v) or o.throttle
    local dir=1 if throttle<0 then dir=-1 end
    local ground=type(o.ground)=="function" and o.ground(x) or G[o.ground]
    Model.step(s,{dt=dt,speed=math.abs(v),along=v*dir,throttle=math.abs(throttle),dir=dir,dig=o.dig,ground=ground},T) deepest=math.max(deepest,s.depth)
    local push=math.min(math.abs(throttle)*6*math.max(0,1-math.abs(v)/45),1.29*9.8*s.grip)*dir
    v=v+push*dt local a=Model.slowing(s,math.abs(v),dt,T)*dt v=v>0 and math.max(0,v-a) or math.min(0,v+a)
    x=x+v*dt t=t+dt
    if o.stop and o.stop(s,x,v) then break end
  end
  return s,x,v,t
end
function depthAfter(v,ground,secs) local s=Model.new() for _=1,secs*60 do Model.step(s,{dt=1/60,speed=v,along=v,throttle=0.15,ground=G[ground]},T) end return s.depth end
""")
g = L.globals()
ev = L.eval


def show(label, code):
    r = ev(f"table.pack({code})")
    s, x, v, t = r[1], r[2], r[3], r[4]
    print(f"  {label:52} depth {s.depth:.2f} (most {ev('deepest'):.2f}) {'STUCK' if s.stuck else '     '} mud {s.mud:.2f} grip {s.grip:.2f}  {x:6.1f} m  {v * 3.6:5.1f} km/h  {t:4.1f} s")
    return s, x, v, t


print("In a made-up car (6 m/s2 engine), full throttle unless said:")
s, x, v, t = show("liquid mud, from standing", 'drive{secs=30,throttle=1,ground="liquidmud",stop=function(s) return s.stuck end}')
assert s.stuck and 4 < t < 25
s, x, v, t = show("liquid mud, 25 m of it, arriving at 60 km/h", 'drive{secs=20,v=16.7,throttle=1,ground=function(x) return x<25 and G.liquidmud or G.hard end,stop=function(s,x) return x>25 end}')
assert not s.stuck and x > 25
show("soft mud, from standing, 20 s", 'drive{secs=20,throttle=1,ground="softmud",stop=function(s) return s.stuck end}')
show("soft mud, from standing, third throttle, 20 s", 'drive{secs=20,throttle=0.35,ground="softmud"}')
show("loose sand, from standing, 20 s", 'drive{secs=20,throttle=1,ground="loosesand",stop=function(s) return s.stuck end}')
s, x, v, t = show("packed dirt, 10 s", 'drive{secs=10,throttle=1,ground="dirt"}')
assert s.depth == 0 and v > 10
s, x, v, t = show("tarmac on muddy tyres, 60 m", '(function() local s=Model.new() s.mud=1 return drive{s=s,secs=20,v=8,throttle=0.6,ground="hard",stop=function(s,x) return x>60 end} end)()')
assert 0.4 < s.mud < 0.75
s, x, v, t = show("stuck stays stuck, 10 s", '(function() local s=Model.new() s.depth=1 return drive{s=s,secs=10,throttle=1,ground="liquidmud"} end)()')
assert s.stuck and x < 1
s, x, v, t = show("damp mud, from standing, 15 s", 'drive{secs=15,throttle=1,ground="wetmud"}')
assert not s.stuck and v > 5
L.execute("""local dry,half,full=on("wetmud","road",0),on("wetmud","road",0.2),on("wetmud","road",0.4)
local function near(a,b) return math.abs(a-b)<1e-9 end
assert(near(dry.grip,0.45),dry.grip) assert(half.grip<dry.grip and half.grip>full.grip) assert(near(full.grip,0.3),full.grip) assert(near(full.sink,1),full.sink) assert(full.drag>=4.5,full.drag)
assert(on("hard","road",0.5).grip==1 and on("hard","road",0.5).drag==1 and on("hard","road",0.5).sink==0)""")
# Wheelspin: soon on mud with the car moving, not at a tap, never on tarmac or at a light foot.
def spin(ground, secs, throttle=1):
    return ev(f'(drive{{secs={secs},throttle={throttle},ground="{ground}"}})').spin
assert spin("wetmud", 0.3) == 0 and 0.2 < spin("wetmud", 1) < 0.8 and spin("wetmud", 2) > 0.9
assert spin("hard", 2) == 0 and spin("dirt", 2) == 0 and spin("wetmud", 3, 0.25) == 0
# Rocking out of a hole 60% deep: a second each way. Holding it down instead digs in.
rock = '(function() local s=Model.new() s.depth=0.6 return drive{s=s,secs=25,throttle=%s,ground="liquidmud",stop=function(s,x) return s.stuck or math.abs(x)>8 end} end)()'
s, x, v, t = show("liquid mud, 60% deep, flat out", rock.replace("or math.abs(x)>8", "") % "1")
assert s.stuck
show("liquid mud, 60% deep, gently", rock % "0.4")
s, x, v, t = show("liquid mud, 60% deep, rocking gently", rock % "function(t) return t%2<1 and 0.45 or -0.45 end")
assert not s.stuck and s.depth < 0.6
TAP = "function(t) return t%0.8<0.3 and 1 or 0 end"
s, x, v, t = show("liquid mud from standing, tapping a key, 25 s", 'drive{secs=25,throttle=%s,ground="liquidmud"}' % TAP)
assert not s.stuck and s.depth < 0.3 and x > 3
s, x, v, t = show("liquid mud, 60% deep, W and S by turns, 1 s each", rock % "function(t) return t%2<1 and 1 or -1 end")
assert not s.stuck and s.depth < 0.6
for y in ("slick", "road", "allterrain", "extreme"):
    show(f"liquid mud, 40% deep, flat out, {y} tyres", '(function() local s=Model.new() s.depth=0.4 return drive{s=s,secs=25,throttle=1,dig=Y.%s.dig,ground=function() return on("liquidmud","%s") end,stop=function(s) return s.stuck end} end)()' % (y, y))
    show(f"liquid mud from standing, flat out, {y} tyres", 'drive{secs=25,throttle=1,dig=Y.%s.dig,ground=function() return on("liquidmud","%s") end,stop=function(s) return s.stuck end}' % (y, y))
# A winch (14 m/s2 at most) pulls a stuck car out.
L.execute("""w=Model.new() w.depth,w.stuck=1,true local v=0 out=0
while (w.stuck or w.depth>0.1) and out<60 do Model.step(w,{dt=1/60,speed=v,along=v,throttle=0,ground=G.liquidmud},T)
v=math.min(0.8,v+14/60) v=math.max(0,v-Model.slowing(w,v,1/60,T)/60) out=out+1/60 end""")
print(f"  a winch pulls a stuck car out in {ev('out'):.0f} s")
assert ev("out") < 30
# Crawling: wheels not spinning. Only boggy ground, and slowly.
for ground, secs in (("liquidmud", 60), ("softmud", 60), ("loosesand", 60), ("grass", 60), ("hardmud", 60)):
    d = g.depthAfter(0.15, ground, secs)
    print(f"  creeping at 0.5 km/h for {secs} s on {ground:10} depth {d:.3f}")
    assert d < 0.25 and (d == 0 or ground in ("liquidmud", "softmud"))
assert 0.15 < g.depthAfter(0.15, "liquidmud", 60) < 0.25 and g.depthAfter(1, "liquidmud", 1200) <= 0.5
assert g.depthAfter(0, "liquidmud", 600) == 0, "parked cars don't sink"

# The client.
C = lua54.LuaRuntime()
C.execute(JOAAT)
C.execute(r"""
TYRE="tyre_mud_001" CAR=9 clock=0 NEW=true incar=true boat=false air=false water=false v={x=0,y=0,z=0} gas=0 brake=0 pos={x=0,y=0,z=1} forces={} grips={} FOUND=40
MAT=Hash.joaat("deform_mud_wet") sent={} logs={} cmds={} ev={}
MISC={GetGroundZAndMaterialFor3dCoord=function(at,f,i,x) if x~=nil then error(NEW and "too many arguments" or "expected an entity") end assert(NEW) return true,at.z-0.8,MAT,513 end}
PLAYER={PlayerPedId=function() return 1 end}
PED={IsPedInAnyVehicle=function() return incar end,GetVehiclePedIsUsing=function() return CAR end}
VEHICLE={GetPedInVehicleSeat=function() return 1 end,x=1}
WATER={GetWaterHeight=function(at) return WZ~=nil,{x=WZ or 0,y=0,z=0} end,TestVerticalProbeAgainstAllWater=function(at,f) return PZ and 1 or 0,{x=PZ or 0,y=0,z=0} end}
PAD={GetControlNormal=function(_,c) return c==Hash.joaat("INPUT_VEH_ACCELERATE") and gas or brake end}
ENTITY={GetEntityBoneIndexByName=function(c,h) assert(math.type(h)=="integer" and h>=-2^31 and h<2^31,"not an int32") if boat then return -1 end
  for i,n in ipairs{"wheel_lf","wheel_rf","wheel_lr","wheel_rr"} do if Hash.joaat(n)&0xffffffff==h&0xffffffff then return i end end return -1 end,
 GetWorldPositionOfEntityBone=function(c,i) return {x=pos.x+(i%2==1 and -0.9 or 0.9),y=pos.y+(i<3 and 1.7 or -1.6),z=pos.z-0.3} end,
 GetOffsetFromEntityGivenWorldCoords=function(c,w) return {x=w.x-pos.x,y=w.y-pos.y,z=w.z-pos.z} end,DoesEntityExist=function(c) if GONE==c then error("handle refers to an entity that no longer exists") end return true end,GetEntityCoords=function() return pos end,
 GetOffsetFromEntityInWorldCoords=function(c,o) return {x=pos.x+o.x,y=pos.y+o.y,z=pos.z+o.z} end,IsEntityInAir=function() return air end,IsEntityInWater=function() return water end,
 GetEntitySpeedVector=function() return v end,ApplyForceToEntityCenterOfMass=function(c,t,f) force=f end}
Vehicles={parts=function() return {7,Hash.joaat(TYRE)} end,setTyreGrip=function(r) if NOGRIP then error("no export") end assert(r>=0.05 and r<=1) grip=r asked=(asked or 0)+1 return GRIP or "ready" end}
Log={info=function(s) logs[#logs+1]=s end,error=function(s) logs[#logs+1]="E "..s end,warn=function(s) logs[#logs+1]="W "..s end}
UI={open=function() open=true end,close=function() open=false end,focus=function(b) foc=b end,send=function(d) for k,x in pairs(d) do sent[k]=x end end}
Commands={register=function(c) cmds[c.name]=c end} Events={on=function(n,f) ev[n]=f end} Timer={now=function() return clock end}
Thread={spawn=function(f) co=coroutine.create(f) end,sleep=function() coroutine.yield() end}
function step(n) for _=1,n or 1 do clock=clock+16 force=nil assert(coroutine.resume(co)) end end
function msg(d) ev["ui:message"](nil,d) end
""")
for f in ("config.lua", "surfaces.lua", "tyres.lua", "model.lua", "client.lua"):
    C.execute(read(f))
C.execute(r"""
step() assert(open and not foc)
msg{act="ready",saved={digSeconds=2,nonsense=4,stuckAt=99,["liquidmud.grip"]=0.3}}
assert(sent.values.digSeconds==2 and sent.values.stuckAt==0.9 and sent.values["liquidmud.grip"]==0.3 and #sent.surfaces==11 and not sent.shown)
assert(cmds.bogging.key=="F4") cmds.bogging.run() assert(foc and sent.shown)
step(12) assert(sent.state.surface=="wetmud" and sent.state.pool.deep==0 and not sent.state.water and not sent.state.pool.by)
WZ=1 step(20) assert(math.abs(sent.state.pool.deep-0.5)<1e-9 and sent.state.surface=="liquidmud" and sent.state.water and sent.state.names[1]:find("0.50 m of water"),sent.state.pool.deep)
WZ=9 step(20) assert(sent.state.pool.deep==0) WZ=nil PZ=0.7 step(20) assert(sent.state.pool.by=="probe" and math.abs(sent.state.pool.deep-0.2)<1e-9) PZ=nil WZ=1
gas=1 step(12) assert(sent.state.fitted=="extreme" and sent.state.tyreName=="tyre_mud_001" and sent.state.grip>0.4,sent.state.grip)
TYRE="tyre_preset_car_std_fukaru_001" step(800) assert(sent.state.fitted=="road" and sent.state.stuck and sent.state.surface=="liquidmud" and sent.state.names[1]:find("^deform_mud_wet"),sent.state.depth)
for _,k in ipairs{"gas","brake","along","slowing","gripSent","frame","ground"} do assert(sent.state[k]~=nil,k) end
for _,k in ipairs{"wheels","slip","dig","crawl","climb","mudRate","timesDepth","timesMud","depthDrag","gripWant","dragWant"} do assert(sent.state.why[k],k) end
assert(grip<0.3) v={x=0,y=1,z=0} step() assert(force and force.y<-10.9 and force.z==0,force and force.y)
v={x=0,y=0.1,z=0} step() assert(-force.y*0.016<=0.0501)
air=true step(12) assert(not force and sent.state.air) air=false
msg{act="free"} gas=0 v={x=0,y=0,z=0} step(12) assert(not sent.state.stuck and sent.state.depth<0.01)
brake=1 step(12) assert(sent.state.throttle==1 and sent.state.spin<0.2) step(300) assert(sent.state.spin>0.9) v={x=0,y=5,z=0} step(60) assert(sent.state.throttle==0 and sent.state.spin==0) brake=0
WZ=nil MAT=Hash.joaat("road_concrete") step(12) assert(sent.state.surface=="hard")
msg{act="set",id="hard.grip",value=0.5} msg{act="set",id="hard.grip",value=7} msg{act="set",id="nope",value=1}
msg{act="leave"} assert(not foc and logs[#logs]:find("hard.grip=0.5",1,true),logs[#logs])
msg{act="reset"} assert(sent.values["hard.grip"]==1 and sent.values.digSeconds==9)
cmds.bogmark.run(nil,{words="a road"}) assert(logs[#logs]:find("mark: road_concrete %(hard%)"))
MAT=Hash.joaat("deform_mud_wet") step(200) assert(grip<0.6) local n=asked step(40) assert(asked==n,"asked only for a change")
boat=true CAR=10 step(40) assert(grip==1 and not sent.state.car and sent.state.other) boat=false CAR=9 step(60) assert(grip<0.6 and sent.state.car)
GRIP="searching" v={x=0,y=1,z=0} MAT=Hash.joaat("terrain_mud_soft") step(60) n=asked step(5) assert(asked==n+5 and sent.state.tyres=="searching") GRIP=nil step(20) assert(sent.state.tyres=="ready")
local real=PAD.GetControlNormal PAD.GetControlNormal=function() error("number too small") end step(3) assert(logs[#logs]:find("^E bogging") and sent.state.error:find("too small") and grip==1)
PAD.GetControlNormal=real step(12) assert(sent.state.car)
GONE=9 CAR=11 step(12) assert(sent.state.car and not logs[#logs]:find("^E"),logs[#logs]) CAR=9 GONE=11 step(12) assert(sent.state.car and not logs[#logs]:find("^E"),logs[#logs])
step(60) assert(grip<0.6) msg{act="on",on=false} step(3) assert(grip==1 and not force) msg{act="on",on=true} step(60) assert(grip<0.6)
msg{act="hide"} assert(sent.shown==false) incar=false step(3) assert(not force and grip==1)
NOGRIP=true incar=true step(60) n=#logs step(60) assert(#logs==n and logs[n]:find("no export"),logs[n])
""")
C.execute("NEW=false open=false")
C.execute(read("client.lua"))
C.execute('assert(coroutine.resume(co)) assert(coroutine.status(co)=="dead" and not open and logs[#logs]:find("^W"))')
print("all passed")

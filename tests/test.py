"""python tests/test.py: the model in a made-up car, the client in a made-up game and the server with made-up players. Needs lupa."""
import pathlib
from lupa import lua54

root = pathlib.Path(__file__).parent.parent
# The tests of how it works drive on fixed ground, so that tuning config.lua doesn't
# change what they prove; "As shipped" below drives on config.lua's own.
FIXED = """for id,v in pairs{gravel={0.8,0.5},dirt={0.85,0.3},loosedirt={0.65,1},grass={0.7,0.5},sand={0.75,0.8},loosesand={0.5,2.5},
hardmud={0.65,1},softmud={0.4,2.2},wetmud={0.45,1.2},liquidmud={0.3,4.5}} do for _,d in ipairs(SURFACES) do if d.id==id then d.grip,d.drag=v[1],v[2] end end end"""
shipped = lambda n: (root / n).read_text(encoding="utf-8")
read = lambda n: shipped(n) + ("\n" + FIXED if n == "config.lua" else "")
JOAAT = """Hash={joaat=function(s) local h=0 for i=1,#s do h=(h+s:lower():byte(i))&0xffffffff h=(h+(h<<10))&0xffffffff h=h~(h>>6) end
h=(h+(h<<3))&0xffffffff h=h~(h>>11) return (h+(h<<15))&0xffffffff end}
Hash.modelKey=function(s) return Hash.joaat(s)|(1<<40) end
NAMES={{"aleutian","Aleutian","Vapid","suv"},{"animus","Animus","Obey","sedan"},{"bandito","'77 Bandito","BF",nil},{"bfinjection4","'73 Injection","BF",nil},{"dominatorbuggy","'67 Dominator Buggy","Vapid",nil},{"bus","Bus",nil,nil},{"azure","Azure","Seashark","boat"}}"""

L = lua54.LuaRuntime()
L.execute(JOAAT)
for f in ("config.lua", "settings.lua", "surfaces.lua", "tyres.lua", "model.lua"):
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
function all(g) return {g,g,g,g} end
function drive(o)
  local s,v,x,dt=o.s or Model.new(),o.v or 0,0,1/60
  local t=0 deepest=0
  while t<o.secs do
    local throttle=type(o.throttle)=="function" and o.throttle(t,s,v) or o.throttle
    local dir=1 if throttle<0 then dir=-1 end
    local ground=type(o.ground)=="function" and o.ground(x) or G[o.ground]
    Model.step(s,{dt=dt,speed=math.abs(v),along=v*dir,throttle=math.abs(throttle),dir=dir,dig=o.dig,ground=all(ground)},T) deepest=math.max(deepest,s.depth)
    local push=math.min(math.abs(throttle)*6*math.max(0,1-math.abs(v)/45),(HOLD or 1.29*9.8)*s.grip)*dir
    v=v+push*dt local a=Model.slowing(s,math.abs(v),dt,T)*dt v=v>0 and math.max(0,v-a) or math.min(0,v+a)
    x=x+v*dt t=t+dt
    if o.stop and o.stop(s,x,v) then break end
  end
  return s,x,v,t
end
function depthAfter(v,ground,secs) local s=Model.new() for _=1,secs*60 do Model.step(s,{dt=1/60,speed=v,along=v,throttle=0.15,ground=all(G[ground])},T) end return s.depth end
""")
g = L.globals()
ev = L.eval


def show(label, code):
    r = ev(f"table.pack({code})")
    s, x, v, t = r[1], r[2], r[3], r[4]
    print(f"  {label:52} depth {s.depth:.2f} (most {ev('deepest'):.2f}) {'STUCK' if s.stuck else '     '} mud {s.mud:.2f} grip {s.grip:.2f}  {x:6.1f} m  {v * 3.6:5.1f} km/h  {t:4.1f} s")
    return s, x, v, t


# As shipped: an ordinary car (tyres holding 1 g) still gets stuck in liquid mud,
# and not on dirt or grass.
L.execute("REF={} for k,v in pairs(G) do REF[k]=v end FIXED_SURFACES=SURFACES")
L.execute(shipped("config.lua"))
L.execute("""for _,d in ipairs(SURFACES) do if d.id=="liquidmud" then LIQUID=d end end
for _,d in ipairs(SURFACES) do G[d.id]=Model.ground(d,d.on,Y.road,0,LIQUID,T) end HOLD=9.8""")
print("As shipped, full throttle from standing for 30 s:")
for ground, sticks in (("liquidmud", True), ("softmud", None), ("loosesand", None), ("grass", False), ("dirt", False)):
    s = show(ground, 'drive{secs=30,throttle=1,ground="%s",stop=function(s) return s.stuck end}' % ground)[0]
    assert sticks is None or s.stuck == sticks, ground
L.execute("G,SURFACES,HOLD=REF,FIXED_SURFACES,nil")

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
s, x, v, t = show("tarmac on muddy tyres, 60 m", '(function() local s=Model.new() Model.set(s,{mud=1}) return drive{s=s,secs=20,v=8,throttle=0.6,ground="hard",stop=function(s,x) return x>60 end} end)()')
assert 0.4 < s.mud < 0.75
s, x, v, t = show("stuck stays stuck, 10 s", '(function() local s=Model.new() Model.set(s,{depth=1}) return drive{s=s,secs=10,throttle=1,ground="liquidmud"} end)()')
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
rock = '(function() local s=Model.new() Model.set(s,{depth=0.6}) return drive{s=s,secs=25,throttle=%s,ground="liquidmud",stop=function(s,x) return s.stuck or math.abs(x)>8 end} end)()'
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
    show(f"liquid mud, 40% deep, flat out, {y} tyres", '(function() local s=Model.new() Model.set(s,{depth=0.4}) return drive{s=s,secs=25,throttle=1,dig=Y.%s.dig,ground=function() return on("liquidmud","%s") end,stop=function(s) return s.stuck end} end)()' % (y, y))
    show(f"liquid mud from standing, flat out, {y} tyres", 'drive{secs=25,throttle=1,dig=Y.%s.dig,ground=function() return on("liquidmud","%s") end,stop=function(s) return s.stuck end}' % (y, y))
# A winch (14 m/s2 at most) pulls a stuck car out.
L.execute("""w=Model.new() Model.set(w,{depth=1}) w.stuck=true local v=0 out=0
while (w.stuck or w.depth>0.1) and out<60 do Model.step(w,{dt=1/60,speed=v,along=v,throttle=0,ground=all(G.liquidmud)},T)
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

# Each wheel by itself: the left in liquid mud, the right on tarmac.
L.execute(r"""
local function near(a,b) assert(math.abs(a-b)<1e-6,a.." "..b) end
local s=Model.new() local half={G.liquidmud,G.hard,G.liquidmud,G.hard}
for _=1,1200 do Model.step(s,{dt=1/60,speed=0,along=0,throttle=1,ground=half},T) end
local l,r=s.each[1],s.each[2]
assert(l.grip<0.4 and r.grip==1 and l.depth>0.9 and r.depth==0 and l.spin>0.9 and r.spin==0 and s.each[3].grip==l.grip and s.each[4].grip==1)
near(s.grip,(l.grip+1)/2) near(s.depth,l.depth/2) near(s.drag,(l.drag+r.drag)/2) assert(not s.stuck,"two wheels on tarmac pull it out")
-- a wheel over nothing keeps its hole, and doesn't count
local d=l.depth Model.step(s,{dt=1/60,speed=0,along=0,throttle=1,ground={false,G.hard,false,G.hard}},T) assert(l.depth==d and l.spin==0 and l.drag==0 and s.depth==0 and s.grip==1)
Model.step(s,{dt=1/60,speed=0,along=0,throttle=1,ground={false,false,false,false}},T) assert(s.spin==0 and not next(s.why))
Model.free(s) assert(s.depth==0 and l.depth==0 and l.mud>0)
""")

# Rain: soaked ground goes as far as its slider towards the wetter one.
L.execute(r"""
local S={} for _,d in ipairs(SURFACES) do S[d.id]=d end
local function near(a,b) assert(math.abs(a-b)<1e-9,a.." "..b) end
assert(Model.rained(S.dirt,S.wetmud,0)==S.dirt) local d=Model.rained(S.dirt,S.wetmud,0.6) near(d.grip,0.85-0.4*0.6) near(d.sink,0.3) near(d.flood,S.dirt.flood)
near(Model.rained(S.hard,S.hard.soaked,0.5).grip,0.8) near(Model.rained(S.hard,S.hard.soaked,1).drag,0) assert(Model.rained(S.loosesand,S.sand,0.6).grip>S.loosesand.grip)
for _,s in ipairs(SURFACES) do if s.soaked then assert(s.soaked.label or S[s.soaked.to],s.id) end end
local t={soakMin=15,dryMin=45,rainFrom=0.1} near(Settings.wetter(0,1,15,t),1) near(Settings.wetter(1,0,45,t),0) near(Settings.wetter(0.5,0.1,9,t),0.3) near(Settings.wetter(0.9,1,60,t),1) near(Settings.wetter(0.1,0,60,t),0)
-- a type's own values
near(Model.forType({grip=0.4,drag=2,sink=0.9},{grip=0.5,drag=2,most=0.3}).grip,0.7)
local f=Model.forType({grip=0.4,drag=2,sink=0.9},{grip=2,drag=2,most=0.3}) near(f.grip,0.05) near(f.drag,4) near(f.sink,0.3)
local function deep(own) local s=Model.new() for _=1,240 do Model.step(s,{dt=1/60,speed=0,along=0,throttle=1,own=own,ground=all(G.liquidmud)},T) end return s.depth end
near(deep(),deep{drag=1,dig=1,climb=1,mud=1}) assert(deep{drag=1,dig=0.5,climb=1,mud=1}<0.6*deep() and deep{drag=1,dig=0,climb=1,mud=1}==0)
-- what may be set
local V=Settings.valid assert(V("hard.grip",1) and not V("hard.grip",2) and not V("hard.grip",0/0) and not V("hard.grip","1") and not V("nope",1) and not V(1,1) and not V("hard.grip",{}))
assert(V("rule","own") and not V("rule","x") and V("rain",0) and not V("rain",2) and V("type.suv","own") and not V("type.suv","x") and V("t_suv.dig",2) and not V("t_suv.dig",3))
assert(V("addons","bandito=suv,bus=van") and not V("addons","bus=van,bus=suv") and not V("addons","animus=suv") and not V("addons","azure=suv") and not V("addons","zzz=suv") and not V("addons","bus=motorcycle") and not V("addons","bus=unlabelled") and not V("addons","bus") and not V("addons",1))
assert(V("addons","animus=custom1,bus=custom8") and not V("addons","animus=custom9") and not V("addons","azure=custom1") and not V("addons","animus=custom1,animus=custom2"))
assert(V("name.custom1","Buggies") and V("name.custom8","") and not V("name.custom9","x") and not V("name.suv","x") and not V("name.custom1","  ") and not V("name.custom1",("x"):rep(25)) and V("name.custom1",("é"):rep(24)) and not V("name.custom1","a\nb") and not V("name.custom1","\xff") and not V("name.custom1",3) and V("t_custom1.dig",2))
for id,x in pairs(Settings.defaults) do assert(V(id,x),id) end
""")

# The client.
C = lua54.LuaRuntime()
C.execute(JOAAT)
C.execute(r"""
TYRE="tyre_mud_001" CAR=9 clock=0 NEW=true incar=true boat=false air=false water=false v={x=0,y=0,z=0} gas=0 brake=0 pos={x=0,y=0,z=1} forces={} grips={} FOUND=40
MAT=Hash.joaat("deform_mud_wet") sent={} logs={} cmds={} ev={}
CARMODEL="aleutian" RAIN=0 net={}
Net={toServer=function(n,...) net[#net+1]={n,...} last=last or {} last[n]={...} end}
MISC={GetRainLevel=function() if RAIN==nil then error("no such native") end return RAIN end,GetPrevWeatherTypeHashName=function() return SKY or 1 end,GetNextWeatherTypeHashName=function() return SKY or 1 end,GetGroundZAndMaterialFor3dCoord=function(at,f,i,x) if x~=nil then error(NEW and "too many arguments" or "expected an entity") end assert(NEW) return true,at.z-0.8,type(MAT)=="function" and MAT(at) or MAT,513 end}
PLAYER={PlayerPedId=function() return 1 end}
PED={IsPedInAnyVehicle=function() return incar end,GetVehiclePedIsUsing=function() return CAR end}
VEHICLE={GetPedInVehicleSeat=function() return 1 end,x=1}
WATER={GetWaterHeight=function(at) return WZ~=nil,{x=WZ or 0,y=0,z=0} end,TestVerticalProbeAgainstAllWater=function(at,f) return PZ and 1 or 0,{x=PZ or 0,y=0,z=0} end}
PAD={GetControlNormal=function(_,c) return c==Hash.joaat("INPUT_VEH_ACCELERATE") and gas or brake end}
ENTITY={GetEntityModel=function() return Hash.modelKey(CARMODEL) end,GetEntityBoneIndexByName=function(c,h) assert(math.type(h)=="integer" and h>=-2^31 and h<2^31,"not an int32") if boat then return -1 end
  for i,n in ipairs{"wheel_lf","wheel_rf","wheel_lr","wheel_rr"} do if Hash.joaat(n)&0xffffffff==h&0xffffffff then return i end end return -1 end,
 GetWorldPositionOfEntityBone=function(c,i) return {x=pos.x+(i%2==1 and -0.9 or 0.9),y=pos.y+(i<3 and 1.7 or -1.6),z=pos.z-0.3} end,
 GetOffsetFromEntityGivenWorldCoords=function(c,w) return {x=w.x-pos.x,y=w.y-pos.y,z=w.z-pos.z} end,DoesEntityExist=function(c) if GONE==c then error("handle refers to an entity that no longer exists") end return true end,GetEntityCoords=function() return pos end,
 GetOffsetFromEntityInWorldCoords=function(c,o) return {x=pos.x+o.x,y=pos.y+o.y,z=pos.z+o.z} end,IsEntityInAir=function() return air end,IsEntityInWater=function() return water end,
 GetEntitySpeedVector=function() return v end,ApplyForceToEntityCenterOfMass=function(c,t,f) force=f end}
Vehicles={parts=function() return {7,Hash.joaat(TYRE)} end,setTyreGrip=function(c,g) if NOGRIP then error("no export") end if c==GONE then error("gone") end asked=(asked or 0)+1 if g==1 then held[c]=nil return true end
  for _,k in ipairs{"lf","rf","lm","rm","lr","rr"} do assert(g[k]>=0.05 and g[k]<=1,k) end if NOWHEELS then held[c]=nil return false end held[c]=g return true end}
held={} function grip() local g=held[CAR] for c in pairs(held) do assert(c==CAR or c==GONE,"only the car driven") end return g and (g.lf+g.rf+g.lr+g.rr)/4 or 1 end
Log={info=function(s) logs[#logs+1]=s end,error=function(s) logs[#logs+1]="E "..s end,warn=function(s) logs[#logs+1]="W "..s end}
UI={open=function() open=true end,close=function() open=false end,focus=function(b) foc=b end,send=function(d) for k,x in pairs(d) do sent[k]=x end end}
Commands={register=function(c) cmds[c.name]=c end} Events={on=function(n,f) ev[n]=f end} Timer={now=function() return clock end}
threads={}
Thread={spawn=function(f) co=coroutine.create(f) threads[#threads+1]=co end,sleep=function() coroutine.yield() end}
function step(n) for _=1,n or 1 do clock=clock+16 force=nil assert(coroutine.resume(co)) end end
function msg(d) ev["ui:message"](nil,d) end
""")
for f in ("config.lua", "settings.lua", "surfaces.lua", "tyres.lua", "model.lua", "client.lua"):
    C.execute(read(f))
C.execute(r"""
function server(d) d.server=d.server or "s1" d.v=d.v or 1 d.replaced=d.replaced or 0 d.values=d.values or {} ev["bogging:values"](nil,d) end
function spin(i) assert(coroutine.resume(threads[i])) end
step() assert(open and not foc)
spin(1) assert(last["bogging:hello"]) msg{act="ready"} assert(#sent.config.surfaces==11 and #sent.names==7 and not sent.focused and not sent.server and not sent.admin)
-- An admin's draft counts on their own car at once.
server{admin=true} assert(sent.server=="s1" and sent.admin) msg{act="kept",server="s2",edits={digSeconds=5}} assert(not next(sent.edits))
msg{act="kept",server="s1",edits={digSeconds=2,nonsense=4,stuckAt=99,stuckDrag=11,["liquidmud.grip"]=0.35}}
assert(sent.edits.digSeconds==2 and sent.edits["liquidmud.grip"]==0.35 and not sent.edits.stuckAt and not sent.edits.nonsense and not sent.edits.stuckDrag)
msg{act="set",changes={["liquidmud.grip"]=0.3}}
assert(cmds.bogging.key=="F4") cmds.bogging.run() assert(foc and sent.focused and not sent.debug)
step(12) assert(sent.state.surface=="wetmud" and sent.state.pool.deep==0 and not sent.state.water and not sent.state.pool.by)
WZ=1 step(20) assert(math.abs(sent.state.pool.deep-0.5)<1e-9 and sent.state.surface=="liquidmud" and sent.state.water and sent.state.names[1]:find("0.50 m of water"),sent.state.pool.deep)
WZ=9 step(20) assert(sent.state.pool.deep==0) WZ=nil PZ=0.7 step(20) assert(sent.state.pool.by=="probe" and math.abs(sent.state.pool.deep-0.2)<1e-9) PZ=nil WZ=1
gas=1 step(12) assert(sent.state.fitted=="extreme" and sent.state.tyreName=="tyre_mud_001" and sent.state.grip>0.4,sent.state.grip)
TYRE="tyre_preset_car_std_fukaru_001" step(800) assert(sent.state.fitted=="road" and sent.state.stuck and sent.state.surface=="liquidmud" and sent.state.names[1]:find("^deform_mud_wet"),sent.state.depth)
for _,k in ipairs{"gas","brake","along","slowing","wheels","frame","ground"} do assert(sent.state[k]~=nil,k) end
for _,k in ipairs{"wheels","slip","dig","crawl","climb","mudRate","timesDepth","timesMud","depthDrag","gripWant","dragWant"} do assert(sent.state.why[k],k) end
assert(grip()<0.3) v={x=0,y=1,z=0} step() assert(force and force.y<-10.9 and force.z==0,force and force.y)
v={x=0,y=0.1,z=0} step() assert(-force.y*0.016<=0.0501)
air=true step(12) assert(not force and sent.state.air) air=false
msg{act="free"} gas=0 v={x=0,y=0,z=0} step(12) assert(not sent.state.stuck and sent.state.depth<0.01)
brake=1 step(12) assert(sent.state.throttle==1 and sent.state.spin<0.2) step(300) assert(sent.state.spin>0.9) v={x=0,y=5,z=0} step(60) assert(sent.state.throttle==0 and sent.state.spin==0) brake=0
WZ=nil MAT=Hash.joaat("road_concrete") step(12) assert(sent.state.surface=="hard")
msg{act="set",changes={["hard.grip"]=0.5,nope=1,["dirt.grip"]=7}}
msg{act="leave"} assert(not foc and logs[#logs]:find("hard.grip=0.5",1,true) and not logs[#logs]:find("dirt"),logs[#logs])
cmds.bogging.run() msg{act="drop"} assert(not next(sent.edits)) step(60) assert(sent.state.ground.grip==1)
cmds.bogmark.run(nil,{words="a road"}) assert(logs[#logs]:find("mark: road_concrete %(hard%)"))
MAT=Hash.joaat("deform_mud_wet") step(200) assert(grip()<0.6) local n=asked step(140) assert(asked>=n+2 and asked<=n+3,"asked for a change, or once a second")
boat=true CAR=10 step(40) assert(grip()==1 and not sent.state.car and sent.state.other) boat=false CAR=9 step(60) assert(grip()<0.6 and sent.state.car)
NOWHEELS=true step(80) assert(sent.state.tyres=="gone" and grip()==1) NOWHEELS=nil step(80) assert(sent.state.tyres=="on" and grip()<0.6)
-- The left wheels in mud, the right ones on tarmac: each has its own.
MAT=function(at) return Hash.joaat(at.x<pos.x and "deform_mud_wet" or "road_concrete") end step(200) local g=held[CAR]
assert(g.lf<0.6 and g.lr==g.lf and g.lm==g.lf and g.rf>g.lf+0.2 and g.rr==g.rf and g.rm==g.rf,g.lf.." "..g.rf) step(12)
assert(sent.state.wheels[1].grip==g.lf and sent.state.wheels[2].grip==g.rf and sent.state.wheels[1].depth>=sent.state.wheels[2].depth and sent.state.names[2]=="road_concrete")
v={x=0,y=1,z=0} MAT=Hash.joaat("terrain_mud_soft") step(60)
local real=PAD.GetControlNormal PAD.GetControlNormal=function() error("number too small") end step(3) assert(logs[#logs]:find("^E bogging") and sent.state.error:find("too small") and grip()==1)
PAD.GetControlNormal=real step(12) assert(sent.state.car)
GONE=9 CAR=11 step(12) assert(sent.state.car and not logs[#logs]:find("^E"),logs[#logs]) CAR=9 GONE=11 step(12) assert(sent.state.car and not logs[#logs]:find("^E"),logs[#logs])
-- Types: stock leaves the car alone, own values multiply.
CARMODEL="aleutian" step(60) assert(grip()<0.6 and sent.state.kind=="suv" and sent.state.vehicle=="Aleutian")
msg{act="set",changes={["type.suv"]="stock"}} step(15) assert(grip()==1 and not force and sent.state.stock and sent.state.kind=="suv")
msg{act="set",changes={["type.suv"]="own",["t_suv.grip"]=0.5}} step(120) assert(sent.state.uses=="own" and math.abs(sent.state.ground.grip-0.7)<1e-9,sent.state.ground.grip)
msg{act="drop"} CAR=20 CARMODEL="bus" step(40) assert(sent.state.stock and sent.state.kind=="unlabelled") msg{act="set",changes={["type.unlabelled"]="shared"}} step(60) assert(sent.state.car and grip()<0.7) msg{act="drop"} step(20) assert(sent.state.stock)
msg{act="set",changes={addons="bus=suv"}} step(60) assert(sent.state.kind=="suv" and sent.state.car and grip()<0.7) msg{act="set",changes={addons=""}} step(20) assert(sent.state.stock and sent.state.kind=="unlabelled" and grip()==1) msg{act="drop"}
-- A type made in the panel takes any vehicle, and counts only while it has a name.
CAR=23 CARMODEL="aleutian" msg{act="set",changes={addons="aleutian=custom1",["name.custom1"]="Lifted",["type.custom1"]="own",["t_custom1.grip"]=0}} step(120) assert(sent.state.kind=="custom1" and sent.state.uses=="own" and sent.state.ground.grip==1)
msg{act="set",changes={["name.custom1"]=""}} step(60) assert(sent.state.kind=="suv" and sent.state.uses=="shared") msg{act="drop"} CAR=20 CARMODEL="bus" step(20)
CAR=21 CARMODEL="nosuchcar" step(40) assert(sent.state.stock and sent.state.vehicle=="Unknown model") CAR=22 CARMODEL="azure" step(40) assert(sent.state.other and not sent.state.stock) msg{act="drop"} CAR=9 CARMODEL="aleutian"
-- Rain softens the ground by its share, unless switched off.
step(60) local dry=sent.state.ground.grip ev["bogging:wet"](nil,{wet=1,byRain=1,rain=1,held=false,games=1}) step(30)
assert(math.abs(sent.state.pool.soaked-0.4)<1e-9 and sent.state.ground.grip<dry and sent.ground.wet==1) msg{act="set",changes={rain=0}} step(30) assert(sent.state.ground.grip==dry) msg{act="drop"} ev["bogging:wet"](nil,{wet=0,byRain=0,rain=0,held=false,games=1})
-- The rain reading, and the sky when there is none.
spin(2) assert(last["bogging:rain"][1]==0) RAIN=0.7 spin(2) assert(last["bogging:rain"][1]==0.7) RAIN=nil spin(2) assert(last["bogging:rain"][1]==0) SKY=Hash.joaat("THUNDER")-2^32|0 spin(2) assert(last["bogging:rain"][1]==1) RAIN=0/0 spin(2) assert(last["bogging:rain"][1]==1) RAIN=0 SKY=nil
-- Pushing, holding, freeing: an admin's only. A push takes the draft's place.
msg{act="set",changes={digSeconds=20}} msg{act="push",replace=true} assert(last["bogging:push"][1].digSeconds==20 and last["bogging:push"][2]==true)
server{admin=true,v=2,replaced=2,values={digSeconds=20}} assert(not next(sent.edits) and sent.live.digSeconds==20)
ev["bogging:loaded"](nil,1,{stuckAt=0.8,rule="own"}) assert(sent.edits.digSeconds==9 and sent.edits.stuckAt==0.8 and not sent.edits.rule) msg{act="hold",level=1} assert(last["bogging:hold"][1]==1)
-- A player: nothing to change under the server's rule, all but the rain's clock under their own.
server{admin=false,v=3,values={digSeconds=20}} assert(sent.edits.digSeconds==9) step(12) last={} msg{act="push"} msg{act="load",v=1} msg{act="hold",level=1} assert(not next(last)) msg{act="drop"}
msg{act="set",changes={digSeconds=3}} assert(not next(sent.edits)) sendv=nil
v={x=0,y=0,z=0} WZ=1 gas=1 step(1200) assert(sent.state.depth>0.3) local deep=sent.state.depth gas=0 msg{act="free"} step(12) assert(sent.state.depth>=deep-0.01,"a player can't free it") WZ=nil
server{admin=false,v=4,values={rule="own"}} msg{act="set",changes={digSeconds=3,soakMin=1,rule="server"}} server{admin=false,v=5,values={rule="own",stuckAt=0.8}} assert(sent.edits.digSeconds==3 and not sent.edits.soakMin and not sent.edits.rule and sent.told:find("unchanged"))
assert(last["bogging:has"][1]==5 and last["bogging:has"][2]==1) server{admin=false,v=6,replaced=6,values={rule="own"}} assert(not next(sent.edits) and sent.told:find("replaced") and last["bogging:has"][2]==0)
-- Replaced while away: kept values from before that push don't come back, later ones do.
msg{act="kept",server="s1",seen=5,edits={digSeconds=3}} assert(not next(sent.edits)) msg{act="kept",server="s1",seen=6,edits={digSeconds=3}} assert(sent.edits.digSeconds==3)
msg{act="nope"} msg("x") msg{act="set"} msg{act="debug",on=true} msg{act="leave"} assert(sent.debug and not foc) step(12) assert(sent.state.car)
msg{act="debug",on=false} incar=false step(3) assert(not force and grip()==1)
NOGRIP=true incar=true step(60) n=#logs step(60) assert(#logs==n and logs[n]:find("no export"),logs[n])
""")
C.execute("NEW=false open=false threads={}")
C.execute(read("client.lua"))
C.execute('assert(coroutine.resume(co)) assert(coroutine.status(co)=="dead" and not open and logs[#logs]:find("^W"))')

# The server, started again over the same storage.
S = lua54.LuaRuntime()
S.execute(JOAAT)
S.execute(r"""
store={} ADMIN={[1]=true} clock=0 out={} logs={}
local function ser(v) if type(v)=="table" then local o={} for k,x in pairs(v) do o[#o+1]="["..ser(k).."]="..ser(x) end return "{"..table.concat(o,",").."}" end return type(v)=="string" and ("%q"):format(v) or tostring(v) end
Storage={get=function(k) return store[k] end,set=function(k,v) assert(#k<=100 and k:match("^[%w_]+$") and type(v)=="string" and #v<=4096,"storage "..k) if FULL then error("disk full") end store[k]=v end}
Json={encode=ser,decode=function(s) return assert(load("return "..s))() end}
Permissions={has=function(p,o) assert(o=="command.bogging.admin") return ADMIN[p]==true end}
Players={name=function(p) return p==1 and ("x"):rep(63).."\u{e9}" or "P"..p end}
local function to(p,n,...) out[#out+1]={p=p,n=n,a={...}} end
Net={expose=function(n) exposed[n]=true end,toClient=to,broadcast=function(n,...) to("all",n,...) end}
Events={on=function(n,f) ev[n]=f end} Timer={now=function() return clock end}
Log={info=function(s) logs[#logs+1]=s end,warn=function(s) logs[#logs+1]="W "..s end,error=function(s) logs[#logs+1]="E "..s end}
Thread={spawn=function(f) co=coroutine.create(f) coroutine.resume(co) end,sleep=function() coroutine.yield() end}
function fire(n,p,...) assert(n:find("^player") or exposed[n],n) out={} ev[n]({source=p},...) return out end
function got(n,p) for i=#out,1,-1 do if out[i].n==n and (not p or out[i].p==p) then return table.unpack(out[i].a) end end end
function wait(ms) out={} for _=1,ms//2000 do clock=clock+2000 assert(coroutine.resume(co)) end end
""")
def boot():
    S.execute("ev={} exposed={} clock=0")
    for f in ("config.lua", "settings.lua", "server.lua"):
        S.execute(read(f))
boot()
S.execute(r"""
fire("bogging:hello",1) local d=got("bogging:values") assert(d.admin and d.v==0 and not next(d.values) and #d.server==16) id=d.server fire("bogging:hello",2) assert(not got("bogging:values").admin)
-- only admins, only what is allowed, all or nothing
fire("bogging:push",2,{digSeconds=20},false) assert(select(2,got("bogging:told",2)) and not got("bogging:values")) fire("bogging:hold",2,1) assert(not got("bogging:wet")) fire("bogging:load",2,1) assert(#out==0)
fire("bogging:push",1,{digSeconds=20,["hard.grip"]=9},false) assert(select(2,got("bogging:told",1)) and not got("bogging:values")) fire("bogging:push",1,{digSeconds=9},false) assert(got("bogging:told",1):find("Nothing") and not next(store.state and Json.decode(store.state) or {}))
fire("bogging:push",1,{digSeconds=20,["type.sedan"]="shared"},false) d=got("bogging:values",2) assert(d.v==1 and d.replaced==0 and d.values.digSeconds==20 and d.by==1 and not d.admin and got("bogging:values",1).admin and got("bogging:told",1)=="Push 1 sent to 2 players.")
fire("bogging:push",1,{},true) assert(got("bogging:values",2).replaced==2)
FULL=true fire("bogging:push",1,{digSeconds=30},false) assert(select(2,got("bogging:told",1)) and not got("bogging:values")) FULL=nil fire("bogging:hello",2) assert(got("bogging:values").v==2 and got("bogging:values").values.digSeconds==20)
fire("bogging:has",2,2,3) fire("bogging:look",2) d=got("bogging:look") assert(not d.list and not d.past and d.players==2) fire("bogging:look",1) d=got("bogging:look") assert(#d.list==2 and d.list[2].own==3 and #d.past==2 and utf8.len(d.past[1].by)==63 and d.past[2].first=="digSeconds")
-- rain: the middle reading, soaking and drying; a hold stands still while the rain's goes on
for p=1,3 do fire("bogging:rain",p,p==3 and 0 or 1) end wait(2000) assert(got("bogging:wet").rain==1 and got("bogging:wet").games==3)
for _=1,30 do for p=1,3 do fire("bogging:rain",p,1) end wait(10000) end d=got("bogging:wet") assert(math.abs(d.wet-1/3)<0.02,d.wet) fire("bogging:look",2) assert(#got("bogging:look").hour==5)
fire("bogging:hold",1,0) d=got("bogging:wet") assert(d.wet==0 and d.held and d.byRain>0.3) fire("bogging:hold",1,0/0) fire("bogging:hold",1,7) fire("bogging:rain",1,0/0) wait(600000) d=got("bogging:wet") assert(d.held and d.rain==0 and d.games==0 and d.byRain<0.2)
""")
boot()
S.execute(r"""
fire("bogging:hello",2) local d=got("bogging:values") assert(d.server==id and d.v==2 and d.replaced==2 and d.values.digSeconds==20 and d.values["type.sedan"]=="shared" and got("bogging:wet").held)
fire("bogging:hold",1,-1) d=got("bogging:wet") assert(not d.held and d.wet>0.05 and d.wet==d.byRain,d.wet)
-- everything changed fits, and only the last 8 pushes stay
local all={} for id,l in pairs(Settings.limits) do all[id]=l.min+(l.max-l.min)*0.3712345678 end for i=1,12 do all.digSeconds=2+i all.addons="bandito=suv,bus=van" fire("bogging:push",1,all,false) assert(got("bogging:values"),tostring(got("bogging:told"))) end
fire("bogging:look",1) assert(#got("bogging:look").past==8) fire("bogging:load",1,7) assert(select(2,got("bogging:loaded")).digSeconds==7) fire("bogging:load",1,6) assert(not got("bogging:loaded") and got("bogging:told")) assert(store.push_1_2)
""")
boot()
S.execute(r"""fire("bogging:hello",1) local d=got("bogging:values") assert(d.v==14 and d.values.digSeconds==14 and d.values.addons=="bandito=suv,bus=van") fire("player:dropped",0,1) fire("bogging:look",2) assert(got("bogging:look").players==0)
store.state="{" """)
boot()
S.execute(r"""assert(logs[#logs]:find("^E bogging: the saved")) fire("bogging:hello",1) assert(not next(got("bogging:values").values))""")
print("all passed")

extends RefCounted

# All positions are desktop pixels at the visible support point. Store only
# fractions of a single usable display so a custom rectangle survives changes.
const AREAS:=["整个工作区","下方 25%","下方 40%","下方 60%","自定义区域"]
const CUSTOM:=4
const Walker=preload("res://scripts/p16_pose.gd")
const OBSERVE:=1.08
const LIMIT:=5.9
const REST_MOUSE:=65.
var zone:=2
var custom:=Rect2(0.,.6,1.,.4)
var history:Array[Vector2]=[]
var pointer:=Vector2.INF
var replay:=Vector2.INF
var tracking:=false
var started:=Vector2.ZERO
var previous:=Vector2.ZERO
var fast:=0.
var follow_age:=0.
var mouse_cool:=0.
var visits:=0
var considered:=0
var airborne:=0
var last_score:=-INF
var seek_rest:=false

func set_custom(value: Rect2) -> bool:
    if not value.is_finite() or not value.has_area(): return false
    value=value.intersection(Rect2(0.,0.,1.,1.))
    if not value.has_area(): return false
    custom=value
    return true

func rectangle(area: Rect2i) -> Rect2i:
    if not area.has_area(): return area
    if zone==CUSTOM:
        var left:=Vector2i((custom.position*Vector2(area.size)).round())
        var right:=Vector2i((custom.end*Vector2(area.size)).round())
        return Rect2i(area.position+left,(right-left).max(Vector2i.ONE)).intersection(area)
    var h:=maxi(1,roundi(area.size.y*[1.,.25,.40,.60][zone]))
    return Rect2i(area.position.x,area.end.y-h,area.size.x,h)

func remember(goal: Vector2) -> void:
    history.push_front(goal)
    if history.size()>6: history.pop_back()
    visits+=1

func on_ground(s) -> bool:
    return s.region.end.y>=s.floor_y-.5

func can_fly(p) -> bool:
    return p.nav.flags.swim

func sample(p) -> void:
    if p.dev and replay.is_finite(): pointer=replay
    else: pointer=DisplayServer.mouse_get_position()

func near_cursor(a: Vector2,b: Vector2,s) -> bool:
    if not pointer.is_finite() or not s.area.has_point(Vector2i(pointer)): return false
    # Even when pointing at a shoe or a hair tip, leave a buffer. Do not
    # reserve a window or change the native click-through polygon to do this.
    var margin:Vector2=Vector2(.394,.838)*s.edge
    var box:=Rect2(pointer-Vector2(margin.x,s.edge*.025),Vector2(margin.x*2.,margin.y+s.edge*.025))
    return box.has_point(a) or box.has_point(b) or box.intersects(Rect2(a,b-a).abs(),true)

func eligible(p,n) -> bool:
    return n.flags.mouse and n.inactive>=45. and p.brain.curiosity>=61. and mouse_cool<=0. and \
        n.surface.area.has_point(Vector2i(pointer)) and not tracking

func watch() -> void:
    tracking=true
    started=pointer
    previous=pointer
    fast=0.
    follow_age=0.

func end_watch() -> void:
    if tracking: mouse_cool=REST_MOUSE
    tracking=false

func lost(p,n,dt: float) -> bool:
    follow_age+=dt
    var s=n.surface
    var d:=pointer.distance_to(previous)
    previous=pointer
    fast=maxf(0.,fast+(dt if d>dt*s.edge*1.05 else -dt*.7))
    if follow_age>=LIMIT or fast>.15 or not s.area.has_point(Vector2i(pointer)): return true
    if started.distance_to(pointer)>.36*s.edge: return true
    var here:Vector2=s.point(p)
    return near_cursor(here,n.target if n.target!=Vector2.ZERO else here,s)

func approach(p,n) -> float:
    var s=n.surface
    var here:Vector2=s.point(p)
    if not on_ground(s) or not s.on_floor(p) or not n.flags.walk: return here.x
    if pointer.y<here.y-s.edge*.88: return here.x
    var dir:=signf(pointer.x-here.x)
    # Aim beside the cursor on the near side. A short target is allowed
    # only if the turn and final planted step both fit in the observation.
    var gap:float=s.edge*.5875
    var x:float=pointer.x-dir*gap
    var delta:=absf(x-here.x)
    var angle:=absf(angle_difference(p.pivot.rotation.y,dir*PI*.5))
    var seconds:=Walker.travel_time(Walker.Clip.WALK,delta*p.camera.size/s.edge)
    if angle>.002: seconds+=Walker.travel_time(Walker.Clip.TURN,angle)
    seconds+=.12 # two frame boundaries and settling
    if seconds+maxf(OBSERVE,follow_age)>LIMIT or delta<s.edge*.055: return here.x
    if dir*(x-here.x)<=0. or x<s.low or x>s.high or near_cursor(here,Vector2(x,here.y),s): return here.x
    return x

func decide(p,n) -> String:
    var b=p.brain
    var rng=n.rng
    var tired:=maxf(100.-b.energy,b.sleepiness)
    if n.flags.sit and n.rest_cool<=0. and rng.randf()<.04+.68*pow(tired*.01,1.55):
        if n.flags.walk and b.sleepiness>52. and b.energy>18. and rng.randf()<.56: return "nest"
        return "rest"
    if eligible(p,n) and rng.randf()<.03+.001*b.curiosity+.0006*b.boredom: return "observe"
    var move:float=.12+.0026*b.energy+.0021*b.mood+.0023*b.curiosity+.0026*b.boredom-.0018*b.sleepiness
    if rng.randf()>clampf(move,.06,.91):
        if b.mood>=65. and rng.randf()<.22: return "wag"
        return ""
    if can_fly(p) and rng.randf()<.08+.0016*b.energy+.0013*b.curiosity: return "air"
    if n.flags.run and b.energy>=62. and b.mood>=55. and rng.randf()<(.12 if n.flags.walk else .45): return "run"
    return "walk" if n.flags.walk else ""

func choose(p,n,kind: String,direction:=0.) -> Vector2:
    var s=n.surface
    var here:Vector2=s.point(p)
    var air:=kind in ["air","hover"]
    if air and not can_fly(p): return here
    if not air and not on_ground(s): return here
    var base:float=s.region.end.y
    var headroom:float=ceilf(s.edge*.012)
    var height:=maxf(0.,base-s.roof-headroom)
    if air and height<.045*s.edge: return here
    var span:=maxf(1.,s.high-s.low)
    var rng=n.rng
    var b=p.brain
    var pace:float=.21+.0014*b.energy+.001*b.boredom+.0005*b.curiosity-.001*b.sleepiness
    var max_step:float=s.edge*(.70 if kind=="run" else (1.24 if air else 1.12))
    var goal:=here
    last_score=-INF
    # Stratify the horizontal samples across the reachable neighbourhood.
    # This avoids choosing the centre again when the monitor is very wide.
    var left:=maxf(s.low,here.x-max_step)
    var right:=minf(s.high,here.x+max_step)
    if left>=right:
        left=s.clamp_x(here.x)
        right=left
    for i in 28:
        var x:=lerpf(left,right,(i+rng.randf())/28.)
        var y:=base
        if air:
            y=base-maxf(minf(height,s.edge*.065),height*rng.randf_range(.28,1.))
            if kind=="hover": x=s.clamp_x(here.x)
        var point:=Vector2(x,y)
        var d:=point.distance_to(here)
        considered+=1
        if direction!=0. and (x-here.x)*direction<s.edge*.14: continue
        if y<s.roof or x<s.low or x>s.high or d<minf((.045 if air else .085)*s.edge,span*.15): continue
        if air and d>max_step and s.region.has_point(here): continue
        if near_cursor(here,point,s): continue
        var novelty:=1.
        for old in history: novelty=minf(novelty,old.distance_to(point)/maxf(1.,s.edge*.41))
        var side:=absf(2.*(x-s.low)/span-1.)
        var ideal:=maxf(1.,minf(span*pace,max_step*(.49 if air and b.mood>65. else .68)))
        if kind=="nest": ideal=minf(ideal,s.edge*.32)
        var score:float=rng.randf_range(0.,.66)
        score-=minf(2.,absf(d-ideal)/ideal)*(.78+.004*b.sleepiness)
        score+=sin(p.pivot.rotation.y)*signf(x-here.x)*.21
        score+=novelty*(.56+.006*b.curiosity)
        score+=side*(.84 if kind!="nest" else 1.06)
        score-=.34*smoothstep(.92,1.,side)
        score+=.30*(y-s.region.position.y)/s.region.size.y
        if pointer.is_finite(): score+=minf(1.,point.distance_to(pointer)/s.edge)*.18
        if n.same_side>=2 and signf(x-here.x)==n.last_direction: score-=.62
        if score>last_score:
            last_score=score
            goal=point
    return goal

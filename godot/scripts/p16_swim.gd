extends RefCounted

# One controller per pet. n.stage arbitrates ownership with walking, physics
# and input. Only this controller places the window during an active swim.
enum Part { START, RISE, LOOP, TURN, HOVER, DESCEND, LAND }
const NAMES:=["SwimStart","SwimRise","SwimLoop","SwimTurn","SwimHover","SwimDescend","SwimLand"]
const LABELS:=["蓄力起跳","向上游动","游泳","水中转身","悬停","游回地面","轻柔落地"]
var part:=Part.START
var cycle:=0.
var stroke:=0.
var lift:=0.
var prepare:=0.
var bend:=0.
var trail:=0.
var bank:=0.
var fade:=0.
var origin:=Vector2.ZERO
var destination:=Vector2.ZERO
var finish:=Vector2.ZERO
var start_angle:=0.
var angle:=0.
var speed:=0.
var reverse:=false
var fast:=false
var floating_only:=false
var align_on_arrival:=false
var turns:=0
var landings:=0
var period:=1.
var from_stroke:=0.
var from_lift:=0.
var from_prepare:=0.
var from_bend:=0.

func label() -> String:
    return LABELS[part]

# Small anticipatory glances in the face's local axes. The eyes lead the
# body at a turn and relax to centre before the feet touch the floor.
func glance(elapsed: float) -> Vector2:
    var t:=clampf(elapsed/period,0.,1.)
    match part:
        Part.START: return Vector2(.20*sin(angle),-.33)*smoothstep(.19,.86,t)
        Part.RISE: return Vector2(.20*sin(angle),-.33)*(1.-smoothstep(.08,.95,t))
        Part.TURN:
            var w:=smoothstep(0.,.16,t)*(1.-smoothstep(.34,.82,t))
            return Vector2(.50*signf(angle_difference(start_angle,angle)),-.08)*w
        Part.HOVER: return Vector2(-.17*sin(angle),.13)*pow(sin(t*PI),2.)
        Part.DESCEND: return Vector2(0.,.38)*smoothstep(0.,.23,t)*(1.-smoothstep(.56,.98,t))
    return Vector2.ZERO

func set_part(p,n,id: Part,goal: Vector2,seconds: float) -> void:
    part=id
    origin=n.surface.point(p)
    finish=goal
    start_angle=p.pivot.rotation.y
    from_stroke=stroke
    from_lift=lift
    from_prepare=prepare
    from_bend=bend
    period=maxf(.05,seconds)
    n.elapsed=0.
    n.timer=period
    n.target=destination if part in [Part.START,Part.RISE,Part.TURN] else finish
    p.update_title()

func face(dx: float,current: float) -> float:
    if absf(dx)<5.: return current
    return deg_to_rad(68.)*signf(dx)

func begin(p,n,kind: String,goal: Vector2) -> void:
    var s=n.surface
    var here:Vector2=s.point(p)
    var floor_start:bool=s.on_floor(p)
    var dx:=goal.x-here.x
    floating_only=kind=="hover"
    align_on_arrival=true
    reverse=not floating_only and (kind=="turn" or (kind=="air" and n.rng.randf()<.36))
    fast=kind=="fast" or (not n.forced and p.brain.energy>70. and p.brain.mood>62. and n.rng.randf()<.22)
    speed=(246. if fast else 153.)*s.edge/640.
    angle=face(dx,p.pivot.rotation.y)
    destination=goal
    n.roam.airborne+=1
    n.change(p,n.Phase.SWIM)
    p.body.stop(p.body.position)
    p.brain.boredom=maxf(0.,p.brain.boredom-8.)
    cycle=0.
    lift=0.
    stroke=0.
    bend=0.
    trail=0.
    bank=0.
    prepare=0.
    fade=1.
    if floor_start:
        n.ground(p)
        set_part(p,n,Part.START,s.point(p),.62)
    elif absf(angle_difference(p.pivot.rotation.y,angle))>.42:
        turn(p,n)
    else: cruise(p,n)

func rise(p,n) -> void:
    p.body.stop(p.body.position)
    var start:Vector2=n.surface.point(p)
    var aim:=destination
    if not floating_only:
        aim.x=start.x+clampf((destination.x-start.x)*.14,-.095*n.surface.edge,.095*n.surface.edge)
        aim.y=maxf(destination.y,start.y-.20*n.surface.edge)
    var duration:=maxf(.74,start.distance_to(aim)/(.75*speed))
    duration=maxf(duration,absf(angle_difference(p.pivot.rotation.y,angle))/2.0)
    set_part(p,n,Part.RISE,aim,duration)

func cruise(p,n) -> void:
    var here:Vector2=n.surface.point(p)
    var d:=here.distance_to(destination)
    if d<3.:
        hover(p,n)
        return
    set_part(p,n,Part.LOOP,destination,maxf(.61,d/(.75*speed)))

func turn(p,n) -> void:
    var here:Vector2=n.surface.point(p)
    angle=face(destination.x-here.x,p.pivot.rotation.y)
    turns+=1
    var duration:=.48+absf(angle_difference(p.pivot.rotation.y,angle))*.43
    set_part(p,n,Part.TURN,here,duration)

func hover(p,n) -> void:
    n.roam.remember(n.surface.point(p))
    if not n.roam.on_ground(n.surface): n.schedule(p)
    set_part(p,n,Part.HOVER,n.surface.point(p),n.rng.randf_range(1.8,3.1))

func descend(p,n,explicit:=false) -> void:
    var s=n.surface
    var here:Vector2=s.point(p)
    var landing:=Vector2(here.x,s.floor_y)
    if not explicit and n.roam.near_cursor(here,landing,s):
        for dx in [-.50,.50,-.78,.78]:
            var candidate:=Vector2(s.clamp_x(here.x+dx*s.edge),s.floor_y)
            if not n.roam.near_cursor(here,candidate,s):
                landing=candidate
                break
        if n.roam.near_cursor(here,landing,s):
            if n.swimming(): set_part(p,n,Part.HOVER,here,1.4)
            else: n.cooldown=.65
            return
    if not n.swimming():
        align_on_arrival=false # Settling a user drag preserves the user's yaw.
        n.change(p,n.Phase.SWIM)
        lift=0.
        stroke=0.
        bend=0.
        prepare=0.
        fade=1.
    p.body.stop(p.body.position)
    reverse=false
    destination=landing
    angle=p.pivot.rotation.y
    speed=166.*s.edge/640.
    set_part(p,n,Part.DESCEND,landing,maxf(.72,here.distance_to(landing)/(.75*speed)))

# Quarter-duration acceleration ramps meet a constant-speed middle half.
static func progress(t: float) -> float:
    if t<.25: return t*t/.375
    if t>.75: return 1.-(1.-t)*(1.-t)/.375
    return (t-.125)/.75

func move_to(p,n,point: Vector2) -> void:
    # The reference plane stays at the neutral sole while fins and feet
    # move relative to it. Ground support takes over after contact.
    p.body.position=point-n.surface.anchor
    p.body.constrain()
    p._place()

func advance(p,n,dt: float) -> void:
    var t:=clampf(n.elapsed/period,0.,1.)
    var u:=smoothstep(0.,1.,t)
    var envelope:=sin(t*PI)
    var scale:float=n.surface.edge/640.
    var s=n.surface
    var point:=origin.lerp(finish,progress(t))
    cycle+=dt*TAU*lerpf(.42,1.18 if fast else .87,stroke)
    prepare=0.
    trail=0.
    bank=0.
    bend=0.
    match part:
        Part.START:
            bend=smoothstep(0.,.60,t)*(1.-smoothstep(.60,1.,t))
            prepare=smoothstep(0.,.62,t)
        Part.RISE:
            prepare=1.-u
            lift=smoothstep(0.,.82,t)
            stroke=u*(.22 if floating_only else .83)
            if absf(angle_difference(p.pivot.rotation.y,angle))>.0001:
                p._turn_view(lerp_angle(start_angle,angle,u))
        Part.LOOP:
            lift=lerpf(from_lift,1.,smoothstep(0.,.32,t))
            stroke=lerpf(from_stroke,1.,smoothstep(0.,.28,t))*(1.-.86*smoothstep(.68,1.,t))
            if absf(angle_difference(p.pivot.rotation.y,angle))>.0001:
                p._turn_view(lerp_angle(start_angle,angle,smoothstep(0.,.54,t)))
            var bob:=scale*envelope*envelope*(4.3*sin(cycle-.35)-8.5)
            point.y=maxf(minf(origin.y,s.roof+1.),point.y+bob)
        Part.TURN:
            lift=lerpf(from_lift,1.,u)
            stroke=lerpf(from_stroke,.08,u)
            bank=signf(angle_difference(start_angle,angle))*envelope*envelope
            p._turn_view(lerp_angle(start_angle,angle,u))
            point.y-=scale*5.2*envelope*envelope
        Part.HOVER:
            lift=1.
            if align_on_arrival and absf(p.pivot.rotation.y)>.00001:
                var seconds:=minf(period,.44+.63*absf(angle_difference(start_angle,0.)))
                p._turn_view(lerp_angle(start_angle,0.,smoothstep(0.,seconds,n.elapsed)))
            stroke=lerpf(from_stroke,0.,smoothstep(0.,.34,t))
            point.y+=scale*5.7*sin(t*TAU)*envelope
        Part.DESCEND:
            var unfold:=1.-smoothstep(.42,.94,t)
            lift=lerpf(from_lift,1.,smoothstep(0.,.24,t))*unfold
            stroke=lerpf(from_stroke,.29,smoothstep(0.,.36,t))*unfold
            bend=from_bend*(1.-smoothstep(0.,.21,t))
            prepare=from_prepare*(1.-smoothstep(0.,.31,t))
            trail=.42*smoothstep(.67,1.,t)
        Part.LAND:
            bend=.72*smoothstep(0.,.28,t)*(1.-smoothstep(.28,.95,t))
            trail=.42*(1.-u)+.55*envelope*envelope
    if part in [Part.LOOP,Part.TURN,Part.HOVER]:
        point.y=clampf(point.y,minf(origin.y,s.roof),maxf(origin.y,s.region.end.y-4.*scale))
    if part not in [Part.START,Part.LAND]: move_to(p,n,point)
    if t<1.: return
    match part:
        Part.START: rise(p,n)
        Part.RISE,Part.TURN: cruise(p,n)
        Part.LOOP:
            if reverse:
                reverse=false
                var here:Vector2=s.point(p)
                var back:Vector2=n.roam.choose(p,n,"air",-signf(sin(angle)))
                if absf(here.x-back.x)>s.edge*.14:
                    n.roam.remember(here)
                    destination=back
                    turn(p,n)
                    return
            hover(p,n)
        Part.HOVER:
            if n.roam.on_ground(s): descend(p,n,n.forced)
            elif p.brain.enabled and n.flags.swim and not n.full:
                if n.wait>0.:
                    set_part(p,n,Part.HOVER,s.point(p),2.6)
                    return
                n.schedule(p)
                var next:Vector2=n.roam.choose(p,n,"air")
                if next!=s.point(p):
                    destination=next
                    turn(p,n)
                else: set_part(p,n,Part.HOVER,s.point(p),2.)
            else: n.finish(p)
        Part.DESCEND:
            n.ground(p)
            set_part(p,n,Part.LAND,s.point(p),.57)
        Part.LAND:
            landings+=1
            fade=0.
            if align_on_arrival: n.face_front(p)
            else: n.finish(p)

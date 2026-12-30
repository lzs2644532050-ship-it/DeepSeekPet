extends RefCounted

const Pose=preload("res://scripts/p15_pose.gd")
const Brain=preload("res://scripts/p13_brain.gd")
const C=Pose.Clip
const Act=Brain.Act
const Surface=preload("res://scripts/p16_surface.gd")
const Swimming=preload("res://scripts/p16_swim.gd")
const Roam=preload("res://scripts/p16_roaming.gd")
enum Mode { FIXED, TASKBAR, FREE }
enum Phase { IDLE, DESCEND, LOOK, TURN, GO, STOP, WATCH, SIT, REST, DOZE, SLEEP, WAKE, RISE, OBSERVE, SWIM, FRONT }
enum Arrival { FINISH, STOP, GREET }
const LABELS:=["原地","任务栏","自由活动"]
const ACTIONS:=["待机","返回地面","看向目标","转向","前进","收步","张望","坐下","休息","打瞌睡","坐姿睡眠","睡醒伸展","起身","观察鼠标","空中游泳","转回正面"]
const TEST:=["向左走","向右走","小跑","屏幕边缘","坐下","休息晃脚","入睡","唤醒","新目标","返回任务栏","观察鼠标","游泳","悬停","降落","空中转向","快速游泳"]
const FLAGS:=["walk","run","sit","fullscreen","mouse","swim","bubbles"]
const CAPTIONS:=["自主行走","自主小跑","自主坐下","全屏时暂停移动","靠近鼠标","空中游泳","气泡特效"]
var flags:={"walk":true,"run":true,"sit":true,"fullscreen":false,"mouse":true,"swim":true,"bubbles":true}
var swim:=Swimming.new()
var roam:=Roam.new()
var mode:=Mode.FIXED
var stage:=Phase.IDLE
var surface:=Surface.new()
var rng:=RandomNumberGenerator.new()
var target:=Vector2.ZERO
var velocity:=Vector2.ZERO
var previous:=Vector2.ZERO
var home:=Vector2i.ZERO
var saved_home:=false
var cooldown:=0.
var after_drag:=false
var after_spin:=false
var inactive:=0.
var wait:=0.
var timer:=0.
var elapsed:=0.
var origin:=Vector2.ZERO
var goal_run:=false
var intent:=""
var pending:=""
var after_landing:=-1
var arrival:=Arrival.FINISH
var show_debug:=false
var test_index:=0
var full:=false
var forced:=false
var note:=""
var rest_cool:=0.
var clock:=0.
var trips:=0
var runs:=0
var arrivals:=0
var last_direction:=0
var same_side:=0
var wake_at:=0.
var sleep_after_rest:=false

func initialize(p) -> void:
    if p.dev: rng.seed=160016
    else: rng.randomize()
    schedule(p)
    previous=p.body.position

func work_rect(p) -> Rect2i:
    return roam.rectangle(p.body.area) if mode==Mode.FREE else p.body.area

func schedule(p) -> void:
    wait=rng.randf_range(45.,120.)*[1.6,1.,.62][p.brain.level]

func set_mode(p,id: int) -> void:
    if stage not in [Phase.SIT,Phase.REST,Phase.DOZE,Phase.SLEEP,Phase.WAKE,Phase.RISE]:
        cancel(p,0.)
    mode=id as Mode
    roam.history.clear()
    note=""
    schedule(p)
    p.surface_refresh()
    p._changed()

func moving() -> bool:
    return stage in [Phase.DESCEND,Phase.LOOK,Phase.TURN,Phase.GO,Phase.OBSERVE,Phase.SWIM,Phase.FRONT] or roam.tracking

func swimming() -> bool:
    return stage==Phase.SWIM

func label() -> String:
    return swim.label() if swimming() else ACTIONS[stage]

func active() -> bool:
    return stage!=Phase.IDLE or pending!=""

func change(p,id: Phase,delay:=0.) -> void:
    stage=id
    timer=delay
    elapsed=0.
    p.update_title()

func cancel(p,delay:=2.) -> void:
    if stage in [Phase.TURN,Phase.GO,Phase.FRONT] and p.current_clip in [C.TURN,C.WALK,C.RUN]:
        p._interrupt()
    if stage in [Phase.LOOK,Phase.WATCH] and p.owner_priority==Brain.Priority.AUTO: p._fade_out()
    if stage in [Phase.DESCEND,Phase.SWIM]: p._changed()
    roam.end_watch()
    roam.seek_rest=false
    pending=""
    after_landing=-1
    arrival=Arrival.FINISH
    intent=""
    forced=false
    sleep_after_rest=false
    cooldown=delay
    target=Vector2.ZERO
    velocity=Vector2.ZERO
    change(p,Phase.IDLE)

func finish(p) -> void:
    roam.end_watch()
    roam.seek_rest=false
    forced=false
    intent=""
    target=Vector2.ZERO
    change(p,Phase.IDLE)
    schedule(p)
    p._changed()
    var queued:=after_landing
    after_landing=-1
    if queued>=0 and surface.on_floor(p): p.play_stage(queued)

func descend(p,then: String) -> void:
    var start:=surface.point(p)
    origin=start
    target=Vector2(start.x,surface.floor_y)
    intent=then
    p.body.grounded=false
    change(p,Phase.DESCEND,clampf(absf(start.y-target.y)/maxf(200.,surface.edge*.8),.32,1.65))

func ground(p) -> void:
    p.body.grounded=true
    p.body.constrain()
    p._place()

func can_move(p) -> bool:
    return p.current_clip<0 and not p.motion.moving() and p.posture==&"" and not p._busy()

func opportunity(p) -> String:
    var b=p.brain
    var tired:=maxf(100.-b.energy,b.sleepiness)
    if flags.sit and rest_cool<=0. and rng.randf()<.07+.49*tired/100.: return "rest"
    if rng.randf()>.43+.002*b.energy+.003*b.boredom: return ""
    if flags.run and b.energy>=62. and b.mood>=55. and rng.randf()<(.11 if flags.walk else .40):
        return "run"
    return "walk" if flags.walk else ""

func destination(p,kind: String) -> float:
    var x:=surface.point(p).x
    var dist:=surface.high-surface.low
    if dist<surface.edge*.05: return x
    var dir:=1 if rng.randf()>.5 else -1
    if same_side>=2: dir=-last_direction
    var travel:=dist*rng.randf_range(.10,.35)
    if kind=="run": travel=minf(travel,surface.edge*.70)
    if absf(surface.clamp_x(x+dir*travel)-x)<minf(travel*.7,surface.edge*.14):
        dir=-dir
    if kind=="left": dir=-1
    if kind=="right": dir=1
    if kind=="edge":
        return surface.high if x<surface.region.get_center().x else surface.low
    return surface.clamp_x(x+dir*travel)

func record_direction(dx: float) -> void:
    var side:=signi(int(dx))
    same_side=same_side+1 if last_direction==side else 1
    last_direction=side

func route(p,x: float,run: bool) -> void:
    var here:=surface.point(p)
    var dx:=x-here.x
    if absf(dx)<maxf(5.,surface.edge*.028):
        finish(p)
        return
    target=Vector2(x,surface.floor_y)
    goal_run=run
    trips+=1
    if run: runs+=1
    record_direction(dx)
    p.brain.boredom=maxf(0.,p.brain.boredom-9.)
    if roam.tracking: stride(p) # The observation already supplied the look-ahead.
    else: change(p,Phase.LOOK,.46)

func stride(p) -> void:
    var dx:=target.x-surface.point(p).x
    if absf(dx)<2. or not surface.on_floor(p):
        finish(p)
        return
    var yaw:=angle_difference(p.pivot.rotation.y,signf(dx)*PI*.5)
    if absf(yaw)>.002:
        change(p,Phase.TURN)
        p.nav_gait(C.TURN,yaw)
    else:
        var distance:float=absf(dx)*p.camera.size/p.window.size.y
        change(p,Phase.GO)
        p.nav_gait(C.RUN if goal_run else C.WALK,distance)

# Close the route with a planted turn. A standalone user rotation never
# enters this state. Stop tracking before turning so the cursor is free.
func face_front(p,then:=Arrival.FINISH) -> void:
    arrival=then
    roam.end_watch()
    target=Vector2.ZERO
    var yaw:=angle_difference(p.pivot.rotation.y,0.)
    if absf(yaw)<.002 or after_landing>=0:
        arrived(p)
        return
    change(p,Phase.FRONT)
    p.nav_gait(C.TURN,yaw)

func arrived(p) -> void:
    var next:=arrival
    arrival=Arrival.FINISH
    match next:
        Arrival.STOP: change(p,Phase.STOP,.48)
        Arrival.GREET: end_observation(p,true)
        _: finish(p)

func begin_rest(p,sleeping: bool) -> void:
    sleep_after_rest=sleeping
    if sleeping: p.manual_sleep=forced
    if p.current_clip==C.SIT:
        if sleeping:
            change(p,Phase.DOZE)
            p.nav_clip(C.DOZE)
        else: start_seated(p)
        return
    if sleeping and not flags.sit and not forced:
        p._play(Act.SLEEP,Brain.Priority.AUTO)
        finish(p)
        return
    change(p,Phase.SIT)
    p.nav_clip(C.DOWN)

func start_seated(p) -> void:
    change(p,Phase.REST,rng.randf_range(8.,19.))
    p.walker.swing_time=0.

func request(p,kind: String) -> void:
    if p.idle_paused or p.gesture!=MOUSE_BUTTON_NONE: return
    if kind in ["air","hover","turn","fast","land","observe"] and (not p.dev or mode!=Mode.FREE): return
    if swimming() and kind in ["land","return"]:
        forced=true
        if swim.part not in [Swimming.Part.DESCEND,Swimming.Part.LAND]: swim.descend(p,self,true)
        return
    cancel(p,0.)
    if kind=="wake":
        if p.sleeping_sit(): p._sleep_switch()
        elif p.action.kind==p.Activity.Kind.SLEEP: p._wake()
        inactive=0.
        return
    if p.sleeping_sit() or p.action.kind==p.Activity.Kind.SLEEP:
        note="先叫醒再移动"
        return
    forced=true
    pending=kind
    p._fade_out()
    if p.current_clip in [C.WALK,C.RUN,C.TURN]: p._interrupt()

func start(p,kind: String) -> void:
    if kind.is_empty():
        finish(p)
        return
    if mode==Mode.FREE and kind in ["air","hover","turn","fast"]:
        start_air(p,kind)
        return
    if kind=="land": kind="return"
    if kind=="return" and mode==Mode.FREE and flags.swim and not surface.on_floor(p):
        swim.descend(p,self,true)
        return
    if mode==Mode.FREE and kind!="return" and not roam.on_ground(surface):
        note="区域未包含地面，请更换范围或返回任务栏。"
        finish(p)
        return
    if not surface.on_floor(p):
        descend(p,kind)
        return
    ground(p)
    match kind:
        "return": finish(p)
        "rest","sit","sleep": begin_rest(p,kind=="sleep")
        "observe":
            roam.watch()
            change(p,Phase.OBSERVE,Roam.OBSERVE)
        "wag":
            p._play(Act.WAG,Brain.Priority.AUTO)
            finish(p)
        _:
            if mode==Mode.FREE and kind in ["new","run","walk","nest"]:
                var point:=roam.choose(p,self,kind)
                roam.seek_rest=kind=="nest"
                if roam.seek_rest and absf(point.x-surface.point(p).x)<surface.edge*.028:
                    begin_rest(p,false)
                else: route(p,point.x,kind=="run")
            else: route(p,destination(p,kind),kind=="run")

func start_air(p,kind: String) -> void:
    if not roam.can_fly(p) or not can_move(p):
        finish(p)
        return
    var next:=roam.choose(p,self,"hover" if kind=="hover" else "air")
    if next==surface.point(p):
        note="可用高度不足或路径经过鼠标，请改选更大的活动区域。"
        finish(p)
        return
    swim.begin(p,self,kind,next)

func end_observation(p,react: bool) -> void:
    if stage in [Phase.TURN,Phase.GO]: p._interrupt()
    roam.end_watch()
    if react and p.current_clip<0:
        var action:=Act.CURIOUS if rng.randf()<.6 else Act.WAVE
        if p._play(action,Brain.Priority.AUTO): p.brain.record(action,true)
    finish(p)

func tick(p,dt: float) -> void:
    var step:float=dt*p.SPEEDS[p.speed]
    velocity=(p.body.position-previous)/maxf(dt,.00001)
    previous=p.body.position
    if p.idle_paused or p.selecting or p.detail or p.pose_index!=0: return
    # Manual sleep can live in either the standing motion or a P15 seat
    # clip, outside the navigation sequence. Account for it exactly once.
    # Opening settings blocks decisions, but the sleeper still rests.
    if p.braking<=0. and (p.sleeping_sit() or p.motion.current()==Act.SLEEP) and \
        (p.menu.visible or not active()):
        p.brain.advance(step,Act.DOZE if p.current_clip==C.DOZE else Act.SLEEP,false)
        return
    if p.menu.visible: return
    if p.gesture!=MOUSE_BUTTON_NONE or p.angular_velocity!=0. or p._busy(): return
    if after_drag or after_spin:
        cooldown=rng.randf_range(3.,8.) if after_drag else 2.5
        after_drag=false
        after_spin=false
    cooldown=maxf(0.,cooldown-dt)
    roam.mouse_cool=maxf(0.,roam.mouse_cool-dt)
    if mode==Mode.FREE: roam.sample(p)
    if mode==Mode.FIXED and not active():
        p.base_idle(dt)
        return
    if not p.surface_ready(): return
    clock+=step
    inactive+=step
    rest_cool=maxf(0.,rest_cool-step)
    if full and not forced:
        if moving(): cancel(p)
        if stage==Phase.IDLE:
            p.base_idle(dt)
            return
    if p.braking>0.: return
    if roam.tracking and roam.lost(p,self,dt):
        end_observation(p,false)
        return
    if mode==Mode.FREE and not forced and stage in [Phase.LOOK,Phase.TURN,Phase.GO,Phase.SWIM]:
        if roam.near_cursor(surface.point(p),target,surface):
            cancel(p,4.)
            schedule(p)
            return
    if not pending.is_empty():
        if p.current_clip==C.SIT:
            if pending in ["sit","sleep","rest"]:
                var now:=pending
                pending=""
                begin_rest(p,now=="sleep")
            else: p.nav_clip(C.UP)
            return
        if not can_move(p): return
        var next:=pending
        pending=""
        start(p,next)
        return
    if stage==Phase.IDLE:
        idle(p,dt,step)
        return
    elapsed+=dt
    timer-=dt
    advance(p,dt,step)

func idle(p,dt: float,step: float) -> void:
    if mode==Mode.FREE and not roam.on_ground(surface):
        if flags.swim and p.brain.enabled and cooldown<=0. and can_move(p):
            wait-=step
            if wait<=0.:
                schedule(p)
                start_air(p,"air")
        p.brain.advance(step,p.motion.current(),false)
        return
    if p.current_clip in [C.SIT,C.SLEEP] and cooldown<=0. and not surface.on_floor(p):
        descend(p,"return")
        return
    if p.current_clip>=0 or p.motion.current()==Act.SLEEP:
        p.base_idle(dt)
        return
    if p.owner_priority>=Brain.Priority.REQUIRED or p.posture!=&"":
        p.base_idle(dt)
        return
    if cooldown>0.:
        p.brain.advance(step,p.motion.current(),p._watching())
        return
    if not surface.on_floor(p):
        p._fade_out()
        if mode==Mode.FREE and flags.swim: swim.descend(p,self)
        else: descend(p,"return")
        return
    if not p.body.grounded: ground(p)
    if p.brain.auto_sleep and inactive>=p.sleep_after:
        p._fade_out()
        begin_rest(p,true)
        return
    if p.brain.enabled:
        wait-=step
        if wait<=0. and can_move(p):
            schedule(p)
            start(p,roam.decide(p,self) if mode==Mode.FREE else opportunity(p))
            if active(): return
    p.quiet=maxf(0.,inactive-step)
    p.base_idle(dt)

func advance(p,dt: float,step: float) -> void:
    var b=p.brain
    if stage in [Phase.DOZE,Phase.SLEEP]:
        b.advance(step,Act.DOZE if p.current_clip==C.DOZE else Act.SLEEP,false)
    elif stage==Phase.REST: b.advance(step,Act.DOZE,false)
    elif swimming() and swim.part==Swimming.Part.HOVER and not roam.on_ground(surface):
        wait-=step
        b.advance(step,Act.DOZE if b.energy<55. or b.sleepiness>55. else Act.IDLE,false)
    else:
        b.advance(step,Act.IDLE,false)
        if stage in [Phase.GO,Phase.SWIM]:
            var cost:float=(2.6 if goal_run else 1.1) if stage==Phase.GO else .35+swim.stroke*(2.5 if swim.fast else 1.3)
            b.energy=maxf(0.,b.energy-dt*cost)
            b.boredom=maxf(0.,b.boredom-dt*3.6)
    match stage:
        Phase.OBSERVE:
            if timer<=0.:
                var x:=roam.approach(p,self)
                var willing:bool=forced or rng.randf()<.18+.006*b.curiosity
                if willing and x!=surface.point(p).x: route(p,x,false)
                else: end_observation(p,true)
        Phase.SWIM:
            swim.advance(p,self,dt)
        Phase.DESCEND:
            var w:=smoothstep(0.,elapsed+timer,elapsed)
            p.body.position=origin.lerp(target,w)-surface.anchor
            p.body.constrain()
            p._place()
            if timer<=0.:
                ground(p)
                p.feedback.collide(Vector2.UP,430.)
                p._changed()
                var then:=intent
                if then=="return": finish(p)
                else:
                    change(p,Phase.IDLE)
                    pending=then
        Phase.LOOK:
            if timer<=0.: stride(p)
        Phase.TURN:
            if p.current_clip<0: stride(p)
        Phase.GO:
            if p.current_clip<0:
                arrivals+=1
                if mode==Mode.FREE: roam.remember(surface.point(p))
                face_front(p,Arrival.GREET if roam.tracking else Arrival.STOP)
        Phase.FRONT:
            if p.current_clip<0: arrived(p)
        Phase.STOP:
            if timer>0.: return
            if roam.seek_rest:
                roam.seek_rest=false
                begin_rest(p,false)
                return
            var x:=surface.point(p).x
            var at_edge:=absf(x-surface.low)<2. or absf(surface.high-x)<2.
            var roll:=rng.randf()
            if not forced and flags.sit and rest_cool<=0. and roll<.24+.003*b.sleepiness:
                if rng.randf()<.54:
                    p._play(Act.SCAN,Brain.Priority.AUTO)
                    change(p,Phase.WATCH)
                else: begin_rest(p,false)
            else:
                if at_edge:
                    if roll<.62: p._play(Act.SCAN,Brain.Priority.AUTO)
                    elif roll<.80: p._play(Act.WAG,Brain.Priority.AUTO)
                finish(p)
        Phase.WATCH:
            if not p.motion.moving(): begin_rest(p,false)
        Phase.SIT:
            if p.current_clip==C.SIT:
                if sleep_after_rest and (forced or b.auto_sleep): begin_rest(p,true)
                else: start_seated(p)
        Phase.REST:
            p.walker.swing_time=elapsed
            p.walker.swing_fade=smoothstep(.1,.65,elapsed)*(1.-smoothstep(4.35,5.,elapsed))
            if elapsed>5. and b.auto_sleep and inactive>=p.sleep_after:
                forced=false
                begin_rest(p,true)
            elif timer<=0.:
                change(p,Phase.RISE)
                p.nav_clip(C.UP)
        Phase.DOZE:
            if p.current_clip==C.SLEEP:
                change(p,Phase.SLEEP)
                wake_at=clock+rng.randf_range(80.,155.)
        Phase.SLEEP:
            if not p.manual_sleep and clock>=wake_at and b.energy>=65. and b.sleepiness<35.:
                change(p,Phase.WAKE)
                p.nav_clip(C.WAKE)
        Phase.WAKE:
            if p.current_clip==C.SIT:
                change(p,Phase.RISE)
                inactive=0.
                p.nav_clip(C.UP)
        Phase.RISE:
            if p.current_clip<0:
                rest_cool=35.
                finish(p)

extends "res://scripts/p16_activity.gd"

const Windows=preload("res://scripts/p16d_windows.gd")
enum Job { LEFT, RIGHT, WALK, SIT }
enum Part { OFF, SCAN, READY, SWIM, CLIMB, FACE, LAND, WALK, SIT, STAY, RISE, FALL }
const TITLES:=["向左攀爬","向右攀爬","窗顶散步","窗沿坐下"]
const STATES:=["","寻找窗沿","准备靠近","游向目标","沿边攀爬","回到正面","窗沿着地","窗顶散步","窗沿坐下","停留窗沿","窗沿起身","失去支撑"]
var windows:=Windows.new()
var climb:=preload("res://scripts/p16d_climb.gd").new()
var auto_climb:=false
var auto_window:=false
var job:=Job.LEFT
var part:=Part.OFF
var anchor:={}
var region:=Rect2()
var wall_bottom:=Vector2.ZERO
var from_point:=Vector2.ZERO
var heading:=0.
var approach_yaw:=0.
var final_yaw:=0.
var travel_time:=0.
var age:=0.
var hold_time:=0.
var status:=""
var preserve:=false
var auto_trip:=false
var drop_later:=false
var follow_count:=0
var falls:=0
var attempts:=0
var routes:=0
var since_move:=0.

func attached() -> bool:
    return part in [Part.LAND,Part.WALK,Part.SIT,Part.STAY,Part.RISE] or (part==Part.FACE and not anchor.is_empty())

func moving() -> bool:
    if part==Part.STAY: return since_move<.65
    return (part!=Part.OFF and part!=Part.SCAN) or super()

func active() -> bool:
    return part!=Part.OFF or super()

func label() -> String:
    return STATES[part] if part!=Part.OFF else super()

func enter(p,id: Part) -> void:
    part=id
    age=0.
    p.update_title()

func clear_job() -> void:
    windows.stop()
    anchor={}
    part=Part.OFF
    drop_later=false
    auto_trip=false
    age=0.

func cancel(p,delay:=2.) -> void:
    if part!=Part.OFF:
        var keep:bool=preserve or (p.gesture==MOUSE_BUTTON_LEFT and not p.dragging)
        if keep and attached():
            if p.current_clip in [C.TURN,C.WALK,C.RUN]: p._interrupt()
            stage=Phase.IDLE
            target=Vector2.ZERO
            velocity=Vector2.ZERO
            hold_time=10.
            enter(p,Part.STAY)
            return
        var airborne:=part in [Part.SWIM,Part.CLIMB,Part.FACE]
        clear_job()
        drop_later=airborne and keep
    super(p,delay)

func stop_at_input(p) -> void:
    # Once the pointer crosses the drag threshold even a return to the
    # original press position must not reacquire the previous support.
    if part!=Part.OFF or drop_later:
        preserve=false
        drop_later=false
        cancel(p)

func set_mode(p,id: int) -> void:
    if part!=Part.OFF: cancel(p)
    super(p,id)

func begin_job(p,id: int,automatic:=false) -> bool:
    status=""
    if id<0 or id>=TITLES.size() or p.idle_paused or p.gesture!=MOUSE_BUTTON_NONE or not p.surface_ready(): return false
    if p.sleeping_sit() or p.motion.current()==Act.SLEEP:
        status="请先叫醒，再开始活动。"
        return false
    if p.body.running or p.angular_velocity!=0.:
        status="请等桌宠停稳再试。"
        return false
    var space:=Rect2(surface.area) if not automatic else Rect2(work_rect(p))
    var side:=-1. if id==Job.LEFT else 1.
    var edge:=float(surface.edge)
    if id<=Job.RIGHT:
        var room:=space.size.y-ceilf(edge*.835)
        var outer:=space.position.x if side<0. else space.end.x
        if room<edge*.126 or space.size.x<edge*.76 or space.end.y<surface.floor_y or \
                (automatic and outer!=(surface.area.position.x if side<0. else surface.area.end.x)):
            status="屏幕空间不足，可缩小桌宠后再攀爬。"
            return false
        var dest:=Vector2(outer-side*edge*.338,surface.floor_y)
        var height:=minf(room,edge*(rng.randf_range(.38,.72) if automatic else .62))
        if automatic and (roam.near_cursor(surface.point(p),dest,surface) or roam.near_cursor(dest,dest+Vector2.UP*height,surface)): return false
        wall_bottom=dest
        climb.plan(height,surface.edge,side)
    cancel(p,0.)
    drop_later=false
    job=id as Job
    auto_trip=automatic
    forced=not automatic
    region=space
    attempts+=1
    if id>Job.RIGHT:
        enter(p,Part.SCAN)
        windows.start()
    else: prepare(p)
    return true

func prepare(p) -> void:
    if p.menu.visible: p.menu.hide()
    if p.current_clip in [C.WALK,C.RUN,C.TURN]: p._interrupt()
    p._fade_out()
    if p.current_clip==C.SIT: p.nav_clip(C.UP)
    enter(p,Part.READY)

func reject(p,message: String) -> void:
    status=message if not auto_trip else ""
    cancel(p,3.)
    schedule(p)
    if p.menu.visible: p.menu.sync(p)

func scan(p) -> void:
    if windows.error!="":
        reject(p,windows.error)
        return
    if not windows.fresh: return
    anchor=windows.choose(p,self,job==Job.SIT,region,auto_trip)
    if anchor.is_empty():
        reject(p,"没有可用窗沿。把其他应用改为窗口模式并向下移，给帽子留出空间。")
        return
    routes+=1
    prepare(p)

func follow(p) -> bool:
    if windows.error!="": return false
    if not windows.fresh: return true
    var found:=windows.locate(anchor.key,region,surface.edge)
    if found.is_empty(): return false
    var box:Rect2i=found.rect
    var shift:=Vector2(box.position-anchor.rect.position)
    var at:Vector2=surface.point(p)+shift if attached() else anchor.start+shift
    var to:Vector2=anchor.end+shift if part in [Part.READY,Part.SWIM,Part.LAND,Part.WALK] else at
    var supported:=false
    for span in found.ranges:
        if at.x<span.x-1. or at.x>span.y+1.: continue
        if to.x<span.x-1. or to.x>span.y+1.:
            if part!=Part.WALK: continue
            # A resize may remove the future path without removing the
            # planted foot. Cancel the stride, not the remaining support.
            p._interrupt()
            anchor.end=at-shift
        supported=true
        break
    if not supported: return false
    if shift!=Vector2.ZERO:
        if attached():
            p.body.position+=shift
            origin+=shift
        anchor.start+=shift
        anchor.end+=shift
        windows.moved()
        since_move=0.
        follow_count+=1
    anchor.rect=box
    if part==Part.WALK: target=anchor.end
    elif part==Part.SWIM: target=anchor.start
    return true

func fall(p,vanished:=true) -> void:
    if p.current_clip>=0: p._interrupt()
    clear_job()
    super.cancel(p,0.)
    if vanished: falls+=1
    if surface.on_floor(p):
        ground(p)
        finish(p)
        return
    p.body.fall()
    target=Vector2(surface.point(p).x,surface.floor_y)
    enter(p,Part.FALL)

func idle(p,dt: float,step: float) -> void:
    # Only borrow an existing Free-mode opportunity. Auto actions respect
    # the selected rectangle, activity switches and the cursor exclusion zone.
    if mode==Mode.FREE and roam.on_ground(surface) and cooldown<=0. and wait<=step and p.brain.enabled and not full and can_move(p) and \
            flags.swim and (auto_climb or auto_window) and (not p.brain.auto_sleep or inactive<p.sleep_after):
        var chance:float=.20+.002*p.brain.curiosity+.001*p.brain.boredom
        if rng.randf()<chance:
            var options: Array=[]
            if auto_window and flags.sit: options.append(Job.SIT)
            if auto_window and flags.walk: options.append(Job.WALK)
            if auto_climb and p.brain.energy>24.: options.append(Job.LEFT if rng.randf()<.5 else Job.RIGHT)
            while not options.is_empty():
                var index:=rng.randi_range(0,options.size()-1)
                var next:int=options.pop_at(index)
                if begin_job(p,next,true):
                    schedule(p)
                    return
    super(p,dt,step)

func launch(p) -> void:
    var wall:=job<=Job.RIGHT
    target=wall_bottom if wall else anchor.start
    from_point=surface.point(p)
    heading=p.pivot.rotation.y
    var dx:=target.x-from_point.x
    approach_yaw=heading if absf(dx)<surface.edge*.07 else signf(dx)*1.08
    final_yaw=climb.direction*1.32 if wall else (0. if job==Job.SIT else signf(anchor.end.x-anchor.start.x)*PI*.5)
    travel_time=maxf(1.25,from_point.distance_to(target)/(surface.edge*.315))
    if travel_time<2.: approach_yaw=lerp_angle(heading,final_yaw,.5)
    p.body.stop(p.body.position)
    stage=Phase.SWIM
    swim.part=Swimming.Part.START
    swim.fade=1.
    swim.cycle=0.
    swim.fast=false
    swim.bank=0.
    swim.angle=approach_yaw
    enter(p,Part.SWIM)

func swim_to(p,dt: float) -> void:
    var t:=clampf((age-.36)/travel_time,0.,1.)
    elapsed=age
    swim.period=travel_time+.36
    swim.part=Swimming.Part.START if age<.36 else (Swimming.Part.LOOP if t<.84 else Swimming.Part.DESCEND)
    swim.stroke=smoothstep(0.,.28,t)*(1.-smoothstep(.68,1.,t))
    swim.lift=smoothstep(0.,.20,t)*(1.-smoothstep(.79,1.,t))
    swim.cycle+=dt*TAU*(.55+.50*swim.stroke)
    swim.prepare=smoothstep(0.,.33,age)*(1.-smoothstep(0.,.26,t))
    swim.bend=0. if age>=.36 else sin(PI*age/.36)
    swim.trail=0.
    var yaw:=lerp_angle(heading,approach_yaw,smoothstep(0.,.40,t))
    p._turn_view(lerp_angle(yaw,final_yaw,smoothstep(.57,1.,t)))
    var pos:=from_point.lerp(target,Swimming.progress(t))
    var clearance:=maxf(0.,pos.y-region.position.y-surface.edge*.815)
    var arch:=minf(clearance,surface.edge*.147)
    pos.y-=arch*pow(sin(PI*t),2.)*(.96+.04*sin(swim.cycle))
    swim.move_to(p,self,pos)
    if t<1.: return
    swim.fade=0.
    stage=Phase.IDLE
    if job<=Job.RIGHT:
        enter(p,Part.CLIMB)
        target=wall_bottom+Vector2.UP*climb.peak
    else: enter(p,Part.LAND)

func look_front(p) -> void:
    var yaw:=angle_difference(p.pivot.rotation.y,0.)
    enter(p,Part.FACE)
    if absf(yaw)>.001:
        stage=Phase.FRONT
        p.nav_gait(C.TURN,yaw)

func climb_step(p) -> void:
    var height:=climb.sample(age)
    var point:=wall_bottom+Vector2.UP*height
    # As the gaze tilts down the asymmetrical hood projects farther on the
    # right. Reserve that swept width before the next alpha mask is ready.
    var margin:=.155-climb.down*(.029 if climb.direction>0. else .008)
    point.x+=climb.direction*surface.edge*margin*climb.weight
    point.y-=surface.edge*.006*climb.weight
    p.body.position=point-Vector2(surface.edge*.5,surface.seat_line)
    p.body.constrain()
    p._place()
    target.y=wall_bottom.y-(0. if climb.down>.5 else climb.peak)
    if age>=climb.total():
        climb.weight=0.
        ground(p)
        look_front(p)

func top_action(p) -> void:
    if job==Job.SIT:
        enter(p,Part.SIT)
        p.nav_clip(C.DOWN)
    else:
        target=anchor.end
        stage=Phase.GO
        enter(p,Part.WALK)
        p.nav_gait(C.WALK,absf(target.x-surface.point(p).x)*p.camera.size/surface.edge)

func tick(p,dt: float) -> void:
    if p.idle_paused or p.selecting: return
    if drop_later and not p.menu.visible and p.gesture==MOUSE_BUTTON_NONE and not p._busy(): fall(p,false)
    if part==Part.OFF:
        super(p,dt)
        return
    if part==Part.SCAN:
        windows.poll("")
        scan(p)
        return
    if p.menu.visible or p.gesture!=MOUSE_BUTTON_NONE:
        if p.sleeping_sit(): p.brain.advance(dt*p.SPEEDS[p.speed],Act.DOZE if p.current_clip==C.DOZE else Act.SLEEP,false)
        return
    if part==Part.FALL:
        if not p._busy() and p.braking<=0.:
            clear_job()
            forced=true
            face_front(p)
        return
    var denied:bool=not auto_climb if job<=Job.RIGHT else (not auto_window or not (flags.walk if job==Job.WALK else flags.sit))
    if auto_trip and full:
        cancel(p,4.)
        schedule(p)
        return
    if auto_trip and (denied or not p.brain.enabled or mode!=Mode.FREE or not flags.swim):
        if attached() or part in [Part.SWIM,Part.CLIMB]: fall(p,false)
        else: cancel(p)
        return
    velocity=(p.body.position-previous)/maxf(dt,.00001)
    previous=p.body.position
    if not anchor.is_empty():
        since_move+=dt
        windows.poll(anchor.key)
        if not follow(p):
            if part==Part.READY: reject(p,"支撑窗口已不可用。")
            else: fall(p)
            return
    if p._busy() or p.braking>0.: return
    if auto_trip:
        roam.sample(p)
        var endpoint:=surface.point(p) if part==Part.STAY else target
        if part not in [Part.READY,Part.FACE] and roam.near_cursor(surface.point(p),endpoint,surface):
            fall(p,false)
            return
    var step:float=dt*p.SPEEDS[p.speed]
    clock+=step
    inactive+=step
    age+=dt
    if part==Part.STAY and p.sleeping_sit():
        p.brain.advance(step,Act.DOZE if p.current_clip==C.DOZE else Act.SLEEP,false)
        age=0.
        return
    var rest:=part in [Part.STAY,Part.SIT]
    p.brain.advance(step,Act.DOZE if rest else Act.IDLE,false)
    if not rest: p.brain.energy=maxf(0.,p.brain.energy-dt*.86)
    match part:
        Part.READY:
            if p.current_clip==C.SIT: p.nav_clip(C.UP)
            elif can_move(p): launch(p)
        Part.SWIM: swim_to(p,dt)
        Part.CLIMB: climb_step(p)
        Part.LAND:
            if age>=.32: top_action(p)
        Part.WALK:
            if p.current_clip<0: look_front(p)
        Part.FACE:
            if p.current_clip<0:
                stage=Phase.IDLE
                if anchor.is_empty():
                    clear_job()
                    finish(p)
                else:
                    hold_time=rng.randf_range(5.,8.)
                    enter(p,Part.STAY)
        Part.SIT:
            if p.current_clip==C.SIT:
                hold_time=rng.randf_range(14.,23.)
                enter(p,Part.STAY)
        Part.STAY:
            if p.current_clip==C.SIT:
                p.walker.swing_time=age
                p.walker.swing_fade=smoothstep(0.,.6,age)*(1.-smoothstep(hold_time-1.,hold_time,age))
            if age>=hold_time and not p.motion.moving() and not p._moving_pose() and not p.reactions.running():
                if p.current_clip==C.SIT:
                    enter(p,Part.RISE)
                    p.nav_clip(C.UP)
                else: leave(p)
        Part.RISE:
            if p.current_clip<0: leave(p)

func leave(p) -> void:
    clear_job()
    forced=true
    stage=Phase.IDLE
    swim.descend(p,self,true)

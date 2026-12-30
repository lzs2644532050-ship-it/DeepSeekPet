extends "res://scripts/p14_desktop.gd"

const Pose := preload("res://scripts/p15_pose.gd")
const Clip := Pose.Clip
const StageMenu := preload("res://scripts/p15_menu.gd")
const StageSettings := preload("res://scripts/p15_preferences.gd")
const ROTATE := .009
const DRAG := 7.5
const REST := -1
var steps := Pose.new()
var choice := 0
var current_clip := REST
var requested_clip := REST
var clip_time := 0.
var pose_clock := 0.
var start_yaw := 0.
var last_travel := 0.
var angular_velocity := 0.
var braking := 0.
var release_seat := 0.
var release_lid := 0.
var release_smile := 0.
var sampled_only := false

func _init() -> void:
    super()
    menu.free()
    menu=StageMenu.new()
    preferences=StageSettings.new()
    if dev: preferences.path="user://desktop_p15_test.cfg"

func _ready() -> void:
    super()
    if not desktop_ready: return
    steps.bind(self)
    update_title()
    print("P15 ready. Feet ",steps.thigh," / ",steps.calf," correctives ",steps.drape.size(),
        " + ",steps.fins.size()," yaw only. Shift+1..0, settings=",preferences.path)
    if dev and "--p15-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p15_review.gd").new())

func seated() -> bool:
    return current_clip>=Clip.DOWN and current_clip!=Clip.UP and braking==0.

func sleeping_sit() -> bool:
    return current_clip==Clip.SLEEP or current_clip==Clip.DOZE

func behavior_name() -> String:
    if current_clip>=0 and not dragging and action.kind!=Activity.Kind.PAT:
        return Pose.LABELS[current_clip]
    return super()

func update_title() -> void:
    if not active: return
    var stage:="DeepSeekPet P15"+(" · 测试 ×%d"%SPEEDS[speed] if dev else "")
    var status:="暂停" if idle_paused else behavior_name()
    var caption:="%s  /  %s  %s  %s"%[stage,"B" if b_tail.visible else "A",LABELS[expression],status]
    if window.title!=caption: window.title=caption

func _turn_view(angle: float) -> void:
    pivot.rotation=Vector3(0.,wrapf(angle,-PI,PI),0.)
    _invalidate()
    _update_signs()

func show_angle(degrees: float) -> void:
    angular_velocity=0.
    if current_clip==Clip.TURN: _interrupt()
    super(degrees)

func _input(event: InputEvent) -> void:
    if not desktop_ready or closing: return
    if event is InputEventKey and event.pressed and not event.echo and not menu.visible:
        if event.shift_pressed and event.keycode>=KEY_0 and event.keycode<=KEY_9:
            play_stage(posmod(event.keycode-KEY_1,10))
            return
        if event.keycode==KEY_S and seated():
            if not idle_paused: _sleep_switch()
            return
        if event.keycode==KEY_R: angular_velocity=0.
    var before:=gesture
    super(event)
    if before==MOUSE_BUTTON_NONE and gesture!=MOUSE_BUTTON_NONE:
        angular_velocity=0.
        if current_clip>=0 and current_clip<=Clip.TURN: _interrupt()
        if gesture==MOUSE_BUTTON_MIDDLE:
            pointer.push(Vector2(cursor_origin.x,0.),_time_usec(),dpi)

func _apply_gesture(offset: Vector2i) -> void:
    if gesture==MOUSE_BUTTON_MIDDLE:
        var sample:=Vector2(cursor_origin.x+offset.x,0.)
        if not pointer.push(sample,_time_usec(),dpi): return
        var dx:=offset.x-last_delta.x
        if dx:
            _turn_view(pivot.rotation.y+dx*ROTATE)
            last_delta=Vector2i(offset.x,0)
        return
    super(offset)
    if dragging and current_clip>=0: _interrupt()

func _release() -> void:
    if gesture==MOUSE_BUTTON_MIDDLE:
        angular_velocity=0.
        if normal_up and last_delta.x!=0 and not idle_paused:
            var rate:=pointer.estimate(_time_usec()).x*ROTATE
            if absf(rate)>.24:
                angular_velocity=clampf(rate*.32*body.gain(),-5.,5.)
    super()

func _coast(dt: float) -> void:
    if angular_velocity==0.: return
    var next:=angular_velocity*exp(-DRAG*minf(dt,.25))
    _turn_view(pivot.rotation.y+(angular_velocity-next)/DRAG)
    angular_velocity=next
    if absf(angular_velocity)<.018:
        angular_velocity=0.
        _keep_reachable()
        _changed()

func _moving_pose() -> bool:
    return current_clip>=0 and current_clip not in [Clip.SIT,Clip.SLEEP] or braking>0.

func _frame_limit() -> int:
    if not idle_paused:
        if _moving_pose() or angular_velocity!=0.: return INTERACTIVE
        if current_clip==Clip.SLEEP and not menu.visible and gesture==MOUSE_BUTTON_NONE and not _busy(): return ASLEEP
    return super()

func _defer_save() -> bool:
    return angular_velocity!=0. or _moving_pose() or super()

func _cache_alpha() -> void:
    var requested:=dirty
    super()
    if requested and not dirty and gesture==MOUSE_BUTTON_NONE and not sampled_only and (current_clip>=0 or angular_velocity!=0.):
        body.constrain()
        _place()

func _interrupt() -> void:
    requested_clip=REST
    if current_clip<0 or braking>0.: return
    release_seat=steps.seat
    release_lid=steps.closed
    release_smile=steps.joy
    braking=.36 if current_clip>=Clip.DOWN else .20
    if current_clip<=Clip.TURN: _changed()

func _begin_clip(id: int) -> void:
    current_clip=id
    clip_time=0.
    braking=0.
    start_yaw=pivot.rotation.y
    last_travel=0.
    quiet=0.
    update_title()
    if menu.visible: menu.sync(self)

# Start from a compatible posture. Finite transitions finish before a new
# menu request; direct grabs bypass the queue and stop travel immediately.
func _route() -> void:
    var target:=requested_clip
    if target==REST: return
    if current_clip==Clip.SLEEP and target!=Clip.SLEEP:
        if target==Clip.WAKE: requested_clip=REST
        _begin_clip(Clip.WAKE)
    elif current_clip==Clip.SIT and target<Clip.DOWN:
        _begin_clip(Clip.UP)
    elif current_clip==REST and target>Clip.DOWN:
        _begin_clip(Clip.DOWN)
    elif current_clip==Clip.SIT and target in [Clip.SLEEP,Clip.WAKE]:
        _begin_clip(Clip.DOZE)
    else:
        requested_clip=REST
        _begin_clip(Clip.SIT if current_clip==Clip.SIT and target==Clip.DOWN else target)

func play_stage(id: int) -> void:
    if not _can_touch() or gesture!=MOUSE_BUTTON_NONE or id<0 or id>=Pose.NAMES.size(): return
    angular_velocity=0.
    choice=id
    _fade_out()
    if body.running: body.stop(Vector2(window.position))
    requested_clip=id
    if not _moving_pose(): _route()
    elif current_clip<=Clip.TURN:
        _interrupt()
        requested_clip=id

func _complete() -> void:
    var was:=current_clip
    if was in [Clip.WALK,Clip.RUN,Clip.TURN]: _changed()
    if was==Clip.DOZE:
        _begin_clip(Clip.SLEEP)
    elif was>=Clip.DOWN and was!=Clip.UP:
        _begin_clip(Clip.SIT)
    else:
        _begin_clip(REST)
        _schedule()
    if requested_clip!=REST: _route()
    elif was==Clip.WAKE: _begin_clip(Clip.STRETCH)

func _sleep_switch() -> void:
    if sleeping_sit():
        if current_clip==Clip.DOZE: requested_clip=Clip.WAKE
        else: play_stage(Clip.WAKE)
    else:
        play_stage(Clip.DOZE)

func _menu_command(id: String) -> void:
    match id:
        "step_prev","step_next":
            choice=posmod(choice+(1 if id=="step_next" else -1),Pose.NAMES.size())
            menu.sync(self)
        "step_play","step_seat":
            menu.hide()
            play_stage(choice if id=="step_play" else (Clip.UP if seated() else Clip.DOWN))
        "sleep":
            if seated():
                menu.hide()
                _sleep_switch()
            else: super(id)
        _: super(id)

func _defaults() -> void:
    _interrupt()
    angular_velocity=0.
    choice=0
    super()

func _play(id: int, priority: int) -> bool:
    if priority==Priority.INTERACTION and current_clip>=0 and _can_touch() and gesture==MOUSE_BUTTON_NONE:
        if id==Act.PAT and current_clip in [Clip.SIT,Clip.SLEEP,Clip.DOZE]:
            if sleeping_sit():
                motion.face.x=steps.closed
                _begin_clip(Clip.SIT)
                requested_clip=REST
        else: _interrupt()
    return super(id,priority)

func _schedule_idle(dt: float) -> void:
    if current_clip<0 and angular_velocity==0.:
        super(dt)
    elif current_clip==Clip.SIT and gesture==MOUSE_BUTTON_NONE and not _busy() and not motion.moving():
        quiet+=dt*SPEEDS[speed]
        if brain.auto_sleep and quiet>=sleep_after: _begin_clip(Clip.DOZE)

func apply_face() -> void:
    if not active: return
    var lid:=blink
    var smile:=motion.face.z
    if eye_state==0: blink=maxf(blink,steps.closed)
    motion.face.z=maxf(smile,steps.joy)
    super()
    motion.face.z=smile
    blink=lid

func _update_signs() -> void:
    super()
    if current_clip in [Clip.DOZE,Clip.SLEEP,Clip.WAKE] and head>=0 and not detail:
        signs.display(window.size.y,_head_center(),steps.closed,action.joy,pose_clock)

func _apply_stage(t: float,amount:=1.,override_seat:=-1.) -> void:
    var was:=Vector2(steps.closed,steps.joy)
    steps.evaluate(self,current_clip,t,pose_clock,amount,override_seat)
    if braking>0. and current_clip>=Clip.DOWN:
        steps.closed=release_lid*amount
        steps.joy=release_smile*amount
    if current_clip==Clip.TURN and braking==0.:
        _turn_view(start_yaw+steps.heading)
    if current_clip in [Clip.WALK,Clip.RUN] and braking==0. and not sampled_only:
        # Root travel projects along the character's horizontal facing.
        var shift:=(steps.offset-last_travel)*sin(pivot.rotation.y)*window.size.y/camera.size
        last_travel=steps.offset
        body.position.x+=shift
        body.constrain()
        _place()
    if was!=Vector2(steps.closed,steps.joy): apply_face()
    _update_signs()
    if current_clip not in [Clip.SIT,Clip.SLEEP] or braking>0. or _moved(_outline_points()): _invalidate()

func advance_idle(dt: float) -> void:
    if idle_paused or garment_key==KEY_K: return
    steps.undo(self)
    super(dt)
    if not desktop_ready: return
    var elapsed:=minf(frame_time if frame_time>0. else dt,.25)
    _coast(elapsed)
    pose_clock+=elapsed
    if current_clip<0:
        if steps.closed>0. or steps.joy>0. or steps.folded>0. or steps.cloth>0. or steps.sock_fit>0.:
            _apply_stage(0.)
        return
    if braking>0.:
        braking=maxf(0.,braking-elapsed)
        if braking>0.:
            var weight:=smoothstep(0.,.36 if current_clip>=Clip.DOWN else .20,braking)
            _apply_stage(clip_time,weight,release_seat*weight if current_clip>=Clip.DOWN else -1.)
        else:
            _begin_clip(REST)
            _apply_stage(0.)
            if requested_clip!=REST: _route()
        return
    clip_time+=elapsed
    var duration:float=Pose.DURATIONS[current_clip]
    if current_clip in [Clip.SIT,Clip.SLEEP]:
        clip_time=fposmod(clip_time,duration)
    _apply_stage(minf(duration,clip_time))
    if clip_time>=duration: _complete()

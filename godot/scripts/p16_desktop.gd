extends "res://scripts/p15_desktop.gd"

const Navigator=preload("res://scripts/p16_activity.gd")
const Walker=preload("res://scripts/p16_pose.gd")
const ActivityMenu=preload("res://scripts/p16_menu.gd")
const ActivitySettings=preload("res://scripts/p16_preferences.gd")
const Sensor=preload("res://scripts/p16_fullscreen.gd")
const Phase=Navigator.Phase
const Mode=Navigator.Mode
var nav:=Navigator.new()
var walker:=Walker.new()
var sensor:=Sensor.new()
var debug_view: Window
var selecting:=false
var selector: Window
var last_mask_us:=-100000
var mask_clock:=1.
var reads:=0
var nav_eyes:=Vector2.ZERO
const WakeFX=preload("res://scripts/p16_bubbles.gd")
var bubbles: WakeFX
var flippers:=preload("res://scripts/p16_swim_pose.gd").new()
var manual_sleep:=false

func _init() -> void:
    super()
    menu.free()
    menu=ActivityMenu.new()
    preferences=ActivitySettings.new()
    if dev: preferences.path="user://desktop_p16_test.cfg"
    steps=walker

func _ready() -> void:
    super()
    if not desktop_ready: return
    nav.initialize(self)
    menu.selected.connect(_choose_setting)
    menu.about_to_popup.connect(_opened)
    menu.popup_hide.connect(_closed)
    update_title()
    print("P16 ready mode=",nav.LABELS[nav.mode]," test=",dev," profile=",preferences.path)
    if dev and "--p16-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p16_review.gd").new())

func update_title() -> void:
    if not active: return
    var stage:="DeepSeekPet P16"+(" · 测试 ×%d"%SPEEDS[speed] if dev else "")
    var status:="暂停" if idle_paused else (nav.label() if nav.swimming() else behavior_name())
    var caption:="%s  /  %s  %s  %s  %s"%[stage,"B" if b_tail.visible else "A",LABELS[expression],nav.LABELS[nav.mode],status]
    if window.title!=caption: window.title=caption

func activity_hint() -> String:
    if sensor.error: return "全屏检测不可用，已暂停自主移动。可关闭此选项。"
    if nav.full: return "当前前台应用全屏，已暂停自主移动。"
    if nav.mode==Mode.FIXED: return "停留在原位，保留手动点播、拖动与物理反馈。"
    if nav.mode==Mode.FREE:
        if nav.flags.bubbles and bubbles and bubbles.disabled:
            return "气泡穿透不可用，已自动隐藏气泡，游泳仍可使用。"
        if nav.surface.cramped:
            return "区域较小，已按角色轮廓扩展。请扩大区域或缩小角色。"
        if not nav.roam.on_ground(nav.surface):
            return "区域未含地面，仅在区域内游泳。返回任务栏可主动落地。" if nav.flags.swim else "区域未含地面，请开启游泳或重新框至底边。"
        if nav.flags.swim: return "沿底边走动，偶尔游向空中。扩大区域可游得更高。"
        return "沿区域底边探索，避开指针。框选时拖至地面可启用行走。"
    return "沿工作区底边活动。拖动松手并停稳后休息 3–8 秒。"

func surface_ready() -> bool:
    return nav.surface.edge>0 and body.area.has_area()

func surface_refresh() -> void:
    if not desktop_ready or not silhouette.has_area() or soles.is_empty(): return
    nav.surface.refresh(self,nav.work_rect(self))
    nav.surface.support(self)
    nav.surface.point(self)

func _bounds() -> void:
    var previous:=nav.surface.area
    super()
    surface_refresh()
    if previous.has_area() and previous!=body.area:
        if nav.moving(): nav.cancel(self)
        nav.roam.history.clear()
        if selecting and selector: selector.call_deferred("close",false)
    if not surface_ready() or gesture!=MOUSE_BUTTON_NONE or _busy(): return
    if nav.mode!=Mode.FIXED or nav.active():
        var ground:=nav.surface.floor_y-nav.surface.contact_y
        body.high.y=maxf(body.low.y,minf(ground,body.high.y))

func _cache_alpha() -> void:
    if not dirty: return
    var busy_pose:=nav.moving() or current_clip>=0
    if busy_pose and not align_pending and gesture==MOUSE_BUTTON_NONE and mask!=null and mask.get_size()==window.size:
        if mask_clock<1./30.-.0001 and Time.get_ticks_usec()-last_mask_us<33000: return
    super()
    if not dirty:
        reads+=1
        last_mask_us=Time.get_ticks_usec()
        mask_clock=0.

func _frame_limit() -> int:
    if nav.moving() and not idle_paused: return INTERACTIVE
    return super()

func _defer_save() -> bool:
    return nav.moving() or super()

func _process(dt: float) -> void:
    if desktop_ready and not closing:
        nav.full=sensor.sample(nav.flags.fullscreen,dt,nav.full)
    super(dt)

func _schedule_idle(dt: float) -> void:
    if desktop_ready: nav.tick(self,minf(.25,frame_time if frame_time>0. else dt))

func base_idle(dt: float) -> void:
    super._schedule_idle(dt)

func nav_clip(id: int) -> void:
    var old:=quiet
    var saved_choice:=choice
    super.play_stage(id)
    choice=saved_choice
    quiet=old

func nav_gait(id: int,distance: float) -> void:
    nav_clip(id)
    if current_clip!=id: return
    nav.origin=body.position
    walker.plan(id,distance)
    # Align the end of a variable-length route to the existing P15 clock.
    clip_time=Pose.DURATIONS[id]-walker.duration

func _apply_stage(t: float,amount:=1.,override_seat:=-1.) -> void:
    # Express actual float32 desktop travel in pose units. P15 still applies
    # the sole displacement, without accumulating rounding across long walks.
    if nav.stage==Phase.GO and walker.planned in [Clip.WALK,Clip.RUN] and braking==0.:
        last_travel=absf(body.position.x-nav.origin.x)*camera.size/window.size.y
    super(t,amount,override_seat)

func _begin_clip(id: int) -> void:
    var previous:=quiet
    if walker.planned!=id: walker.planned=REST
    super(id)
    if id==Clip.TURN:
        walker.plan(id,PI)
        clip_time=Pose.DURATIONS[id]-walker.duration
    if nav.active(): quiet=previous

func _complete() -> void:
    var manual_travel:=current_clip in [Clip.WALK,Clip.RUN] and not nav.active() and requested_clip==REST
    super()
    if manual_travel and current_clip==REST:
        nav.forced=true
        nav.face_front(self)

func _play(id: int,priority: int) -> bool:
    if priority==Priority.INTERACTION and gesture==MOUSE_BUTTON_NONE:
        if nav.active(): nav.cancel(self)
        nav.inactive=0.
        manual_sleep=id==Act.SLEEP
    return super(id,priority)

func play_stage(id: int) -> void:
    if idle_paused or gesture!=MOUSE_BUTTON_NONE: return
    nav.inactive=0.
    # Manual ground clips own the next landing. A new input discards the queue.
    if nav.mode==Mode.FREE and surface_ready() and not nav.surface.on_floor(self) and \
        id!=Clip.TURN and not sleeping_sit() and action.kind!=Activity.Kind.SLEEP:
        nav.request(self,"return")
        nav.after_landing=id
        return
    nav.cancel(self)
    manual_sleep=id in [Clip.DOZE,Clip.SLEEP]
    super(id)

func _wake() -> void:
    manual_sleep=false
    nav.inactive=0.
    super()

func _user_active() -> void:
    nav.inactive=0.
    super()

func _opened() -> void:
    if nav.moving() or nav.stage in [Phase.STOP,Phase.WATCH] or nav.pending!="": nav.cancel(self)
    nav.inactive=0.

func _closed() -> void:
    if nav.moving(): nav.cancel(self)
    nav.inactive=0.
    surface_refresh()

func _resize(requested: int) -> void:
    if desktop_ready and nav.moving(): nav.cancel(self)
    super(requested)
    if desktop_ready: surface_refresh()

func _release() -> void:
    if dragging: nav.after_drag=true
    if gesture==MOUSE_BUTTON_MIDDLE: nav.after_spin=true
    super()
    if desktop_ready: nav.inactive=0.

func _input(event: InputEvent) -> void:
    if not desktop_ready or closing or selecting: return
    if event is InputEventKey and event.pressed and not event.echo and not menu.visible:
        if dev and event.keycode==KEY_F10:
            toggle_debug()
            return
        if dev and event.alt_pressed and event.keycode in [KEY_M,KEY_U,KEY_H,KEY_L,KEY_T,KEY_F]:
            quick(10+[KEY_M,KEY_U,KEY_H,KEY_L,KEY_T,KEY_F].find(event.keycode))
            return
        if dev and event.alt_pressed and event.keycode>=KEY_0 and event.keycode<=KEY_9:
            quick(posmod(event.keycode-KEY_1,10))
            return
        if event.keycode in [KEY_S,KEY_R,KEY_LEFT,KEY_RIGHT] or (not event.shift_pressed and event.keycode>=KEY_1 and event.keycode<=KEY_8):
            nav.cancel(self)
        if event.keycode!=KEY_P: nav.inactive=0.
    var before:=gesture
    super(event)
    if before==MOUSE_BUTTON_NONE and gesture!=MOUSE_BUTTON_NONE:
        if nav.active(): nav.cancel(self)
        nav.inactive=0.

func _defaults() -> void:
    reset_settings()
    manual_sleep=false
    super()

func reset_settings() -> void:
    nav.cancel(self,0.)
    nav=Navigator.new()
    nav.initialize(self)
    if debug_view: debug_view.hide()
    _changed()
    surface_refresh()
    update_title()

func quick(i: int) -> void:
    if not dev or idle_paused or gesture!=MOUSE_BUTTON_NONE: return
    if i<0 or i>=nav.TEST.size(): return
    if i>=10 and nav.mode!=Mode.FREE: return
    if i in [11,12,14,15] and not nav.flags.swim:
        nav.flags.swim=true
        _changed()
    nav.request(self,["left","right","run","edge","sit","rest","sleep","wake","new","return","observe","air","hover","land","turn","fast"][i])

func select_area() -> void:
    if selecting or nav.mode!=Mode.FREE or not body.area.has_area(): return
    if nav.moving(): nav.cancel(self)
    selecting=true
    selector=load("res://scripts/p16_picker.gd").new()
    selector.hide()
    selector.finished.connect(area_chosen)
    add_child(selector)
    selector.open(self)

func area_chosen(rect: Rect2) -> void:
    selector=null
    selecting=false
    nav.inactive=0.
    if nav.roam.set_custom(rect):
        nav.roam.zone=nav.roam.CUSTOM
        apply_zone()

func apply_zone() -> void:
    if nav.moving(): nav.cancel(self)
    nav.note=""
    nav.roam.history.clear()
    surface_refresh()
    nav.schedule(self)
    _changed()

func toggle_debug() -> void:
    if not dev: return
    if not debug_view:
        debug_view=load("res://scripts/p16_debug.gd").new()
        debug_view.hide()
        add_child(debug_view)
    nav.show_debug=not nav.show_debug
    debug_view.visible=nav.show_debug

func _choose_setting(key: String,index: int) -> void:
    nav.note=""
    match key:
        "face","level","mode","strength","activity":
            _menu_command(key+str(index))
            return
        "tail":
            if b_tail.visible!=bool(index): _menu_command("tail")
            return
        "range":
            nav.roam.zone=index
            apply_zone()
        "delay":
            sleep_after=Settings.TIMES[index]
            quiet=0.
            _schedule()
            _changed()
        "step": choice=index
        "clip": dev_clip=index
        "test": nav.test_index=index
        "speed":
            speed=index
            update_title()
    menu.sync(self)

func _menu_command(id: String) -> void:
    if id.begins_with("tab"):
        menu.switch_page(id.right(1).to_int())
        return
    nav.note=""
    if id in nav.FLAGS:
        nav.flags[id]=not nav.flags[id]
        if nav.active() and nav.moving(): nav.cancel(self)
    elif id.begins_with("activity"):
        nav.set_mode(self,id.right(1).to_int())
    else:
        match id:
            "select_area":
                menu.hide()
                select_area.call_deferred()
                return
            "ground":
                menu.hide()
                nav.request(self,"return")
            "halt":
                nav.cancel(self,8.)
                nav.schedule(self)
                if current_clip in [Clip.WALK,Clip.RUN,Clip.TURN]: _interrupt()
                angular_velocity=0.
                body.stop(Vector2(window.position))
                menu.hide()
            "remember":
                nav.saved_home=true
                nav.home=window.position
                nav.note="已保存当前位置"
            "home","recall":
                menu.hide()
                nav.cancel(self,6.)
                body.stop(Vector2(window.position))
                if id=="recall": _center()
                elif nav.saved_home:
                    var i:=Physics.select_screen(nav.home+window.size/2,screens)
                    _monitor(i)
                    body.stop(Vector2(nav.home))
                    _keep_reachable()
            "reset_nav": reset_settings()
            "test_play":
                menu.hide()
                quick(nav.test_index)
            "debug": toggle_debug()
            _:
                if id in ["center","reset","pat","pose","sleep"]: nav.cancel(self)
                if id=="auto_sleep" and brain.auto_sleep and nav.stage in [Phase.DOZE,Phase.SLEEP]:
                    nav.cancel(self)
                    _sleep_switch()
                if id=="autonomy" and brain.enabled and nav.active() and nav.stage!=Phase.SLEEP:
                    nav.cancel(self)
                super(id)
                if id.begins_with("level"): nav.schedule(self)
                return
    _changed()
    update_title()
    if menu.visible: menu.sync(self)

func apply_face() -> void:
    var saved:=gaze
    if nav_eyes!=Vector2.ZERO and look_index==0:
        gaze=nav_eyes
        if nav.swimming() and follow_pointer:
            gaze+=tracking*maxf(0.,1.-absf(gaze.x)-absf(gaze.y))
    super()
    gaze=saved

func advance_idle(dt: float) -> void:
    var real_dt:=minf(.25,frame_time if frame_time>0. else dt)
    mask_clock+=real_dt
    if idle_paused or selecting: return
    flippers.undo(self)
    if flippers.sock_fit>0.:
        for sock in walker.socks: sock.set_blend_shape_value(0,walker.sock_fit)
        flippers.sock_fit=0.
    if nav.stage!=Phase.REST: walker.swing_fade=move_toward(walker.swing_fade,0.,real_dt*4.)
    super(dt)
    if not desktop_ready: return
    if nav.swimming() and nav.flags.bubbles and DisplayServer.get_name()!="headless":
        if not bubbles:
            bubbles=WakeFX.new()
            bubbles.hide()
            add_child(bubbles)
        bubbles.advance(self,real_dt)
    elif bubbles and (bubbles.visible or not bubbles.first):
        bubbles.clear_wake()
    var swim=nav.swim
    if swim.fade>0.:
        if not nav.swimming(): swim.fade=maxf(0.,swim.fade-real_dt/.26)
        if swim.fade>0.:
            flippers.draw_pose(self,swim,smoothstep(0.,1.,swim.fade))
            for sock in walker.socks: sock.set_blend_shape_value(0,maxf(flippers.sock_fit,walker.sock_fit))
        if swim.fade<=0. or _moved(_outline_points()): _invalidate()
    # The P9 tail channel swings down. At the desktop floor, redirect
    # its roll upward through P15's bounded, reversible joint layer.
    if nav.mode!=Mode.FIXED and body.grounded and current_clip<0 and not _busy() and motion.pose.w>0.:
        for j in range(1,4):
            var roll:=2.75*motion.pose.w*j
            walker._turn(self,"TailA"+str(j),Vector3(0.,0.,roll))
            walker._turn(self,"TailB"+str(j),Vector3(0.,0.,-roll))
    var look:=Vector2.ZERO
    if nav.swimming():
        look=swim.glance(nav.elapsed)
    elif nav.stage==Phase.LOOK and current_clip<0:
        var weight:=sin(PI*clampf(nav.elapsed/.46,0.,1.))
        look.x=signf(nav.target.x-nav.surface.point(self).x)*weight*.78
        walker._turn(self,"HeadMain",Vector3(0.,look.x*1.65,0.))
    elif nav.stage==Phase.OBSERVE and current_clip<0:
        # Same screen-to-rig projection and downward-positive gaze as P10.
        var joint:=rig.get_bone_global_pose(head)
        var point:=camera.unproject_position(rig.to_global(joint*Vector3(0.,.24,.42)))
        var delta:=nav.roam.pointer-Vector2(window.position)-point
        var axes:=camera.global_basis.inverse()*rig.global_basis*joint.basis
        var ray:=Vector3(delta.x,-delta.y,0.)
        var aim:=Vector2(ray.dot(axes.x),-ray.dot(axes.y)).normalized()
        aim/=maxf(1.,absf(aim.x)+absf(aim.y))
        var fade:=1.-smoothstep(.82,nav.Roam.OBSERVE,nav.elapsed)
        look=aim*smoothstep(0.,.20,nav.elapsed)*fade*.88
        var yaw:=aim.x*smoothstep(.18,.61,nav.elapsed)*fade
        walker._turn(self,"HeadMain",Vector3(0.,1.32*yaw,0.))
    if nav_eyes!=look:
        nav_eyes=look
        var refresh:=dirty
        apply_face()
        dirty=refresh # The pupil offsets do not change the alpha mask.

func shutdown() -> void:
    if bubbles: bubbles.clear_wake()
    sensor.stop()
    super()

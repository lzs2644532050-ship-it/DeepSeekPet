extends "res://scripts/p12_desktop.gd"

const Brain := preload("res://scripts/p13_brain.gd")
const Clips := preload("res://scripts/p13_activity.gd")
const Settings := preload("res://scripts/p13_preferences.gd")
const BehaviorMenu := preload("res://scripts/p13_menu.gd")
const Act := Brain.Act
const Priority := Brain.Priority
const SPEEDS := [1.,10.,60.]

var brain := Brain.new()
var motion := Clips.new()
var owner_priority := Priority.IDLE
var dev := "--p13-dev" in OS.get_cmdline_user_args()
var speed := 0
var dev_clip := 0
var joints := {}
var feedback_time := 0.

func _init() -> void:
    # P10 creates a PopupPanel before _ready. Replace that unattached node
    # once, before its signals, user preferences and native window are bound.
    menu.free()
    menu = BehaviorMenu.new()
    preferences = Settings.new()
    action = motion
    if dev: preferences.path = "user://desktop_p13_test.cfg"

func _ready() -> void:
    super()
    if not desktop_ready: return
    for i in rig.get_bone_count():
        var joint := String(rig.get_bone_name(i))
        joints[joint] = i
        if joint in ["ScarfEnd","Forearm_L","Forearm_R","TailA2","TailB2"]:
            landmarks.append(i)
    if dev: brain.rng.seed = 130013
    _schedule()
    update_title()
    print("P13 ready. Autonomous=",brain.enabled," level=",brain.level," sleep=",brain.auto_sleep,
        " delay=",sleep_after," dev=",dev," settings=",preferences.path)
    if dev and "--p13-review" in OS.get_cmdline_user_args():
        add_child(load("res://scripts/p13_review.gd").new())

func behavior_name() -> String:
    return Brain.NAMES[motion.current()]

func update_title() -> void:
    if not active: return
    var label := "DeepSeekPet P13" + (" · 测试 ×%d"%SPEEDS[speed] if dev else "")
    var status := "暂停" if idle_paused else behavior_name()
    var caption := "%s  /  %s  %s  %s"%[label,"B" if b_tail.visible else "A",LABELS[expression],status]
    if window.title!=caption: window.title=caption

func _schedule() -> void:
    brain.schedule()

func _watching() -> bool:
    return follow_pointer and look_index==0 and expression!=5 and tracking.length()>.12

func _can_begin(priority: int) -> bool:
    return _can_touch() and gesture==MOUSE_BUTTON_NONE and priority>=owner_priority

# Extension point for future locomotion. No movement or landing is synthesized
# here. A future controller can reserve an interval and release it on completion.
var posture: StringName = &""

func reserve_posture(id: StringName) -> bool:
    if id not in [&"land",&"walk",&"sit",&"rise"]: return false
    var rank := Priority.REQUIRED if id==&"land" else Priority.AUTO
    if not _can_begin(rank) or action.kind==Activity.Kind.SLEEP: return false
    _fade_out()
    posture = id
    owner_priority = rank
    return true

func finish_posture() -> void:
    posture = &""
    owner_priority = Priority.IDLE
    _schedule()

func _fade_out() -> void:
    posture = &""
    owner_priority = Priority.IDLE
    if motion.current()!=Act.IDLE:
        motion.begin(Activity.Kind.IDLE)
    update_title()

func _play(id: int, priority: int) -> bool:
    if not _can_begin(priority): return false
    if id == Act.PAT:
        if cooldown>0.: return false
        cooldown = 1.35
        if motion.joy<=.001: feedback_time = 0.
        brain.interact(true)
    if priority == Priority.INTERACTION:
        quiet = 0.
        brain.record(id,false)
    posture = &""
    owner_priority = priority as Priority
    var direction := -1. if tracking.x>=0. else 1.
    if id==Act.SCAN: direction = 1. if brain.rng.randf()<.5 else -1.
    motion.play(id,direction)
    update_title()
    return true

func _wake() -> void:
    quiet = 0.
    _fade_out()
    brain.wake()

# This is also the entry used by P10's menu shortcuts and the P9 tap/stroke.
func _start(next: Activity.Kind) -> void:
    if next==Activity.Kind.IDLE:
        _wake()
    else:
        _play(next,Priority.INTERACTION)

func _user_active() -> void:
    quiet = 0.
    brain.interact()
    if action.kind==Activity.Kind.SLEEP:
        _wake()
    elif owner_priority==Priority.AUTO:
        _fade_out()

func _schedule_idle(dt: float) -> void:
    if detail or pose_index!=0 or gesture!=MOUSE_BUTTON_NONE or posture!=&"": return
    # Developer fast-forward affects decisions and needs only. Motion and
    # interpolation always run in real seconds, including the 1.35 s pat guard.
    var step: float = dt*SPEEDS[speed]
    if action.kind!=Activity.Kind.SLEEP: quiet += step
    var id := brain.decide(step,motion.current(),owner_priority,not motion.moving(),
        _watching(),quiet,sleep_after)
    if id!=Act.IDLE: _play(id,Priority.AUTO)

func advance_idle(dt: float) -> void:
    if idle_paused or garment_key==KEY_K: return
    if signs.visible or action.kind in [Activity.Kind.PAT,Activity.Kind.SLEEP]:
        feedback_time += dt
    else:
        feedback_time = 0.
    var before := motion.current()
    var previous := motion.angles
    var face := motion.face
    super(dt)
    if not previous.is_empty() or not motion.angles.is_empty():
        _apply_joints(previous)
        if not dirty and (landmarks.is_empty() or _moved(_outline_points())): _invalidate()
        _update_signs()
    if face!=motion.face: apply_face()
    if before!=motion.current():
        if motion.current()==Act.IDLE and posture==&"": owner_priority = Priority.IDLE
        update_title()
        if menu.visible: menu.sync(self)

func _update_signs() -> void:
    # begin() resets the clip clock. Keep the existing hearts and Zs on their
    # trajectories when an input interrupts them before they finish fading.
    super()
    if signs.visible: signs.time = feedback_time

func _apply_joints(previous: Dictionary) -> void:
    # Always recompute from rest. Reuse P9 channels during blends and write
    # disappearing joints once more to remove their final residual angle.
    var names := previous.duplicate()
    names.merge(motion.angles,true)
    for joint in names:
        var i: int = joints[joint]
        var q := Quaternion.IDENTITY
        if i in channels:
            for channel in channels[i]:
                q *= Quaternion(channel[1],channel[2]*motion.pose[channel[0]])
        var axis: Vector3 = motion.angles.get(joint,Vector3.ZERO)
        if not axis.is_zero_approx():
            var local := rig.get_bone_global_rest(i).basis.inverse()*axis
            q *= Quaternion(local.normalized(),deg_to_rad(axis.length()))
        # Clamp the combined rotation, including interruptions between clips.
        var limit := deg_to_rad(float(limits[joint]))
        var angle := q.get_angle()
        if angle>limit: q = Quaternion.IDENTITY.slerp(q,limit/angle)
        rig.set_bone_pose_rotation(i,rig.get_bone_rest(i).basis.get_rotation_quaternion()*q)

func apply_face() -> void:
    if not active: return
    var base := blink
    var pointer := tracking
    if eye_state==0: blink = maxf(blink,motion.face.x)
    tracking *= 1.-motion.face.w
    super()
    tracking = pointer
    blink = base
    if expression!=0 or (motion.face.y==0. and motion.face.z==0.): return
    var room := maxf(0.,1.-motion.rest-motion.joy)
    for part in [pieces.Smile,pieces.Tongue]:
        part.set_blend_shape_value(part.find_blend_shape_by_name("Surprise"),motion.face.y*room)
        part.set_blend_shape_value(part.find_blend_shape_by_name("Laugh"),motion.joy+motion.face.z*room)

func _defaults() -> void:
    brain = Brain.new()
    if dev: brain.rng.seed = 130013
    speed = 0
    dev_clip = 0
    sleep_after = 180.
    _schedule()
    super()
    update_title()

func set_pose(index: int) -> void:
    if not desktop_ready or index!=0:
        super(index)
        return
    # R resets settings immediately but releases a gesture pose smoothly.
    _cancel_touch()
    _fade_out()
    quiet = 0.
    cooldown = 0.
    preview = 0
    apply_face()

func _cycle_speed() -> void:
    speed = (speed+1)%SPEEDS.size()
    update_title()
    print("P13 simulation x",SPEEDS[speed])

func _menu_command(id: String) -> void:
    if dev and id in ["prev_clip","next_clip","play_clip","speed"]:
        match id:
            "speed": _cycle_speed()
            "play_clip": _play(Brain.PREVIEWS[dev_clip],Priority.INTERACTION)
            _: dev_clip = posmod(dev_clip+(-1 if id=="prev_clip" else 1),Brain.PREVIEWS.size())
        menu.sync(self)
        return
    match id:
        "autonomy":
            brain.enabled = not brain.enabled
            if not brain.enabled and owner_priority==Priority.AUTO and motion.current()!=Act.SLEEP:
                _fade_out()
        "auto_sleep":
            brain.auto_sleep = not brain.auto_sleep
            if not brain.auto_sleep and motion.current()==Act.SLEEP and owner_priority==Priority.AUTO:
                _wake()
        "level0","level1","level2":
            brain.level = id.right(1).to_int() as Brain.Level
        "earlier","later","delay":
            var times := Settings.TIMES
            var i := times.find(int(sleep_after))
            i = clampi(i+(-1 if id=="earlier" else 1),0,times.size()-1)
            sleep_after = 180. if id=="delay" else float(times[i])
        _:
            if id not in ["close","quit","pause"] and not idle_paused: quiet = 0.
            super(id)
            return
    quiet = 0.
    _schedule()
    _changed()
    menu.sync(self)

func _input(event: InputEvent) -> void:
    if not desktop_ready or closing: return
    var pressed: bool = event is InputEventKey and event.pressed and not event.echo
    if pressed and not menu.visible:
        if dev and event.ctrl_pressed and event.keycode>=KEY_0 and event.keycode<=KEY_9:
            _boost()
            dev_clip = posmod(event.keycode-KEY_1,10)
            _play(Brain.PREVIEWS[dev_clip],Priority.INTERACTION)
            return
        if dev and event.keycode==KEY_F9:
            _cycle_speed()
            return
        if gesture!=MOUSE_BUTTON_NONE and event.keycode in [KEY_S,KEY_U,KEY_A]: return
    var was := gesture
    super(event)
    if was==MOUSE_BUTTON_NONE and gesture!=MOUSE_BUTTON_NONE:
        # P9 has already decided whether the press may turn into a head tap.
        # A release is still allowed to start PAT, even during this fade.
        _fade_out()

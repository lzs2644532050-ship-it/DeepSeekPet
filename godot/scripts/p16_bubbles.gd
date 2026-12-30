extends Window

# Godot uses the pet's native region for both clipping and hit-testing.
# Keep the wake on a separate input-transparent, non-activating surface.
const CAP:=7
var canvas:=Control.new()
var rng:=RandomNumberGenerator.new()
var centres:=PackedVector2Array()
var radii:=PackedFloat32Array()
var ages:=PackedFloat32Array()
var lives:=PackedFloat32Array()
var drifts:=PackedFloat32Array()
var next:=.38
var emitted:=0
var count:=0
var unit:=1.
var last_pos:=Vector2i.ZERO
var first:=true
var helper:=-1
var deadline:=0
var ready_for_input:=false
var disabled:=false

func _ready() -> void:
    title="DeepSeekPet · 水泡"
    force_native=true
    borderless=true
    unresizable=true
    transparent=true
    transparent_bg=true
    unfocusable=true
    mouse_passthrough=true
    exclusive=false
    canvas.mouse_filter=Control.MOUSE_FILTER_IGNORE
    add_child(canvas)
    canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    canvas.draw.connect(paint)
    for arr in [centres,radii,ages,lives,drifts]: arr.resize(CAP)
    if get_parent().dev: rng.seed=160316
    else: rng.randomize()

func clear_wake() -> void:
    if visible: hide()
    ready_for_input=false
    lives.fill(0.)
    count=0
    next=.38
    first=true

func spawn(at: Vector2,radius: float,direction: float) -> void:
    for i in CAP:
        if lives[i]<=0.:
            centres[i]=at
            radii[i]=radius*unit
            drifts[i]=direction*rng.randf_range(6.,19.)
            ages[i]=0.
            lives[i]=rng.randf_range(.91,1.47)
            emitted+=1
            return

func advance(p,dt: float) -> void:
    if disabled: return
    var swim=p.nav.swim
    var edge:int=p.window.size.y
    var loc:Vector2i=p.window.position
    var shift:=Vector2(last_pos-loc)
    last_pos=loc
    unit=edge/640.
    next-=dt
    if next<=0. and swim.part!=swim.Part.LAND:
        var side:float=-1. if sin(p.pivot.rotation.y)>=0. else 1.
        var at:=Vector2(.5+side*rng.randf_range(.322,.362),rng.randf_range(.51,.67))*edge
        if first and swim.part==swim.Part.START: at=Vector2(.5+side*.195,.17)*edge
        spawn(at,rng.randf_range(8.6,12.2),side)
        if rng.randf()<.63: spawn(at+Vector2(19.*side,21.)*unit,rng.randf_range(4.5,7.1),side)
        next=rng.randf_range(.46,.85) if swim.stroke>.35 else rng.randf_range(.82,1.34)
        first=false
    count=0
    for i in CAP:
        if lives[i]<=0.: continue
        if ages[i]>0.: centres[i]+=shift*.53
        ages[i]+=dt
        centres[i]+=Vector2(drifts[i]+6.*sin(ages[i]*5.),-49.-radii[i]/unit)*dt*unit
        var pos:=centres[i]
        if ages[i]>=lives[i] or pos.x<0. or pos.x>edge or pos.y<0. or pos.y>edge or \
            (absf(pos.x-.5*edge)<.255*edge and pos.y>.285*edge and pos.y<.61*edge):
            lives[i]=0.
        else: count+=1
    if count==0:
        if visible: canvas.queue_redraw()
        return
    if always_on_top!=p.window.always_on_top: always_on_top=p.window.always_on_top
    if not visible:
        # Initialise a 1 px window over our own body until Windows confirms
        # WS_EX_TRANSPARENT. Never expose a full interactive rectangle.
        size=Vector2i.ONE
        position=loc+p.window.size/2
        show()
        refresh_input()
    sync_layer()

func refresh_input() -> void:
    var exe:=ProjectSettings.globalize_path("res://../tools/P16Wake.exe").simplify_path()
    var hwnd:=DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE,get_window_id())
    ready_for_input=false
    deadline=Time.get_ticks_msec()+2000
    helper=OS.create_process(exe,[str(OS.get_process_id()),str(hwnd)]) if FileAccess.file_exists(exe) else -1

func sync_layer() -> void:
    if not visible: return
    if not ready_for_input:
        var pending:=helper>=0 and OS.is_process_running(helper)
        if pending and Time.get_ticks_msec()<deadline: return
        var status:=OS.get_process_exit_code(helper) if helper>=0 and not pending else -1
        if status!=0:
            disabled=true
            clear_wake()
            push_warning("P16 bubble viewport unavailable "+str(status))
            return
        ready_for_input=true
    var target:Window=get_parent().window
    if size!=target.size: size=target.size
    if position!=target.position: position=target.position
    canvas.queue_redraw()

func paint() -> void:
    for i in CAP:
        if lives[i]<=0.: continue
        var t:=ages[i]/lives[i]
        var alpha:=smoothstep(0.,.12,t)*(1.-smoothstep(.50,1.,t))
        var r:=radii[i]*(1.-.38*t)
        var at:=centres[i]
        var pad:=minf(minf(at.x,size.x-at.x),minf(at.y,size.y-at.y))
        alpha*=smoothstep(.5,1.6,pad/r)
        canvas.draw_circle(at,r,Color(.42,.83,1.,.33*alpha),true,-1.,true)
        canvas.draw_arc(at,r,0.,TAU,32,Color(.37,.72,1.,.92*alpha),maxf(1.,1.7*unit),true)
        canvas.draw_arc(at,r*.74,.12,1.64,12,Color(.91,1.,1.,.86*alpha),maxf(.88,unit),true)
        canvas.draw_circle(at-Vector2(.31,.39)*r,r*.23,Color(1.,1.,1.,.96*alpha),true,-1.,true)

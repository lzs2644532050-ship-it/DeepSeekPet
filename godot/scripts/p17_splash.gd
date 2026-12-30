extends Node

var visible:=false
var size:=Vector2i.ZERO
var position:=Vector2i.ZERO
var ready_for_input:=false
var disabled:=false
var count:=0
var emitted:=0
var unit:=1.
var rng:=RandomNumberGenerator.new()
var pipe:={}
var handle:=0
var timeout:=0
var input:=PackedByteArray()
var queued:=false
var review:="--p17-review" in OS.get_cmdline_user_args()

# Native pass-through surface, isolated from the pet's alpha and ID passes.
# Positions are in 640-unit viewport space, with room above the hood.
const LIMIT:=24
const DROP:=0
const PEARL:=1
const DREAM:=2
const ORIGIN:=Vector2(70.,-135.)
const EXTENT:=Vector2(500.,510.)
var pool:Array[Dictionary]=[]
var peak:=0
var linger:=0.
var launches:=0
var bursts:=0
var drop:String
var glitter:String
var orb:String

static func icon(shapes: String) -> String:
    var image:=Image.new()
    image.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="96" height="96" viewBox="0 0 48 48">'+shapes+'</svg>')
    return Marshalls.raw_to_base64(image.save_png_to_buffer())

func _ready() -> void:
    rng.randomize()
    drop=icon('<path d="M3 24Q18 12 28 12a12 12 0 1 1 0 24Q18 36 3 24Z" fill="#56caff" stroke="#2467c8" stroke-width="2.4"/><path d="M12 24Q23 12 32 16Q41 20 35 26Q26 29 12 24Z" fill="#bdefff"/><ellipse cx="30" cy="18.5" rx="4" ry="2.5" fill="white"/>')
    glitter=icon('<path d="M24 2Q27 21 46 24Q27 27 24 46Q21 27 2 24Q21 21 24 2Z" fill="white" stroke="#89dfff" stroke-width="2"/>')
    orb=icon('<circle cx="24" cy="24" r="21" fill="#a1d9ff" fill-opacity=".18" stroke="#65bafe" stroke-width="3"/><path d="M9 18Q12 11 18 9M23 40Q35 41 40 29" stroke="white" stroke-width="3" fill="none" stroke-linecap="round"/><circle cx="25" cy="9" r="2.5" fill="white"/>')
    if review or get_parent().dev: rng.seed=170017
    for i in LIMIT: pool.append({"life":0.})

func stop() -> void:
    for d in pool: d.life=0.
    linger=0.
    count=0
    hide()

func hide() -> void:
    if not visible: return
    visible=false
    if ready_for_input: transmit("H")

func transmit(command: String) -> void:
    pipe.stdio.store_buffer((command+"\n").to_ascii_buffer())

func close() -> void:
    stop()
    if not pipe.is_empty():
        if ready_for_input: transmit("Q")
        pipe.stdio.close()
        pipe.clear()
    ready_for_input=false
    input.clear()

func _exit_tree() -> void:
    close()

func unavailable() -> void:
    disabled=true
    if not pipe.is_empty():
        print("P17Water status ",OS.get_process_exit_code(pipe.pid)," stderr ",pipe.stderr.get_buffer(2048).get_string_from_utf8())
    close()
    push_warning("P17Water unavailable. Joint reactions remain enabled.")

func start_layer(p) -> void:
    visible=true
    if not pipe.is_empty(): return
    var exe:=ProjectSettings.globalize_path("res://../tools/P17Water.exe").simplify_path()
    var hwnd:=DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE,p.window.get_window_id())
    if FileAccess.file_exists(exe):
        pipe=OS.execute_with_pipe(exe,[str(OS.get_process_id()),str(hwnd),drop,glitter,orb,"review" if review else "live"],false)
    if pipe.is_empty():
        unavailable()
        return
    timeout=Time.get_ticks_msec()+2500
    launches+=1

# Packet one is the HWND. Only the isolated test runner requests PNGs of
# the helper's own surface. Neither path captures the user's screen.
func receive() -> PackedByteArray:
    input.append_array(pipe.stdio.get_buffer(16384))
    if input.size()<4: return PackedByteArray()
    var length:=input.decode_u32(0)
    if input.size()<length+4: return PackedByteArray()
    var packet:=input.slice(4,4+length)
    input=input.slice(4+length)
    return packet

func review_image() -> Image:
    if not review or not ready_for_input: return null
    transmit("P")
    var end:=Time.get_ticks_msec()+1800
    while Time.get_ticks_msec()<end:
        var bytes:=receive()
        if not bytes.is_empty():
            var img:=Image.new()
            if img.load_png_from_buffer(bytes)==OK: return img
            break
        await get_tree().process_frame
    return null

func send(p,at: Vector2,kind: int,big:=false) -> void:
    if disabled: return
    unit=p.window.size.y/640.
    var origin:=at/unit-ORIGIN
    var space:=float(p.window.position.y+at.y-p.body.area.position.y)/unit
    var clearance:=clampf(space/70.,0.,1.)
    var amount:= (13 if big else 6) if kind==DROP else (2 if kind==DREAM else 4)
    var index:=0
    for d in pool:
        if d.life>0.: continue
        var lane:=2.*index/(amount-1.)-1.
        d.start=origin
        d.kind=kind
        d.clearance=clearance
        d.age=-rng.randf_range(0.,.085) if kind==DROP else -.17*index
        d.phase=rng.randf_range(0.,TAU)
        if kind==DROP:
            var y:float=(138. if big else 78.)*(1.-.43*absf(lane))*rng.randf_range(.85,1.1)
            d.height=minf(y,maxf(0.,space-13.))*rng.randf_range(.82,1.)
            d.dx=lane*(157. if big else 105.)+rng.randf_range(-9.,9.)
            d.radius=rng.randf_range(4.3,8.5) if big else rng.randf_range(4.1,6.4)
            d.life=.63+sqrt(d.height)*.022
        else:
            d.life=rng.randf_range(1.5,2.1) if kind==DREAM else rng.randf_range(.85,1.32)
            d.radius=rng.randf_range(11.,17.) if kind==DREAM else rng.randf_range(5.,10.5)
            d.dx=lane*32.+rng.randf_range(-8.,8.)
            d.height=minf(rng.randf_range(80.,124.),maxf(0.,space-14.))
        emitted+=1
        count+=1
        index+=1
        if index==amount: break
    peak=maxi(peak,count)
    if index>0:
        bursts+=1
        linger=.65
        if not visible: start_layer(p)

func advance(p,dt: float) -> void:
    if disabled or not visible: return
    if not ready_for_input:
        var packet:=receive()
        if packet.size()==8:
            handle=packet.decode_u64(0)
            ready_for_input=handle!=0
        elif Time.get_ticks_msec()>timeout:
            unavailable()
        if not ready_for_input: return
    if not OS.is_process_running(pipe.pid):
        unavailable()
        return
    unit=p.window.size.y/640.
    position=p.window.position+Vector2i((ORIGIN*unit).round())
    size=Vector2i((unit*EXTENT).ceil())
    if count==0:
        linger-=dt
        if linger<=0.: hide()
        return
    count=0
    for d in pool:
        if d.life<=0.: continue
        d.age+=dt
        if d.age>=d.life: d.life=0.
        else: count+=1
    if not queued:
        queued=true
        RenderingServer.frame_pre_draw.connect(paint,CONNECT_ONE_SHOT)

func centre(d: Dictionary,t: float) -> Vector2:
    var travel:=Vector2(d.dx*t,-d.height*t)
    if d.kind==DROP:
        travel.y=-4.*d.height*t*(1.-t)+32.*t*t+46.*(1.-d.clearance)*sin(t*2.5)
    else:
        travel.x+=sin(t*6.+d.phase)*7.*sin(t*PI)
        travel.y+=(1.-d.clearance)*34.*sin(t*2.)
    return (d.start+travel)*unit

func sprite(kind: int,at: Vector2,dims: Vector2,angle: float,alpha: float) -> String:
    return " %d %d %d %d %d %d %d"%[kind,roundi(at.x*10.),roundi(at.y*10.),roundi(dims.x),roundi(dims.y),roundi(rad_to_deg(angle)*10.),roundi(alpha*255.)]

func paint() -> void:
    queued=false
    if not visible or not ready_for_input: return
    var packet:="%d %d %d %d %d"%[position.x,position.y,size.x,size.y,int(get_parent().window.always_on_top)]
    for d in pool:
        if d.life<=0. or d.age<0.: continue
        var t:float=d.age/d.life
        var pos:=centre(d,t)
        var r:float=unit*d.radius*(1.-.21*t)
        var fade:=smoothstep(0.,.09,t)*(1.-smoothstep(.68,1.,t))
        var pad:=minf(minf(pos.x,size.x-pos.x),minf(pos.y,size.y-pos.y))
        var work:Rect2i=get_parent().body.area
        fade*=smoothstep(1.,2.1,minf(pad,position.y+pos.y-work.position.y)/r)
        if d.kind==DROP:
            var v:=Vector2(d.dx,-4.*d.height*(1.-2.*t)+64.*t+115.*(1.-d.clearance)*cos(t*2.5))
            var angle:=v.angle()
            var stretch:=1.+.47*minf(1.,v.length()/300.)
            packet+=sprite(0,pos,Vector2(stretch,1.)*4.*r,angle,fade)
            if d.radius>6.6 and t>.21 and t<.68:
                var star:=pos+Vector2(1.8,-1.35)*r
                var ray:=r*.85*sin((t-.21)*PI/.47)
                if ray>.6:
                    packet+=sprite(1,star,Vector2.ONE*2.*ray,0.,fade)
        else:
            packet+=sprite(2,pos,Vector2.ONE*r*2.24,0.,fade)
    transmit(packet)

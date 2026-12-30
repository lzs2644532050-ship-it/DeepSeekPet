extends RefCounted

# One display at a time, in the very same pixel coordinate system used by
# DisplayServer. The transparent window can extend past the usable area.
enum Mode { FLOAT, GRAVITY }
enum Strength { SOFT, NORMAL, STRONG }
const STEP := 1./120.
const MAX_BOUNCES := 2
const MAX_SPEED := 2050.
const GAIN := [.68,1.,1.30]
signal impact(normal: Vector2, approach: float)
signal stepped(dt: float)

var mode := Mode.FLOAT
var strength := Strength.NORMAL
var position := Vector2.ZERO
var velocity := Vector2.ZERO
var running := false
var grounded := false
var rebounds := 0
var scale := 1.
var area := Rect2i()
var low := Vector2.ZERO
var high := Vector2.ZERO
var remainder := 0.

func gain() -> float:
    return GAIN[strength]

static func select_screen(point: Vector2i, screens: Array[Rect2i]) -> int:
    var best := 0
    var nearest := INF
    for i in screens.size():
        var screen := screens[i]
        if screen.has_point(point): return i
        var d := Vector2(point).distance_squared_to(Vector2(point.clamp(screen.position,screen.end-Vector2i.ONE)))
        if d<nearest:
            nearest=d
            best=i
    return best

func configure(work: Rect2i, silhouette: Rect2i, soles: int, edge: int, dpi: float) -> void:
    if not work.has_area() or not silhouette.has_area(): return
    area = work
    scale = clampf(sqrt(maxf(.25,edge/640.)*dpi),.5,2.6)
    var bottom := maxi(silhouette.end.y,soles)
    low = Vector2(work.position-silhouette.position)
    high = Vector2(work.end-Vector2i(silhouette.end.x,bottom)).max(low)

func constrain() -> void:
    position = position.clamp(low,high)
    if grounded: position.y=high.y

func drag_to(origin: Vector2i, offset: Vector2i, screens: Array[Rect2i], index: int) -> void:
    grounded=false
    var desired := Vector2(origin+offset)
    position=desired.clamp(low,high)
    if screens.size()<2: return
    # A shared monitor edge must not trap the grab point. Permit overhang
    # across an adjacent display only where the visible shape overlaps it.
    var current := screens[index]
    var image := Rect2i(Vector2i(desired-low)+area.position,area.size-Vector2i(high-low))
    for other in screens:
        if other==current: continue
        var across_y := image.position.y<other.end.y and image.end.y>other.position.y
        var across_x := image.position.x<other.end.x and image.end.x>other.position.x
        if across_y and ((other.end.x==current.position.x and desired.x<low.x) or \
                (other.position.x==current.end.x and desired.x>high.x)):
            position.x=desired.x
        if across_x and ((other.end.y==current.position.y and desired.y<low.y) or \
                (other.position.y==current.end.y and desired.y>high.y)):
            position.y=desired.y

func stop(at: Vector2) -> void:
    position = at
    velocity = Vector2.ZERO
    running = false
    grounded = false
    rebounds = 0
    remainder = 0.

func launch(at: Vector2, measured: Vector2) -> void:
    stop(at)
    constrain()
    var carry := .32 if mode==Mode.FLOAT else .58
    if measured.is_finite() and measured.length()>42.*scale:
        velocity = (measured*(carry*gain())).limit_length(MAX_SPEED*scale)
    running = mode==Mode.GRAVITY or velocity!=Vector2.ZERO

func advance(dt: float, animate := false) -> void:
    if not running and not animate: return
    if not is_finite(dt) or dt<=0.: return
    # Bound the work after machine suspend. All ordinary refresh rates share
    # one fixed simulation clock, including the tail and landing envelopes.
    remainder += minf(dt,.25)
    while remainder+1.e-9>=STEP:
        remainder -= STEP
        if running: _integrate()
        if animate: stepped.emit(STEP)

func _integrate() -> void:
    var falling := mode==Mode.GRAVITY
    var gravity := 2650.*scale*sqrt(gain())
    var drag := (11. if grounded else 1.85) if falling else 7.8
    velocity.x *= exp(-drag*STEP)
    if grounded:
        velocity.y=0.
        position.y=high.y
    elif falling:
        velocity.y = (velocity.y+gravity*STEP)*exp(-.27*STEP)
    else:
        velocity.y *= exp(-drag*STEP)
    velocity = velocity.limit_length(MAX_SPEED*scale)
    position += velocity*STEP
    if position.x<=low.x and velocity.x<0.: _bounce(Vector2.RIGHT)
    if position.x>=high.x and velocity.x>0.: _bounce(Vector2.LEFT)
    if position.y<=low.y and velocity.y<0.: _bounce(Vector2.DOWN)
    if position.y>=high.y and velocity.y>0.: _bounce(Vector2.UP)
    constrain()
    if (not falling or grounded) and velocity.length()<=8.*scale:
        velocity=Vector2.ZERO
        running=false

func _bounce(normal: Vector2) -> void:
    var speed := -velocity.dot(normal)
    var return_speed := speed*(.24 if normal==Vector2.UP else .32)*gain()
    var floor_hit := normal==Vector2.UP and mode==Mode.GRAVITY
    # A short return keeps knee compression in contact with the work area.
    if floor_hit: return_speed=minf(return_speed*.54,136.*scale)
    var threshold := (85. if floor_hit else 55.)*scale
    velocity += normal*speed
    if return_speed>threshold and rebounds<MAX_BOUNCES:
        rebounds+=1
        velocity+=normal*return_speed
    elif normal==Vector2.UP and mode==Mode.GRAVITY:
        grounded=true
    if normal==Vector2.UP: velocity.x*=.65
    if speed>45.*scale: impact.emit(normal,speed/scale)

extends RefCounted

# Positions are global desktop pixels. Keep integer microseconds until the
# regression to avoid loss of precision in long-running desktop sessions.
const HORIZON := 100000
const MIN_SPAN := 10000
const STOP := 55000
var times: Array[int] = []
var points: Array[Vector2] = []
var last_move := 0
var suspect := false
var candidate := Vector2.ZERO
var suspect_time := 0

func clear() -> void:
    times.clear()
    points.clear()
    last_move = 0
    suspect = false

func _start(point: Vector2, now: int) -> void:
    clear()
    times.append(now)
    points.append(point)
    last_move = now

func push(point: Vector2, now: int, dpi: float) -> bool:
    if not point.is_finite() or now<0: return false
    if times.is_empty():
        _start(point,now)
        return true
    var gap: int = now-times.back()
    if gap<0: return false
    if gap>HORIZON:
        _start(point,now)
        return true
    var distance := point.distance_to(points.back())
    if distance>dpi*(58.+.012*gap):
        # Ignore one corrupt sample. A confirmed monitor/cursor warp starts
        # a new track at rest, never a throw across the desktop.
        if suspect and now>suspect_time and point.distance_to(candidate)<=dpi*(58.+.012*(now-suspect_time)):
            _start(point,now)
            return true
        suspect = true
        candidate = point
        suspect_time = now
        return false
    suspect = false
    if distance>.01: last_move=now
    if gap<1500:
        points[-1] = point
        return true
    while not times.is_empty() and now-times.front()>HORIZON:
        times.pop_front()
        points.pop_front()
    times.append(now)
    points.append(point)
    return true

func estimate(now: int) -> Vector2:
    if suspect or times.size()<2 or now<times.back() or now-last_move>=STOP: return Vector2.ZERO
    var first := 0
    while first<times.size() and now-times[first]>HORIZON: first+=1
    if first>=times.size()-1 or times.back()-times[first]<MIN_SPAN: return Vector2.ZERO
    var sum := 0.
    var squares := 0.
    var product := Vector2.ZERO
    var total := Vector2.ZERO
    for i in range(first,times.size()):
        var t := (times[i]-now)*.000001
        var d: Vector2 = points[i]-points.back()
        sum += t
        squares += t*t
        total += d
        product += t*d
    var n := float(times.size()-first)
    var spread := squares-sum*sum/n
    if spread<.000001: return Vector2.ZERO
    return (product-total*(sum/n))/spread

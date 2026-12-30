extends RefCounted

# Store normal desktop choices only. Temporary inspection, paused or sleeping
# states must never strand a pet in a hidden or non-interactive view.
const FILE := "user://desktop_p10.cfg"
const SCHEMA := 1
var path := FILE
var message := ""

static func monitor_for(point: Vector2i, screens: Array[Rect2i]) -> Rect2i:
    var best := screens[0]
    var distance := INF
    for bounds in screens:
        if bounds.has_point(point): return bounds
        var nearest := point.clamp(bounds.position, bounds.end-Vector2i.ONE)
        var d := Vector2(point).distance_squared_to(Vector2(nearest))
        if d < distance:
            distance = d
            best = bounds
    return best

static func work_areas() -> Array[Rect2i]:
    var result: Array[Rect2i] = []
    for i in DisplayServer.get_screen_count():
        var area := DisplayServer.screen_get_usable_rect(i)
        if area.has_area(): result.append(area)
    if result.is_empty(): result.append(Rect2i(0,0,1280,720))
    return result

static func fit(pos: Vector2i, requested: int, screens: Array[Rect2i]) -> Rect2i:
    var edge := clampi(requested, 224, 1536)
    var area := monitor_for(pos+Vector2i.ONE*(edge/2), screens)
    var size := Vector2i.ONE*mini(edge, mini(area.size.x,area.size.y))
    return Rect2i(pos.clamp(area.position,area.end-size),size)

static func _value(cfg: ConfigFile, key: String, fallback: Variant) -> Variant:
    var value: Variant = cfg.get_value("pet", key, fallback)
    return value if typeof(value) == typeof(fallback) else fallback

func restore(pet: Node) -> void:
    var cfg := ConfigFile.new()
    var err := cfg.load(path)
    if err == ERR_FILE_NOT_FOUND: return
    if err != OK or cfg.get_value("pet","version",0) != SCHEMA:
        message = "设置无法读取，已使用默认值"
        push_warning(message)
        return
    var pos: Vector2i = _value(cfg,"position",pet.window.position)
    # Clamp extreme invalid positions before calculating the window centre.
    pos = pos.clamp(Vector2i(-100000,-100000),Vector2i(100000,100000))
    var rect := fit(pos,_value(cfg,"edge",640),work_areas())
    pet.window.size = rect.size
    pet.window.position = rect.position
    pet.window.always_on_top = _value(cfg,"pin",true)
    pet.follow_pointer = _value(cfg,"follow",true)
    pet.set_tail(_value(cfg,"tail_b",false))
    var mood: int = _value(cfg,"expression",0)
    pet.set_expression(mood if mood>=0 and mood<pet.MOODS.size() else 0)
    var angles: Vector2 = _value(cfg,"rotation",Vector2.ZERO)
    if angles.is_finite():
        pet.pivot.rotation = Vector3(clampf(angles.x,-1.45,1.45),wrapf(angles.y,-PI,PI),0.)
    pet._invalidate()

func save(pet: Node) -> Error:
    var cfg := ConfigFile.new()
    var values := {
        "version":SCHEMA, "position":pet.window.position, "edge":pet.window.size.x,
        "pin":pet.window.always_on_top, "follow":pet.follow_pointer,
        "expression":pet.expression, "tail_b":pet.b_tail.visible,
        "rotation":Vector2(pet.pivot.rotation.x,pet.pivot.rotation.y)
    }
    for key in values: cfg.set_value("pet",key,values[key])
    # Write beside the old file before replacing it. Preserve the previous
    # valid file when serialization or storage fails.
    var result := cfg.save(path+".tmp")
    if result == OK:
        result = DirAccess.rename_absolute(ProjectSettings.globalize_path(path+".tmp"),ProjectSettings.globalize_path(path))
    message = "" if result==OK else "设置未保存，请检查本地存储"
    if result != OK: push_warning(message+" "+error_string(result))
    return result

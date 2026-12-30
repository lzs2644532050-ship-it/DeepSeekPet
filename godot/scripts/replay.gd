extends Node

# Explicit opt-in: real renderer and window, deterministic Godot input replay.
@onready var probe := get_parent()
@onready var win := get_window()
var failures := 0

func check(label: String, passed: bool) -> void:
    print("PASS " if passed else "FAIL ", label)
    if not passed:
        failures += 1

func button(id: MouseButton, pressed: bool) -> void:
    var e := InputEventMouseButton.new()
    e.button_index = id
    e.pressed = pressed
    e.position = Vector2(win.size) / 2
    e.global_position = e.position
    Input.parse_input_event(e)
    Input.flush_buffered_events()

func move_by(id: MouseButton, delta: Vector2) -> void:
    button(id, true)
    var e := InputEventMouseMotion.new()
    e.relative = delta
    e.position = Vector2(win.size) / 2 + delta
    e.global_position = e.position
    e.button_mask = MOUSE_BUTTON_MASK_LEFT if id == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_MIDDLE
    Input.parse_input_event(e)
    Input.flush_buffered_events()
    button(id, false)

func save_frame(name_: String) -> void:
    var path := ProjectSettings.globalize_path("res://../evidence/P1/" + name_ + ".png")
    check(name_, probe.mask.save_png(path) == OK)

func _ready() -> void:
    await get_tree().create_timer(1.0).timeout
    if probe.mask == null:
        push_error("No rendered frame")
        get_tree().quit(2)
        return
    print("REPLAY start ", win.position, " ", win.size)
    check("transparent borderless", win.transparent and win.borderless and win.transparent_bg)
    check("alpha: corner and gap open, center solid", not probe._hit(Vector2i(40,40)) and
        not probe._hit(Vector2i(470,242)) and probe._hit(Vector2i(320,320)))
    check("height 500", probe.mask.get_used_rect().size.y == 500)
    save_frame("view_01")
    await get_tree().create_timer(2.0).timeout
    var start := win.position
    move_by(MOUSE_BUTTON_LEFT, Vector2(100,60))
    await get_tree().create_timer(0.45).timeout
    check("drag +100,+60", win.position == start + Vector2i(100,60))
    button(MOUSE_BUTTON_WHEEL_UP, true)
    button(MOUSE_BUTTON_WHEEL_UP, false)
    await get_tree().create_timer(0.65).timeout
    check("wheel up", win.size == Vector2i(704,704) and probe.mask.get_used_rect().size.y >= 548)
    save_frame("zoom")
    button(MOUSE_BUTTON_WHEEL_DOWN, true)
    button(MOUSE_BUTTON_WHEEL_DOWN, false)
    await get_tree().create_timer(0.45).timeout
    check("wheel down", win.size == Vector2i(640,640))
    move_by(MOUSE_BUTTON_MIDDLE, Vector2(140,-50))
    await get_tree().create_timer(0.5).timeout
    check("middle rotate", probe.pivot.rotation.is_equal_approx(Vector3(-0.45,1.26,0)))
    save_frame("view_02")
    await get_tree().create_timer(1.65).timeout
    print("REPLAY failures=", failures)
    if failures:
        get_tree().quit(1)
    else:
        var key := InputEventKey.new()
        key.pressed = true
        key.keycode = KEY_ESCAPE
        Input.parse_input_event(key)
        await get_tree().create_timer(1).timeout
        get_tree().quit(3)

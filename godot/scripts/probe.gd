extends Node3D

const DEFAULT_SIZE := 640
const MIN_SIZE := 224
const MAX_SIZE := 1536
@onready var window := get_window()
@onready var pivot: Node3D = $Pivot
var mask: Image
var dirty := true
var gesture := MOUSE_BUTTON_NONE
var drag_origin: Vector2i
var cursor_origin: Vector2i
var last_delta := Vector2i.ZERO
var synthetic_delta := Vector2i.ZERO
var trace := "--trace-gesture" in OS.get_cmdline_user_args()
var audit := "--audit" in OS.get_cmdline_user_args()

func _ready() -> void:
    Engine.max_fps = 60
    window.transparent_bg = true
    window.title = "DeepSeekPet P1"
    window.focus_exited.connect(_release)
    window.size_changed.connect(_invalidate)
    if DisplayServer.get_name() != "headless":
        RenderingServer.frame_post_draw.connect(_cache_alpha)
        if audit:
            var test := preload("res://scripts/replay.gd").new()
            add_child(test)
    print("P1 ", DisplayServer.get_name(), " transparent=", window.transparent,
        " borderless=", window.borderless, " screen=", DisplayServer.screen_get_size())

func _invalidate() -> void:
    dirty = true

func _cache_alpha() -> void:
    if not dirty:
        return
    var image := window.get_texture().get_image()
    if image == null or image.get_size() != window.size:
        return
    var bitmap := BitMap.new()
    bitmap.create_from_image_alpha(image, 0.05)
    # Short strips retain enclosed gaps. Each connector is retraced so that
    # Windows' polygon fill does not add area between disconnected contours.
    var region := PackedVector2Array()
    for y in range(0, image.get_height(), 12):
        var rect := Rect2i(0, y, image.get_width(), mini(12, image.get_height() - y))
        for part in bitmap.opaque_to_polygons(rect, 0.5):
            if part.size() < 3:
                continue
            var start := part[0] + Vector2(rect.position)
            region.append(Vector2.ZERO)
            for p in part:
                region.append(p + Vector2(rect.position))
            region.append(start)
            region.append(Vector2.ZERO)
    if region.is_empty():
        return
    window.mouse_passthrough_polygon = region
    mask = image
    dirty = false
    if audit:
        print("mask ", mask.get_used_rect(), " vertices=", region.size(),
            " corner=", mask.get_pixel(0,0).a, " center=", mask.get_pixelv(window.size / 2).a)

func _hit(point: Vector2i) -> bool:
    return mask != null and Rect2i(Vector2i.ZERO, mask.get_size()).has_point(point) \
        and mask.get_pixelv(point).a > 0.05

func _process(_delta: float) -> void:
    if gesture != MOUSE_BUTTON_NONE and not audit:
        _apply_gesture(DisplayServer.mouse_get_position() - cursor_origin)

func _apply_gesture(offset: Vector2i) -> void:
    if last_delta == offset:
        return
    if gesture == MOUSE_BUTTON_LEFT:
        window.position = drag_origin + offset
    elif gesture == MOUSE_BUTTON_MIDDLE:
        var step := offset - last_delta
        pivot.rotation.y += step.x * 0.009
        pivot.rotation.x = clampf(pivot.rotation.x + step.y * 0.009, -1.45, 1.45)
        dirty = true
    last_delta = offset

func _release() -> void:
    if gesture != MOUSE_BUTTON_NONE:
        print("end ", gesture, " position=", window.position, " rotation=", pivot.rotation_degrees)
    gesture = MOUSE_BUTTON_NONE

func _resize(requested: int) -> void:
    var work := DisplayServer.screen_get_usable_rect(window.current_screen)
    var edge := clampi(requested, MIN_SIZE, mini(MAX_SIZE, mini(work.size.x, work.size.y)))
    var center := window.position + window.size / 2
    window.size = Vector2i(edge, edge)
    window.position = (center - window.size / 2).clamp(work.position, work.end - window.size)
    dirty = true
    print("size ", window.size, " position=", window.position)

func _input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_ESCAPE: get_tree().quit()
            KEY_R:
                pivot.rotation = Vector3.ZERO
                _resize(DEFAULT_SIZE)
            KEY_T: window.always_on_top = not window.always_on_top
    if event is InputEventMouseMotion and gesture != MOUSE_BUTTON_NONE:
        if trace: print("move ", event.position, " global=", DisplayServer.mouse_get_position())
        if audit:
            synthetic_delta += Vector2i(event.relative)
            _apply_gesture(synthetic_delta)
        else:
            _apply_gesture(DisplayServer.mouse_get_position() - cursor_origin)
    if event is not InputEventMouseButton:
        return
    if trace: print("button ", event.pressed, " ", event.position, " global=", DisplayServer.mouse_get_position(), " pos=", window.position)
    if not event.pressed:
        if event.button_index == gesture:
            if not audit:
                _apply_gesture(DisplayServer.mouse_get_position() - cursor_origin)
            _release()
        return
    if gesture != MOUSE_BUTTON_NONE or not _hit(Vector2i(event.position)):
        return
    match event.button_index:
        MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE:
            gesture = event.button_index
            drag_origin = window.position
            cursor_origin = drag_origin + Vector2i(event.position)
            last_delta = Vector2i.ZERO
            synthetic_delta = Vector2i.ZERO
        MOUSE_BUTTON_WHEEL_UP: _resize(roundi(window.size.x * 1.1))
        MOUSE_BUTTON_WHEEL_DOWN: _resize(roundi(window.size.x / 1.1))

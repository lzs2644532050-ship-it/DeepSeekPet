extends "res://scripts/p11_desktop.gd"

# Shader warmup can take several seconds on a clean machine. The window
# must not intercept clicks on the desktop before it has a real outline.
func _enter_tree() -> void:
    # An empty array resets the region to the entire rectangle on Windows.
    # A valid off-window square instead leaves the client area unobstructed.
    # The first alpha readback in probe.gd replaces this temporary region.
    get_window().mouse_passthrough_polygon = PackedVector2Array([
        Vector2(-4, -4), Vector2(-2, -4), Vector2(-2, -2), Vector2(-4, -2)])

# Keep inspection-only keys (detached clothing, shader tests and close-ups)
# in the development scenes. Retain the desktop controls and all mouse events.
func _input(event: InputEvent) -> void:
    if event is InputEventKey:
        var code: Key = event.keycode
        if not (code in [KEY_ESCAPE, KEY_R, KEY_T, KEY_I, KEY_SPACE, KEY_E, KEY_Q,
                KEY_LEFT, KEY_RIGHT, KEY_S, KEY_A, KEY_U, KEY_P]
                or (code >= KEY_1 and code <= KEY_8)
                or (code >= KEY_F1 and code <= KEY_F8)):
            return
    super(event)

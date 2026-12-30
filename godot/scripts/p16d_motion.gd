extends "res://scripts/p14_motion.gd"

# A vanished ledge must fall in either release mode. Keep the user preference
# intact outside each fixed P14 physics substep, including on the next grab.
var lost_support:=false

func fall() -> void:
    stop(position)
    lost_support=true
    running=true

func stop(at: Vector2) -> void:
    lost_support=false
    super(at)

func _integrate() -> void:
    if not lost_support:
        super()
        return
    var preference:=mode
    mode=Mode.GRAVITY
    super()
    mode=preference
    if not running: lost_support=false

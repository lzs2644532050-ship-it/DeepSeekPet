extends SceneTree

func _initialize() -> void:
    run.call_deferred()

func run() -> void:
    var args:=OS.get_cmdline_user_args()
    if not "--p19-review" in args or args.size()!=4 or not args[1].is_valid_identifier():
        quit(2)
        return
    var p=load("res://scenes/p19_desktop.tscn").instantiate()
    root.add_child(p)
    p.add_child(load("res://scripts/p19_review.gd").new())

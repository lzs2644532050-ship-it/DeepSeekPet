extends "res://scripts/p18_review.gd"

func _ready() -> void:
    mode_d=args_d[2]
    output=ProjectSettings.globalize_path("res://../evidence/P19/"+args_d[1])
    if mode_d!="restore" and (DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output)!=OK):
        get_tree().quit(2)
        return
    win=get_window()
    popup=model.menu
    n=model.traverse
    var watch:=ProbeWindows.new()
    watch.tracked=model
    n.windows=watch
    probe_id=model.picker
    r=model.reactions
    await get_tree().create_timer(.8).timeout
    model.set_process(false)
    model.replay_usec=1000000
    print("P19 ",mode_d," area ",model.body.area," dpi ",model.dpi," MSAA ",win.msaa_3d)
    if mode_d=="restore":
        check(n.auto_window and n.auto_climb and n.mode==D.Mode.FREE and model.special and model.secondary==3,"Reload P19 settings")
    else:
        check(not n.auto_window and not n.auto_climb and model.expression==6 and model.special and model.b_tail.visible and model.secondary==2,"Migrate P18")
        model.set_tail(false)
        model.set_expression(0)
        model._turn_view(0.)
        n.roam.zone=0
        n.roam.replay=Vector2(-100.,-100.)
        n.set_mode(model,D.Mode.FREE)
        await settle()
        match mode_d:
            "initial": await controls()
            "perf": await performance()
    finish_fixture()
    print("P19_VIEW_FAILED" if failed else "P19_VIEW_OK"," gap=",max_gap," frames=",visuals," shifts=",n.follow_count," lost=",n.falls," scans=",n.windows.scans," samples=",n.windows.queries)
    model.shutdown()

func controls() -> void:
    await open_menu()
    await tab(0)
    await shot("home",popup)
    await super_press("close")
    await super()

func make_fixture() -> void:
    await super()
    if failed: return
    # STARTUPINFO can hide the first show. Restore this test form only.
    # Leave the centre clear for tool windows. Keep travel and seat offsets
    # within the working area even on the largest fixture shift.
    if mode_d=="initial": first.size.y=124
    var y:int=model.body.area.size.y-first.size.y-96
    first.position=model.body.area.position+Vector2i(340,y)
    box.size=first.size
    shift_app(Vector2i.ZERO)
    signal_app("R")
    await get_tree().create_timer(.35).timeout
    var query:=D.Windows.new()
    query.start()
    var start:=Time.get_ticks_msec()
    while Time.get_ticks_msec()-start<2400 and not query.fresh:
        query.poll("")
        await get_tree().process_frame
    var present:=false
    var in_front:=[]
    for row in query.sample:
        if row[0].begins_with(token):
            present=true
            var ranges:=query.spans(row[1],in_front,Rect2(model.body.area),640)
            print("Fixture query ",row[1]," free spans ",ranges)
            check(not ranges.is_empty() and ranges.front().y-ranges.front().x>=440.,"Provide a clear path for the resize test")
            break
        in_front.append(row[1])
    print("Fixture recognized ",present," matches=",query.sample.size()," observer=",query.error)
    query.stop()
    check(present,"Native test window absent")

# Preserve the live monitor's timing and geometry. On a lost support report
# only the test form's spans, not the other applications on the desktop.
class ProbeWindows extends "res://scripts/p16d_windows.gd":
    var tracked:Node
    func locate(key: String,space: Rect2,edge: int) -> Dictionary:
        var result:=super(key,space,edge)
        if result.is_empty():
            if tracked.traverse.attached(): print("Fixture no longer reported")
            return result
        var nav=tracked.traverse
        if nav.attached():
            var shoe:Vector2=nav.surface.point(tracked)+Vector2(result.rect.position-nav.anchor.rect.position)
            var valid:=false
            for span in result.ranges:
                if shoe.x>=span.x-1. and shoe.x<=span.y+1.: valid=true
            if not valid:
                print("Support left visible range ",shoe," form ",result.rect," free ",result.ranges)
        return result

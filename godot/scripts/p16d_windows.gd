extends RefCounted

# A live support is identified by HWND, owning process and GUI thread together.
# Only one outstanding pipe request. Never wait for the helper on the render thread.
var pipe:={}
var request_at:=0
var next_query:=0
var next_scan:=0
var partial:=""
var error:=""
var scans:=0
var queries:=0
var fast_until:=0
var fresh:=false
var sample: Array=[]
var simulated:=false

func stop() -> void:
    if not pipe.is_empty():
        pipe.stdio.close()
        pipe.clear()
    partial=""
    sample=[]
    fresh=false
    request_at=0
    next_query=0
    fast_until=0
    next_scan=0

func start() -> void:
    stop()
    error=""
    if simulated: return
    var exe:=ProjectSettings.globalize_path("res://../tools/P16DWindows.exe").simplify_path()
    if FileAccess.file_exists(exe) and DisplayServer.get_name()!="headless":
        pipe=OS.execute_with_pipe(exe,[str(OS.get_process_id())],false)
    if pipe.is_empty(): error="窗口检测不可用，请检查 P16DWindows.exe。"

func poll(key: String) -> void:
    if simulated: return
    fresh=false
    if pipe.is_empty(): return
    var now:=Time.get_ticks_msec()
    if request_at:
        var bytes:PackedByteArray=pipe.stdio.get_buffer(32768)
        if not bytes.is_empty(): partial+=bytes.get_string_from_ascii()
        if not partial.ends_with("\n"):
            if now-request_at>1800 or not OS.is_process_running(pipe.pid):
                error="窗口检测中断，已停止跟随。"
                stop()
            return
        sample=[]
        var parts:=partial.strip_edges().split("|")
        for i in range(1,parts.size()):
            var row:=parts[i].split(" ")
            if row.size()!=5: continue
            sample.append([row[0],Rect2i(row[1].to_int(),row[2].to_int(),row[3].to_int(),row[4].to_int())])
        partial=""
        request_at=0
        fresh=true
        if key=="": return
    if now<next_query: return
    var scan:=key=="" or now>=next_scan
    if scan:
        scans+=1
        next_scan=now+350
    else: queries+=1
    pipe.stdio.store_buffer(("S\n" if scan else "W "+key+"\n").to_ascii_buffer())
    next_query=now+(14 if now<fast_until else 32)
    request_at=now

# Higher windows cut holes in the support line. Keep intervals in screen
# pixels and reserve shoe/seat clearance on both sides, including corners.
static func spans(rect: Rect2i,cover: Array,space: Rect2,edge: int) -> Array:
    var y:=rect.position.y
    if y<space.position.y+ceilf(edge*.811) or y>space.end.y-4.: return []
    var parts: Array=[Vector2(rect.position.x,rect.end.x)]
    for box in cover:
        if box.end.y<=y-2 or box.position.y>y+2: continue
        var cut: Array=[]
        for span in parts:
            if box.position.x>span.x: cut.append(Vector2(span.x,minf(span.y,box.position.x)))
            if box.end.x<span.y: cut.append(Vector2(maxf(span.x,box.end.x),span.y))
        parts=cut
        if parts.is_empty(): break
    var ranges: Array=[]
    for span in parts:
        var lo:=ceilf(maxf(span.x+edge*.121,space.position.x+edge*.374))
        var hi:=floorf(minf(span.y-edge*.121,space.end.x-edge*.374))
        if hi>=lo: ranges.append(Vector2(lo,hi))
    return ranges

func choose(p,n,seat: bool,space: Rect2,automatic: bool) -> Dictionary:
    var here:Vector2=n.surface.point(p)
    var edge:int=n.surface.edge
    var cover: Array=[]
    var best:={}
    var score:=INF
    for item in sample:
        var rect:Rect2i=item[1]
        if item[0]!="-":
            for span in spans(rect,cover,space,edge):
                var free:float=span.y-span.x
                if not seat and free<edge*.16: continue
                var length:=minf(free,edge*.44)
                for direction in [-1.,1.]:
                    var x:float=span.x if direction>0. else span.y
                    var start:=Vector2(x,rect.position.y)
                    var end:Vector2=start+Vector2.RIGHT*(0. if seat else direction*length)
                    if automatic and (n.roam.near_cursor(here,start,n.surface) or n.roam.near_cursor(start,end,n.surface)): continue
                    var cost:=start.distance_to(here)+cover.size()*edge*.06
                    if cost<score:
                        score=cost
                        best={"key":item[0],"rect":rect,"start":start,"end":end}
        cover.append(rect)
    return best

func moved() -> void:
    # Briefly raise only the single-window poll rate while the support moves.
    fast_until=Time.get_ticks_msec()+450
    next_query=0

func locate(key: String,space: Rect2,edge: int) -> Dictionary:
    var cover: Array=[]
    for item in sample:
        if item[0]==key: return {"rect":item[1],"ranges":spans(item[1],cover,space,edge)}
        cover.append(item[1])
    return {}

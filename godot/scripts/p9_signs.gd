extends Node2D

# Small procedural reactions in a 640-unit canvas. They stay upright when
# the user rotates the actual 3D character and disappear in inspection views.
const ICE := Color("9adfff")
const INDIGO := Color("393f91")
const SNOW := Color("fffaff")

var sleep_amount := 0.
var pat_amount := 0.
var time := 0.

func display(extent: int, anchor: Vector2, sleepy: float, happy: float, t: float) -> void:
    scale = Vector2.ONE * float(extent)/640.
    position = anchor
    sleep_amount = sleepy
    pat_amount = happy
    time = t
    visible = sleepy > .001 or happy > .001
    if visible:
        queue_redraw()

func _draw() -> void:
    if sleep_amount > .001:
        for i in 3:
            var bob := sin(time*2.12 - i*.85)
            var size := (6. + i*1.8) * (.85 + .15*sleep_amount)
            var p := Vector2(104. + 24.*i, -74. - 22.*i + bob*4.)
            var fade := smoothstep(i*.19, i*.19+.60, sleep_amount)
            if fade == 0.: continue
            draw_set_transform(p, -.18 + .07*bob)
            var glyph := [Vector2(-.69,-.8)*size, Vector2(.69,-.8)*size, Vector2(-.69,.8)*size, Vector2(.69,.8)*size]
            for stroke in [[SNOW, 1.04], [INDIGO,.72], [ICE,.41]]:
                var ink := Color(stroke[0], fade)
                var width: float = size*stroke[1]
                for j in 3:
                    draw_line(glyph[j], glyph[j+1], ink, width, true)
                for v in glyph:
                    draw_circle(v, width*.5, ink, true, -1., true)
    if pat_amount > .001:
        for i in 2:
            var a := pat_amount if i == 0 else pow(pat_amount, 2.)
            var rise := 1. - exp(-2.0*time)
            var p := Vector2(-125. - 32.*i + 5.*sin(time*3. + i), -64. + 15.*i - 46.*rise)
            var size := (15. - i*5.) * (.45 + .55*a)
            draw_set_transform(p, -.20 + .47*i, Vector2.ONE*size)
            var heart := PackedVector2Array()
            for step in 48:
                var q := TAU*step/48.
                var s := sin(q)
                heart.append(Vector2(s*s*s, -(13.*cos(q)-5.*cos(2.*q)-2.*cos(3.*q)-cos(4.*q))/16.))
            draw_colored_polygon(heart, Color("ff7da9", a))
            heart.append(heart[0])
            draw_polyline(heart, Color(SNOW, a), .18, true)
            draw_circle(Vector2(-.46,-.39), .15, Color(SNOW, a), true, -1., true)

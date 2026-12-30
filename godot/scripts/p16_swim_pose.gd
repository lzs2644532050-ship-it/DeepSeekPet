extends "res://scripts/p15_pose.gd"

# Reversible layer over P13 breathing/P14 feedback. A separate undo map
# lets a departing swim pose melt into a grab, turn or a manual clip.
func draw_pose(p: Node,swim,amount: float) -> void:
    sock_fit=0.
    var a:float=swim.cycle
    var afloat:float=swim.lift*amount
    var work:float=swim.stroke*afloat
    var bend:float=swim.bend*amount
    var bank:float=swim.bank*afloat
    var ink:float=swim.prepare*amount
    var trailing:float=swim.trail*amount
    var pitch:=1.55*afloat+(6.6+.55*cos(a))*work
    # Pitch about the floating centre of mass. Keep the hat in frame and
    # offset the tail in depth, without scaling the model or camera.
    var sink:=.017*bend
    _shift(p,"Hips",Vector3(0.,-sink,-.86*sin(deg_to_rad(pitch))))
    _turn(p,"Hips",Vector3(pitch,0.,bank*2.))
    _turn(p,"Spine",Vector3(2.15*work+1.26*bend+.4*afloat*sin(a),bank,1.3*bank))
    _turn(p,"Chest",Vector3(work+.42*afloat*sin(a-.5),0.,.55*afloat*sin(.5*a)))
    _turn(p,"HeadMain",Vector3(-1.55*work-.58*afloat*sin(a-.94),1.28*bank,-.72*afloat*sin(.5*a-.8)))
    _sink(p,"Spine",.020*bend)
    _sink(p,"Chest",.012*bend)
    _sink(p,"NeckBase",.006*bend)
    _turn(p,"ScarfEnd",Vector3(-.12*ink-1.45*work-.8*afloat-2.18*bend,0.,afloat*(1.35+.64*sin(a-1.1))))
    var leg_a:float=p.walker.thigh
    var leg_b:float=p.walker.calf
    var flex:=acos(clampf(1.-sink/(leg_a+leg_b),.8,1.))
    var thigh_angle:=asin(sin(flex)*2.*leg_b/(leg_a+leg_b))
    var calf_angle:=asin(sin(flex)*2.*leg_a/(leg_a+leg_b))
    for i in 2:
        var side:=-1. if i==0 else 1.
        var suffix:String=SIDE[i]
        var wave:=side*sin(a-.66)
        # Short alternating kicks. The shin always bends along its hinge.
        var kick:float=(2.2+wave)*afloat+(4.3+3.25*wave)*work
        var shin:float=(3.8+1.2*side*sin(a-1.2))*afloat+(6.6+3.6*side*sin(a-1.2))*work
        _leg(p,"Thigh"+suffix,Quaternion(Vector3.RIGHT,deg_to_rad(kick)-thigh_angle))
        _leg(p,"Shin"+suffix,Quaternion(Vector3.RIGHT,deg_to_rad(shin)+thigh_angle+calf_angle))
        _leg(p,"Foot"+suffix,Quaternion(Vector3.RIGHT,-calf_angle-deg_to_rad(.65*shin+.57*kick+pitch)))
        var spread:=6.*ink+5.*bend+afloat*(5.5+.92*sin(a-.2))+work*(3.7+2.45*sin(a))
        var pull:=work*(-1.+1.68*cos(a-.4))+.62*afloat*cos(a-.4)-.7*bend
        _turn(p,"UpperArm"+suffix,Vector3(pull,0.,side*spread))
        _turn(p,"Forearm"+suffix,Vector3(work*(-5.+6.5*cos(a-.91)),0.,side*(spread*.46+work*2.)))
        _turn(p,"Palm"+suffix,Vector3(work*5.*cos(a-1.3),0.,side*4.*afloat*sin(a-.68)))
        _turn(p,"SideLock"+suffix,Vector3(-.32*spread,0.,side*afloat))
        _turn(p,"Tips"+suffix,Vector3(1.2*work,0.,side*afloat*(.8+1.1*sin(a-1.14))-bank))
        _turn(p,"Pom"+suffix,Vector3(-2.3*work-1.1*ink,0.,side*afloat*(2.+3.8*sin(a-1.43))-bank*2.))
        var chain:="TailA" if i==0 else "TailB"
        for j in range(1,4):
            var beat:float=sin(a-.32*j-.52)
            var fin:float=1.22*ink+1.20*trailing+afloat*(1.1+.50*beat)+work*(.08+.72*beat)
            _turn(p,chain+str(j),Vector3(0.,(afloat+1.65*work)*beat-1.5*bank,-side*j*fin))
    _turn(p,"RearTips",Vector3(.87*work,0.,-1.35*afloat*sin(a-1.66)))

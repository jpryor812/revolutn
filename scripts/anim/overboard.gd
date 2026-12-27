extends RefCounted
## Local coordinates face +Z. The parent leans this pose into the water.
var dive:=0.
var phase:=0.

func apply(rig,_dt:float):
	var head:Transform3D=rig.pose[2]
	head.basis=Basis(Vector3.RIGHT,-.50+.63*dive)*head.basis
	rig.pose[2]=head
	for j in 2:
		var side:=float(2*j-1)
		var a:=phase+j*PI
		# Reach, pull under the surface, then recover with the elbow high.
		var recover:=maxf(0.,-sin(a))
		var hand:=Vector3(side*(.34+.17*recover),1.33+.48*cos(a),.08+.30*sin(a))
		hand=hand.lerp(Vector3(side*.16,1.99,.23),dive)
		var palm:Basis=rig.hand_basis(side,Vector3(-side,.2,.6),Vector3(0.,1.,-.2))
		rig._solve(6+7*j,hand,Vector3(side*.8,-.2,-.4-recover),palm)
		rig.fingers_pose(j,palm,.2,0.)
		var kick:=sin(a*2.+j*PI)*(1.-dive)
		rig._solve(3+7*j,Vector3(side*.15,.09+.08*absf(kick),.19*kick),Vector3(side*.12,0,1),Basis(Vector3.RIGHT,.77+.13*kick))

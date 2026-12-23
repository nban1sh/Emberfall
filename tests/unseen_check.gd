extends SceneTree
## Turns the camera round at the fort: whoever stands still to save work must be out of the picture.
##   godot --headless --fixed-fps 30 --path . --script res://tests/unseen_check.gd

func _initialize():
	var g=load("res://scenes/main.tscn").instantiate(); root.add_child(g)
	for i in 3: await process_frame
	g.start_new("T","#d5a074","#2a1d14")
	g.P.x=120.5*g.wd.C; g.P.z=123.5*g.wd.C
	for i in 30: await process_frame
	var cam=g.cam; var bad=0; var n=0; var still=0; var changes=0
	for step in 80:
		g.yaw+=0.4
		await process_frame; await process_frame
		for e in g.ents:
			if e==g.P or not is_instance_valid(e.m.get("root")) or g.wd.in_crypt(e.x,e.z): continue
			var d=Vector2(e.x-g.P.x,e.z-g.P.z).length()
			if d>100: continue
			n+=1; still+=int(e.unseen)
			if e.unseen!=(e.m["root"].process_mode==4): bad+=1000
			if e.unseen:
				for h in [0.0,1.0,2.0]:
					if cam.is_position_in_frustum(Vector3(e.x,e.y+h,e.z)): bad+=1; break
	print("[unseen] looked at ",n," still ",still," still although in the picture or out of step: ",bad)
	print("[unseen] ", "PASS" if bad == 0 and still > 0 else "FAIL")
	quit(0 if bad == 0 and still > 0 else 1)

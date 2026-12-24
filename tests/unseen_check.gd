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
	# the same on two crypt floors, where creatures on other floors and lost in the dark are off too
	var cn=0; var cstill=0
	for f in [2,7]:
		var st=g.wd.cr["level_info"][f-1]["start"]; var p=g.wd.ct(float(st[0]),float(st[1]))
		g.P.x=p.x; g.P.z=p.z; g.P.max_hp=1e9; g.P.hp=1e9
		for i in 40: await process_frame
		for step in 40:
			g.yaw+=0.4
			await process_frame; await process_frame
			for e in g.ents:
				if e.kind=="adv" or e==g.P or not g.wd.in_crypt(e.x,e.z): continue
				cn+=1; cstill+=int(e.unseen)
				var r=e.m["root"]; var on=e.rest<2 and not e.unseen and (r.visible or e.kind!="mob")
				if on!=(r.process_mode!=4): bad+=1000
				if e.unseen and r.visible:
					for h in [0.0,1.0,2.0]:
						if cam.is_position_in_frustum(Vector3(e.x,e.y+h,e.z)): bad+=1; break
	print("[unseen] crypt: looked at ",cn," still ",cstill)
	if cstill==0: bad+=1
	print("[unseen] looked at ",n," still ",still," still although in the picture or out of step: ",bad)
	print("[unseen] ", "PASS" if bad == 0 and still > 0 else "FAIL")
	quit(0 if bad == 0 and still > 0 else 1)

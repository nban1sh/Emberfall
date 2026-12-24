extends SceneTree
## Travelling by waystone to a floor that isn't built yet: its walls are worked out off to the side,
## so the game keeps running, and the player arrives when they are ready.
##   godot --headless --path . --script res://tests/waystone_check.gd

func _initialize():
	var g=load("res://scenes/main.tscn").instantiate(); root.add_child(g)
	for i in 3: await process_frame
	g.start_new("T","#d5a074","#2a1d14")
	var bad: Array=[]; var cb=g.crypt.cb
	var st=g.wd.cr["level_info"][0]["start"]; var p=g.wd.ct(float(st[0]),float(st[1]))
	g.P.x=p.x; g.P.z=p.z; g.P.max_hp=1e9; g.P.hp=1e9
	for i in 10: await process_frame
	var ways: Array=[]
	for w in cb.waystones: ways.append([int(w["level"]),str(w["id"])])
	ways.sort(); var far=ways[-1]
	# setting off and then walking away calls it off
	g.crypt.set_out(far[1]); await process_frame
	if g.crypt.going=="": bad.append("did not wait for an unbuilt floor")
	g.P.moving=true; g.crypt._set_out_tick(0.01)
	if g.crypt.going!="": bad.append("walking away did not call it off")
	g.crypt.set_out(far[1])
	var waited=0; var most=0; var last=0; var t=Time.get_ticks_msec()
	while g.crypt.level!=far[0] and Time.get_ticks_msec()-t<60000:
		var a=Time.get_ticks_msec(); await process_frame; last=Time.get_ticks_msec()-a
		if g.crypt.level!=far[0]: waited+=1; most=maxi(most,last)
	print("[way] floor ",g.crypt.level," after ",Time.get_ticks_msec()-t," ms and ",waited," frames, longest wait in between ",most," ms, arrival ",last," ms")
	if g.crypt.level!=far[0]: bad.append("never arrived")
	if waited<20: bad.append("the game stood still")
	# both neighbours get made ready, not just the one below
	var mid=ways[1]; g.crypt.travel(mid[1]); t=Time.get_ticks_msec()
	while Time.get_ticks_msec()-t<40000 and not (cb.ready(mid[0]+1) and cb.ready(mid[0]-1)): await process_frame
	if not cb.ready(mid[0]+1) or not cb.ready(mid[0]-1): bad.append("a neighbouring floor was not made ready")
	print("[way] ","PASS" if bad.is_empty() else "FAIL "+str(bad))
	OS.kill(OS.get_process_id())

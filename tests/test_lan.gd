extends SceneTree
const LAN = preload("res://core/lan_session.gd")
var failures: int = 0

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func wait_until(condition: Callable, seconds: float = 8.0) -> bool:
	var deadline := Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec() < deadline:
		if condition.call():
			return true
		await create_timer(0.02).timeout
	return condition.call()

func _run() -> void:
	var host := LAN.new()
	var a := LAN.new()
	var b := LAN.new()
	var c := LAN.new()
	var clients := [a,b,c]
	for node in [host,a,b,c]:
		node.discovery_enabled = false
		root.add_child(node)
	host.speed = 2
	var port := 37831
	check(host.host("Host",port)==OK,"Host starts")
	for i in range(3):
		check(clients[i].join("127.0.0.1","Client "+str(i),i+1,port)==OK,"Client starts")
	var joined: bool = await wait_until(func(): return a.local_seat==1 and b.local_seat==2 and c.local_seat==3)
	check(joined,"Four real ENet peers connect")
	if not joined:
		quit(1)
		return
	check(host.start_match(),"Host starts match")
	var synchronized: bool = await wait_until(func(): return a.started and b.started and c.started)
	check(synchronized,"All clients receive private snapshots")
	if not synchronized:
		quit(1)
		return
	for p in range(4):
		var node = [host,a,b,c][p]
		var v: Dictionary = node.view
		check(v["hand"]==host.game.hands[p],"Only recipient hand received")
		check(not v.has("hands") and not v.has("deck") and not v.has("tokens") and not v.has("rng"),"No hidden state fields")
		check(v["hakim"]==posmod(host.game.hakim-p,4),"Local seat rotation")
	check(host.view.get("drawing",false),"Host publishes ace draw")
	check(not host._apply(host.game.hakim,"trump",0,host.revision),"No selection during ace animation")
	for p in range(4):
		var player = [host,a,b,c][p]
		check(player.view["ace_draw"].back()[0] == player.view["hakim"],"Public draw winner rotates per recipient")
	check(await wait_until(func(): return not host.view.get("drawing",true) and not a.view.get("drawing",true) and not b.view.get("drawing",true) and not c.view.get("drawing",true),16.0),"Ace draw unlock synchronized")
	var actor: int = host.game.hakim
	var players := [host,a,b,c]
	var rev := host.revision
	check(not host._apply((actor+1)%4,"trump",0,rev),"Reject non-hakim")
	check(not host._apply(actor,"trump",0,rev-1),"Reject stale revision")
	players[actor].request("trump",5)
	var dealt: bool = await wait_until(func(): return host.game.phase=="play" and a.view.get("phase")=="play" and b.view.get("phase")=="play" and c.view.get("phase")=="play")
	check(dealt,"Trump request and synchronization")
	check(host.game.trump == 5 and a.view.get("trump")==5 and b.view.get("trump")==5 and c.view.get("trump")==5,"Naras contract synchronized")
	if not dealt:
		quit(1)
		return
	for i in range(4):
		var before: int = host.revision
		actor = host.game.turn
		var card: int = host.game.legal_cards(actor)[0]
		players[actor].request("card",card)
		var accepted: bool = await wait_until(func(): return host.revision>before and a.view.get("revision")==host.revision and b.view.get("revision")==host.revision and c.view.get("revision")==host.revision)
		check(accepted,"Network card accepted and synchronized")
		if not accepted:
			quit(1)
			return
	check(host.game.history.size()==1,"Exactly one trick finished")
	check(host.view.get("collecting",false) and a.view.get("collecting",false) and b.view.get("collecting",false) and c.view.get("collecting",false),"All peers receive collection lock")
	actor = host.game.turn
	check(not host._apply(actor,"card",int(host.game.legal_cards(actor)[0]),host.revision),"Host rejects next move during collection")
	check(await wait_until(func(): return not host.view.get("collecting",true) and not a.view.get("collecting",true) and not b.view.get("collecting",true) and not c.view.get("collecting",true)),"Collection unlock synchronized")
	check(host.game.trick.is_empty(),"New trick starts with empty table")
	var prior_token: String = a.token
	a.stop(false)
	check(await wait_until(func(): return host.seats[1]==0,9.0),"Disconnected client replaced by bot")
	check(host.tokens[1]==prior_token,"Disconnected seat reserved")
	check(a.reconnect()==OK,"Reconnect request")
	check(await wait_until(func(): return a.local_seat==1 and a.started),"Reserved seat restored")
	check(a.view.get("hand",[])==host.game.hands[1],"Reconnected private hand")
	a._client_lost("Simulated network loss")
	check(await wait_until(func(): return a.local_seat==1 and a.started,16.0),"Automatic reconnect restores seat")
	for node in [host,a,b,c]:
		node.stop()
		node.queue_free()
	await process_frame
	print("Hokm LAN test failures: ",failures)
	quit(0 if failures==0 else 1)

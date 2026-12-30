extends SceneTree
## A single lockstep game, driven only by the local process that launches it.
## Run through fight_env.py. No sockets are opened by the normal game scene.

const Simulation = preload("res://sim.gd")
const Policy = preload("res://ml/policy.gd")
const MAX_REPEAT := 600
const MAX_LINE := 4096
const BOT := -1

var sim := Simulation.new()
var peer := StreamPeerTCP.new()
var started := false


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[0] != "--connect-port" or not args[1].is_valid_int():
		printerr("Use the Python launcher or pass -- --connect-port PORT.")
		quit(2)
		return
	var port := int(args[1])
	if port < 1 or port > 65535 or not _connect_local(port):
		printerr("Could not connect to the local training process.")
		quit(2)
		return
	peer.set_no_delay(true)
	# Block on the socket between decisions. Nothing advances in wall-clock time.
	_serve()
	peer.disconnect_from_host()
	quit()


func _connect_local(port: int) -> bool:
	if peer.connect_to_host("127.0.0.1", port) != OK:
		return false
	var deadline := Time.get_ticks_msec() + 5000
	while peer.get_status() == StreamPeerTCP.STATUS_CONNECTING:
		if peer.poll() != OK or Time.get_ticks_msec() >= deadline:
			return false
		OS.delay_msec(1)
	return peer.get_status() == StreamPeerTCP.STATUS_CONNECTED


func _serve() -> void:
	var pending := PackedByteArray()
	while true:
		# Read at least one byte (blocking), then any already available bytes.
		var chunk := peer.get_data(clampi(peer.get_available_bytes(), 1, MAX_LINE))
		if chunk[0] != OK or chunk[1].is_empty():
			return
		pending.append_array(chunk[1])
		var end := pending.find(10)
		while end >= 0:
			if end > MAX_LINE:
				return
			var request = JSON.parse_string(pending.slice(0, end).get_string_from_utf8())
			pending = pending.slice(end + 1)
			var reply := _request(request)
			if peer.put_data((JSON.stringify(reply, "", false) + "\n").to_utf8_buffer()) != OK:
				return
			end = pending.find(10)
		if pending.size() > MAX_LINE:
			return


func _integer(value: Variant, lo: int, hi: int) -> bool:
	return (value is float or value is int) and lo <= value and value <= hi and int(value) == value


func _request(data: Variant) -> Dictionary:
	if not data is Dictionary:
		return {"error": "Expected a JSON object"}
	if data.get("op") == "reset":
		var seed_value = data.get("seed", 0)
		if not _integer(seed_value, 0, 2147483647):
			return {"error": "Seed must be an integer in 0..2147483647"}
		sim.reset(int(seed_value))
		started = true
		return _result(0.0)
	if data.get("op") != "step":
		return {"error": "Expected reset or step"}
	if not started or sim.done:
		return {"error": "Call reset before stepping a new round"}
	var a = data.get("action")
	var b = data.get("opponent", BOT)
	var count = data.get("repeat", 1)
	if not _integer(a, BOT, Policy.ACTION_COUNT-1) or not _integer(b, BOT, Policy.ACTION_COUNT-1):
		return {"error": "Use actions 0..11, or -1 for the built-in bot"}
	if not _integer(count, 1, MAX_REPEAT):
		return {"error": "Repeat must be an integer in 1..600"}
	var before: int = sim.hp[0] - sim.hp[1]
	for tick in range(int(count)):
		var left: int = sim.bot(0) if a == BOT else int(a)
		var right: int = sim.bot(1) if b == BOT else int(b)
		sim.step(left, right)
		if sim.done:
			break
	var reward := float(sim.hp[0] - sim.hp[1] - before) / 100.0
	if sim.done and sim.winner != -1:
		reward += 1.0 if sim.winner == 0 else -1.0
	return _result(reward)


func _result(reward: float) -> Dictionary:
	var a := sim.observation(0)
	var b := sim.observation(1)
	return {
		"obs": a, "opponent_obs": b, "policy_slots": [Policy.state_index(a), Policy.state_index(b)],
		"reward": reward, "done": sim.done, "winner": sim.winner,
		"ticks": sim.ticks, "hp": sim.hp,
	}

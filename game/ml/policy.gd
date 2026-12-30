extends RefCounted
## Inference only. Policy files name the layout, so old 25-decision opponents still work.

const REPEAT := 6
const SCHEMA := "stick-q-v2"
const ACTION_COUNT := 12
const BANDS := 6
enum { NEUTRAL, AIRBORNE, GUARDING, WINDUP, COMMITTED, GRABBING, WAKING }
const FINISH := 7 * BANDS
const PINNED := FINISH + 1
const FOLLOW_UP := FINISH + 2
const ASCENDING := FINISH + 3
const DESCENDING := FINISH + 4
const SLOTS := DESCENDING + 1


static func load_actions(path: String = "res://ml/policy.json") -> Array[int]:
	var result: Array[int] = []
	if not FileAccess.file_exists(path):
		return result
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("repeat") != REPEAT:
		return result
	var legacy: bool = data.get("schema") == "stick-q-v1"
	if not legacy and data.get("schema") != SCHEMA:
		return result
	var actions = data.get("actions")
	if not actions is Array or actions.size() != (25 if legacy else SLOTS):
		return result
	var count := 9 if legacy else ACTION_COUNT
	for action in actions:
		if not (action is float or action is int) or action < 0 or action >= count or int(action) != action:
			result.clear()
			return result
		result.append(int(action))
	return result


static func legacy_index(observation: Array[float]) -> int:
	var distance := roundi(observation[0] * 1120)
	var band := 0
	for threshold in [120, 140, 180, 340]:
		if distance > threshold:
			band += 1
	var foe := roundi(observation[13] * 14)
	var group := 0
	if observation[5] > 0 or foe in [3, 14]:
		group = 1
	elif foe in [4, 10]:
		group = 2
	elif foe in [5, 6, 7]:
		group = 3
	elif foe in [9, 11, 12]:
		group = 4
	return group * 5 + band


static func state_index(obs: Array[float]) -> int:
	# Keep the same order and cutoffs as train.py. Read the jab connection even
	# in hit freeze, so a six-tick command can reach the first legal cancel tick.
	if obs[25]:
		if obs[3] <= 0.12:
			return FINISH
		return PINNED if obs[1] * 1120 <= 130.000001 else FOLLOW_UP
	if roundi(obs[12] * 14) == 3:
		return ASCENDING if obs[6] > 0 else DESCENDING
	# Ignore only JSON round-trip noise, not a fractional step past throw range.
	var distance := obs[0] * 1120
	var band := 0
	for threshold in [104, 130, 175, 193, 340]:
		if distance > threshold + 0.000001:
			band += 1
	var foe := roundi(obs[13] * 14)
	var group := NEUTRAL
	if foe in [11, 12] or obs[28] > 0:
		group = WAKING
	elif obs[5] > 0 or foe in [3, 14]:
		group = AIRBORNE
	elif foe in [4, 10, 20]:
		group = GUARDING
	elif obs[31]:
		group = GRABBING if foe == 15 else WINDUP
	elif foe in [5, 6, 7, 8, 9, 15, 21]:
		group = COMMITTED
	return group * BANDS + band


static func choose(actions: Array[int], observation: Array[float]) -> int:
	if actions.size() == SLOTS and observation.size() >= 33:
		return actions[state_index(observation)]
	if actions.size() == 25 and observation.size() >= 25:
		return actions[legacy_index(observation)]
	return 0

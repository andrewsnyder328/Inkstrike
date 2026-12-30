# Train an Inkstrike opponent

The trainer uses the same [combat simulation](../sim.gd) as the playable game. Each Python environment launches one headless Godot process and tells it exactly how many ticks to advance. Training needs neither a GPU nor a separate physics implementation.

## Self-play in Godot

[self_play.gd](self_play.gd) trains the same 47-decision table used by the game. A population of 32 agents starts from randomly sampled actions. Sampling favors closing space at long range, striking up close and choosing between kick and dash after landing a jab. Each generation includes three starts at throw distance near a wall. Every six ticks, both players choose independently from their own view of the same state. They fight current peers and frozen winners from earlier generations. The scripted CPU and the bundled model are reserved for evaluation.

The starting choices and mutations include a deliberate rule against stalling. When facing a guard, they select walking or dashing to close distance and always select throw within 104 units. Against a neutral opponent beginning at 194 units or farther, they select walk, dash or forward jump. Against airborne targets they close distance or use a kick or uppercut. When a jab has connected and a kick would finish the round, they choose kick. Occasional random inputs during training can try any command. The Python learner below explores all actions independently.

Each generation gives every candidate 14 scored bouts. The score is the final health advantage divided by 100, plus one for a win or minus one for a loss. After 480 ticks without damage, training ends that bout early with a penalty to both players. The best six policies survive. The next population mixes their actions with mutations, crossover and three fresh entrants. The trainer varies positions, alternates seats and occasionally substitutes a random action to break up predictable sequences. Unique generation winners then play six scenarios per pair to select the final model, with a full round clock.

To train and evaluate a candidate in PowerShell from the project root, use the following commands. Replace the executable name if you use another build of Godot. Choose a fresh output filename to keep earlier experiments.

```powershell
$engine = "Godot_v4.7.2-stable_win64_console.exe"
$candidate = Join-Path (Get-Location) "build/candidate.json"
$report = Join-Path (Get-Location) "build/candidate-results.json"
$baseline = Join-Path (Get-Location) "game/ml/checkpoints/cpu-v1.json"
& $engine --headless --path game --script res://ml/self_play.gd -- $candidate 713 32
& $engine --headless --path game --script res://tests/opponent_eval.gd -- $candidate $report $baseline
```

The last two trainer arguments are the seed and generation count. The evaluator takes an optional third path for a comparison opponent. Omit it to compare with the model in the current project. The evaluator runs each policy against 100 common CPU seeds in both seats. The two policies also play from the standard opening and 20 other starting distances. Policy-only bouts are deterministic. Mirrored seats check symmetry and are paired for interpretation.

Check `candidate_vs_advance`, `candidate_vs_guard` and `candidate_vs_jump` for timeouts against players who repeat just one command from ten starting distances. Each summary also counts successful actions, including throws, side switches, jab–kick combos, perfect guards and counters. High win rates against one opponent can hide predictable habits.

To deploy an experiment, copy its JSON beside the Windows executable as `policy.json` and restart the game. Back up any existing override you want to keep. The self-play output contains actions and training history. It has no Q-values. The following Python trainer is a separate example.

### Saved opponents

The [v2 self-play checkpoint](checkpoints/selfplay-v2.json) stores its seed, training settings, per-generation scores and final decisions. The [evaluation report](checkpoints/selfplay-v2-results.json) compares it with the [first CPU-trained model](checkpoints/cpu-v1.json) under the same combat rules. To restore v2 after an experiment, copy the checkpoint to `game/ml/policy.json` for the source project or `build/policy.json` for the Windows game.

The shipped run used seed 713 and 32 generations, with 14,336 training bouts and 2,436 selection bouts. Against 100 CPU seeds in each seat it won 196 of 200 matches. It scored 601 jab–kick combos, 132 throws, 196 counters and 57 perfect guards. This particular table chose kick for all three jab decisions and never used a neutral jump. The simulated environment supports both routes and all three jumps.

The [original checkpoint](checkpoints/selfplay.json) and [its results](checkpoints/selfplay-results.json) describe the first combat rules. In a separate test the old agent reached the timer against uninterrupted walking at all 13 starts. The game still accepts `stick-q-v1` policies with exactly 25 decisions and action IDs 0–8. They use the original five distance bands and five opponent groups. A v1 opponent can still block an uppercut or score a counter hit under the current rules. It cannot deliberately select the new action IDs. Re-evaluate saved opponents after a combat change.

## Python training against the CPU

Use Python 3.10 or newer and Godot 4.6 or newer. No Python packages are required for the following commands. Run them from the repository root.

```powershell
# Try the bundled model without overwriting it.
python game/ml/train.py --evaluate

# Train a separate model, save it, reload it, then test it.
python game/ml/train.py --episodes 300 --seed 17 --model my_policy.json

# Check the simulation and Python connection.
python game/ml/test_env.py
```

The launcher finds `godot4`, `godot` or a versioned Windows executable on PATH. For a custom installation, set `$env:GODOT_BIN` in PowerShell to the full path of your Godot executable. The headless worker requires the source project and the engine, even if you also have a standalone game build.

**Fight your model.** Run `python game/ml/train.py` without `--model` to replace [policy.json](policy.json) in the source project. Restart the game and choose **VS Model**. For the Windows build, put your trained file next to the executable under the name `policy.json`. Restart to load it.

## Use your own agent

Run this example from the repository root. Each decision holds the action for six ticks by default. Use `repeat=1` for frame-level control.

```python
from game.ml.fight_env import Action, FightEnv

with FightEnv(repeat=6) as env:
    obs, info = env.reset(seed=42)
    score = 0.0
    while True:
        distance = obs[0] * 1120
        if obs[25]:  # A grounded jab connected. Keep holding through hit freeze.
            action = Action.DASH if obs[1] * 1120 <= 130 and obs[3] > 0.12 else Action.KICK
        elif distance <= 104 and round(obs[13] * 14) == 4:
            action = Action.THROW
        elif distance <= 130:
            action = Action.JAB
        else:
            action = Action.ADVANCE
        obs, reward, terminated, truncated, info = env.step(action)
        score += reward
        if terminated or truncated:
            print(info["winner"], info["hp"], score)
            break
```

**Two-agent play.** After reset, agent A sees `obs` and agent B sees `info["opponent_obs"]`. Choose both commands from the same snapshot, then call `env.step(a, b)`. The next state of B and its reward are in `info["opponent_obs"]` and `info["opponent_reward"]`. Pass `None` for either action to let the built-in CPU operate that seat. The CPU is the default second player.

**Time and scoring.** One tick corresponds to 1/60 second of game time. Repeat may be 1 through 600 and stops immediately at the end of play. The reward for A is damage dealt minus damage taken, divided by 100. The last step adds +1 for winning, -1 for losing or zero for a draw. B always receives the opposite. A knockout or a 3,600-tick round limit ends the match. The higher remaining HP wins at timeout. Both endings set `terminated` to true and `truncated` stays false. Call `reset` before stepping again.

The info dictionary reports `hp` in seat order, elapsed `ticks`, `winner` and `policy_slots`. The latter gives both v2 decision indices in seat order as computed by the game. Winner 0 means A, 1 means B and -1 means a draw after termination or an ongoing round otherwise.

## What the agent sees

Actions are relative to the opponent. An advance always closes distance, regardless of side. Use an integer ID or the matching Python `Action` member.

| ID | Action | Effect |
|---|---|---|
| 0 | WAIT | Stay neutral |
| 1 | ADVANCE | Walk forward |
| 2 | RETREAT | Step back |
| 3 | JUMP | Jump forward |
| 4 | GUARD | Block strikes, including uppercuts. A fresh guard can produce a perfect block. |
| 5 | JAB | Quick punch |
| 6 | KICK | Longer strike, also chains from a landed jab |
| 7 | UPPERCUT | Slow, blockable launcher |
| 8 | DASH | Burst forward or switch sides after a grounded jab connects |
| 9 | THROW | Grab a grounded opponent within 104 units on tick 7 |
| 10 | NEUTRAL_JUMP | Jump straight up |
| 11 | BACK_JUMP | Jump away from the opponent |

Any strike command during a jump can trigger an aerial kick when high enough. Inputs during a locked state are subject to the same move rules as regular play.

A strike that interrupts startup earns 2 extra damage. A fresh guard can deflect a strike on the first three ticks and has an 18-tick cooldown. Continued guard still blocks ordinary strikes. Release and press again after cooldown for another perfect guard attempt. Throws bypass both forms of guard. Jump, jab first or move out of reach to escape.

Each observation is a list of 33 numbers. The original first 25 fields keep their old encodings. All values are in [-1, 1] except fields 12 and 13, which can reach 1.5. Paired fields list self first through index 30.

| Indices | Meaning |
|---|---|
| 0 | Horizontal separation divided by 1,120 |
| 1 | Distance to own rear wall divided by 1,120 |
| 2, 3 | Remaining HP divided by 100 |
| 4, 5 | Height above ground divided by 300 |
| 6, 7 | Vertical speed divided by 24, positive upward |
| 8, 9 | Remaining timed state duration divided by 60 |
| 10 | Time left as a fraction of 3,600 ticks |
| 11 | Remaining hit freeze divided by 10 |
| 12, 13 | Current state IDs divided by 14 |
| 14, 15 | Can act or chain a move, with 1 for yes. Some actions may still be unavailable. |
| 16-24 | One-hot opponent state for IDs 0-8. Aerial kick maps to 6. Other states produce zeros. |
| 25, 26 | Grounded jab connected with follow-up still pending, including hit freeze |
| 27, 28 | Remaining throw protection after rising divided by 5 |
| 29, 30 | Perfect guard cooldown divided by 18 |
| 31, 32 | Opponent in strike or grab startup, then self in startup, each 0 or 1 |

State IDs 0–8 match the original action names, with all three jump directions sharing state 3. States 9–14 are hurt, blockstun, falling, rising, KO and aerial kick. State IDs 15–21 mean attempting a grab, throwing, being thrown, slipping past, being turned, perfect guard and simultaneous throw escape, respectively. Use the termination flag to detect the end of play.

## How the example learns

Both trainers write `stick-q-v2` JSON with `repeat` set to 6 and exactly 47 integer entries in `actions`. Read one entry from the current state and hold that action for six ticks, even during hit freeze. No future inputs are visible.

| Slots | Decision |
|---|---|
| 0–41 | Seven opponent situations, each with six distances |
| 42 | Jab connected and the opponent has at most 12 HP left |
| 43 | Jab connected, own back wall within 130 units and opponent above 12 HP |
| 44 | Other connected grounded jabs |
| 45–46 | Jumping up versus coming down |

The special decisions 42–46 take precedence over regular situations. For slots 0–41, use `6 * group + band`. Groups 0–6 represent neutral, airborne, guarding, strike startup, committed move or stagger, grab startup, and falling, rising or protected. The first five distance bands end at 104, 130, 175, 193 and 340 game units inclusive. The sixth covers longer distances. See [policy.gd](policy.gd) for exact priority and state membership.

[train.py](train.py) estimates future reward for each of 12 actions in these 47 situations. The learner explores more often early in training. If it commits to a long move, the update includes delayed rewards until the next decision opportunity. At the end it tests a random player and the saved policy against the CPU on the same fresh seeds.

This intentionally small example ignores most observation features. It can learn useful tactics against one CPU and still repeat itself or fail against a human. Change the seed, compare more rounds with `--rounds 100`, and test both seats before drawing conclusions.

To change the bins, update `state_index` in both Python and Godot, and introduce a new schema for changed layouts. The integration checks compare the indices from both implementations. A neural network or different policy can already drive the simulation from Python. Using such a model in the graphical game would require a corresponding inference adapter.

## Optional Gymnasium interface

If Gymnasium and NumPy are installed in your Python environment, `from game.ml.fight_env import make_gym` provides `make_gym(repeat=6)`. It uses `Discrete(12)` actions and a 33-element float32 Box with the ranges described above. Call `env.close()` when finished. The integration suite runs Gymnasium’s environment checker only when the package is present.

## Other languages

For direct use, create a TCP listener on 127.0.0.1 with an ephemeral port. Start Godot with `--headless --path game --script res://ml/server.gd -- --connect-port PORT`. Accept one local connection, close the listener, then send one UTF-8 JSON object per line ending with a newline. Each request receives one response.

```json
{"op":"reset","seed":42}
{"op":"step","action":6,"opponent":-1,"repeat":6}
```

Seeds range from 0 to 2,147,483,647. The wire protocol uses -1 for the CPU. Omitted repeat defaults to one tick on the wire. Response fields are `obs`, `opponent_obs`, `reward`, `done`, `winner`, `ticks`, `hp` and `policy_slots`. Invalid commands return an `error` field. Closing the socket ends the worker. The player-facing game never opens this training socket.

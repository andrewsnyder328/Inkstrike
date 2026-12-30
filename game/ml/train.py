"""Train and evaluate a tiny tabular Q-learner against Inkstrike's CPU."""

import argparse
import json
from pathlib import Path
import random

if __package__:
    from .fight_env import Action, FightEnv
else:
    from fight_env import Action, FightEnv

REPEAT = 6
SCHEMA = "stick-q-v2"
SLOTS = 47
LEGACY = "stick-q-v1"
DEFAULT_PATH = Path(__file__).with_name("policy.json")


def legacy_index(obs):
    """Index a v1 policy using only original observations."""
    distance = int(obs[0] * 1120 + 0.5)
    band = sum(distance > limit for limit in (120, 140, 180, 340))
    foe = int(obs[13] * 14 + 0.5)
    if obs[5] > 0 or foe in (3, 14):
        group = 1   # Airborne
    elif foe in (4, 10):
        group = 2   # Guarding
    elif foe in (5, 6, 7):
        group = 3   # Attacking
    elif foe in (9, 11, 12):
        group = 4   # In recovery
    else:
        group = 0
    return group * 5 + band


def state_index(obs):
    """Match the 47 v2 decision slots in policy.gd, including during hit freeze."""
    if obs[25]:  # Landed grounded jab. A kick can finish a target with 12 HP.
        if obs[3] <= 0.12:
            return 42
        return 43 if obs[1] * 1120 <= 130.000001 else 44
    if int(obs[12] * 14 + 0.5) == 3:
        return 45 if obs[6] > 0 else 46
    distance = obs[0] * 1120
    band = sum(distance > limit + 0.000001 for limit in (104, 130, 175, 193, 340))
    foe = int(obs[13] * 14 + 0.5)
    if foe in (11, 12) or obs[28] > 0:
        group = 6  # Wake-up or throw protection
    elif obs[5] > 0 or foe in (3, 14):
        group = 1  # Airborne
    elif foe in (4, 10, 20):
        group = 2  # Guarding
    elif obs[31]:
        group = 5 if foe == 15 else 3  # Throw attempt or strike startup
    elif foe in (5, 6, 7, 8, 9, 15, 21):
        group = 4  # Already committed or staggered
    else:
        group = 0
    return group * 6 + band


def greedy(row):
    return max(range(len(row)), key=row.__getitem__)


def train(env, episodes, seed):
    rng = random.Random(seed)
    q = [[0.0] * len(Action) for _ in range(SLOTS)]
    for episode in range(episodes):
        # Try new actions frequently at first, then rely more on experience.
        fraction = episode / max(1, episodes - 1)
        epsilon = 0.8 - 0.72 * fraction
        learning_rate = 0.18 - 0.14 * fraction
        obs, _ = env.reset((seed + episode) % 2**31)
        while True:
            state = state_index(obs)
            action = rng.randrange(len(Action)) if rng.random() < epsilon else greedy(q[state])
            # Credit the action that started a move for hits later in its motion.
            # The deployed policy still selects inputs during recovery, e.g. to
            # cancel a jab into a kick, so keep using it during those ticks.
            value, discount = 0.0, 1.0
            held = action
            while True:
                obs, reward, done, _, _ = env.step(held)
                value += discount * reward
                discount *= 0.98
                if done or obs[14] or obs[25]:
                    break
                held = greedy(q[state_index(obs)])
            if not done:
                value += discount * max(q[state_index(obs)])
            q[state][action] += learning_rate * (value - q[state][action])
            if done:
                break
    return {
        "schema": SCHEMA, "repeat": REPEAT, "seed": seed, "episodes": episodes,
        "actions": [greedy(row) for row in q], "q": q,
    }


def load_policy(path):
    model = json.loads(path.read_text(encoding="utf-8"))
    legacy = isinstance(model, dict) and model.get("schema") == LEGACY
    slots, count = (25, 9) if legacy else (SLOTS, len(Action))
    if (not isinstance(model, dict) or model.get("schema") not in (LEGACY, SCHEMA)
            or model.get("repeat") != REPEAT or not isinstance(model.get("actions"), list)
            or len(model["actions"]) != slots
            or not all(type(a) is int and 0 <= a < count for a in model["actions"])):
        raise ValueError(f"Invalid Inkstrike policy in {path}")
    return model


def evaluate(env, model, rounds, seed):
    rng = random.Random(seed)
    index = legacy_index if model and model["schema"] == LEGACY else state_index
    wins = losses = 0
    total = 0.0
    for i in range(rounds):
        obs, _ = env.reset((seed + i) % 2**31)
        while True:
            action = model["actions"][index(obs)] if model else rng.randrange(len(Action))
            obs, reward, done, _, info = env.step(action)
            total += reward
            if done:
                wins += info["winner"] == 0
                losses += info["winner"] == 1
                break
    return f"{wins} wins, {losses} losses, {rounds - wins - losses} draws, mean reward {total/rounds:+.3f}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--episodes", type=int, default=300, help="training rounds, default 300")
    parser.add_argument("--seed", type=int, default=17)
    parser.add_argument("--rounds", type=int, default=30, help="evaluation rounds per agent")
    parser.add_argument("--model", type=Path, default=DEFAULT_PATH, help="policy file to save or load")
    parser.add_argument("--evaluate", action="store_true", help="test the saved model without writing")
    args = parser.parse_args()
    if args.episodes < 1 or args.rounds < 1:
        parser.error("episodes and rounds must be positive")
    with FightEnv(repeat=REPEAT) as env:
        if not args.evaluate:
            print(f"Training against CPU for {args.episodes} rounds...", flush=True)
            model = train(env, args.episodes, args.seed)
            args.model.parent.mkdir(parents=True, exist_ok=True)
            temp = args.model.with_suffix(".json.tmp")
            temp.write_text(json.dumps(model, indent=2) + "\n", encoding="utf-8")
            temp.replace(args.model)
            print(f"Saved {args.model}")
        saved = load_policy(args.model)
        test_seed = saved.get("seed", args.seed) + saved.get("episodes", 0)
        print("Random vs CPU  ", evaluate(env, None, args.rounds, test_seed))
        print("Learned vs CPU ", evaluate(env, saved, args.rounds, test_seed))


if __name__ == "__main__":
    main()

"""Integration checks for the real headless Godot project. Run with Python."""

from importlib.util import find_spec
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

if __package__:
    from .fight_env import Action, FightEnv, OBS_HIGH, OBS_SIZE, make_gym
    from .train import DEFAULT_PATH, LEGACY, SCHEMA, SLOTS, greedy, legacy_index, load_policy, state_index, train
else:
    from fight_env import Action, FightEnv, OBS_HIGH, OBS_SIZE, make_gym
    from train import DEFAULT_PATH, LEGACY, SCHEMA, SLOTS, greedy, legacy_index, load_policy, state_index, train


class MatchTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.env = FightEnv(repeat=6)
        cls.addClassCleanup(cls.env.close)

    def test_parallel_workers_and_action_repeat(self):
        # Repeating an input must preserve the simulated result, including
        # scripted CPU choices, hit freeze, rewards and early termination.
        with FightEnv(repeat=1) as slow:
            self.assertEqual(self.env.reset(12), slow.reset(12))
            for _ in range(600):
                obs, reward, done, truncated, info = self.env.step(None)
                expected = 0.0
                for _ in range(6):
                    other, r, end, _, meta = slow.step(None)
                    expected += r
                    if end:
                        break
                self.assertEqual(obs, other)
                self.assertEqual(len(obs), OBS_SIZE)
                for seat, view in enumerate((obs, info["opponent_obs"])):
                    self.assertTrue(all(-1 <= x <= maximum for x, maximum in zip(view, OBS_HIGH)))
                    self.assertEqual(state_index(view), info["policy_slots"][seat])
                self.assertAlmostEqual(reward, expected)
                self.assertEqual(info["opponent_reward"], -reward)
                self.assertEqual(done, end)
                self.assertFalse(truncated)
                for key in ("ticks", "winner", "hp", "opponent_obs"):
                    self.assertEqual(info[key], meta[key])
                if done:
                    break
            self.assertTrue(done)

    def test_self_play_and_knockout(self):
        self.env.reset()
        self.env.step(Action.ADVANCE, Action.WAIT, repeat=78)
        obs, reward, done, _, info = self.env.step(Action.JAB, Action.WAIT, repeat=5)
        self.assertFalse(done)
        self.assertEqual(info["hp"], [100, 94])
        self.assertAlmostEqual(reward, 0.06)
        self.assertEqual(obs[2:4], info["opponent_obs"][3:1:-1])
        self.assertGreater(obs[11], 0)
        _, final, done, _, info = self.env.step(Action.UPPERCUT, Action.WAIT, repeat=600)
        self.assertTrue(done)
        self.assertLess(info["ticks"], 683)
        self.assertEqual(info["winner"], 0)
        self.assertAlmostEqual(reward + final, 2.0)
        with self.assertRaises(ValueError):
            self.env.step(0)

    def test_timeout_and_recovery_from_invalid_input(self):
        self.env.reset()
        for invalid in (dict(action=12), dict(action=0, opponent=-2), dict(action=1, repeat=0)):
            with self.assertRaises(ValueError):
                self.env.step(**invalid)
        for _ in range(6):
            _, reward, done, truncated, info = self.env.step(0, 0, repeat=600)
            self.assertEqual(reward, 0)
        self.assertTrue(done)
        self.assertFalse(truncated)
        self.assertEqual((info["ticks"], info["winner"]), (3600, -1))
        self.assertEqual(self.env.reset()[1]["ticks"], 0)

    def test_policy_and_reproducibility(self):
        model = load_policy(DEFAULT_PATH)
        if "q" in model:
            self.assertEqual(model["actions"], [greedy(row) for row in model["q"]])
        obs, _ = self.env.reset()
        self.assertEqual(legacy_index(obs), 4)
        self.assertEqual(state_index(obs), 5)
        first = train(self.env, 3, 7)
        self.assertEqual(first["schema"], SCHEMA)
        self.assertEqual(len(first["actions"]), SLOTS)
        self.assertEqual(first["actions"], [greedy(row) for row in first["q"]])
        self.assertTrue(all(len(row) == len(Action) for row in first["q"]))
        self.assertEqual(first, train(self.env, 3, 7))
        self.assertTrue(any(abs(v) > 0 for row in first["q"] for v in row))

    def test_both_policy_layouts(self):
        with TemporaryDirectory() as folder:
            path = Path(folder) / "test.json"
            for schema, slots, last in ((LEGACY, 25, 8), (SCHEMA, SLOTS, 11)):
                model = {"schema": schema, "repeat": 6, "actions": [last] * slots}
                path.write_text(json.dumps(model))
                self.assertEqual(load_policy(path), model)
                for invalid in ([last + 1] * slots, [last] * (slots - 1), [True] * slots):
                    path.write_text(json.dumps(dict(model, actions=invalid)))
                    with self.assertRaises(ValueError):
                        load_policy(path)

    def close_range(self):
        self.env.reset()
        self.env.step(Action.ADVANCE, Action.WAIT, repeat=78)

    def test_throw_and_directional_jumps(self):
        self.close_range()
        obs, _, _, _, info = self.env.step(Action.THROW, Action.GUARD, repeat=1)
        self.assertEqual(obs[32], 1)
        self.assertEqual(info["policy_slots"], [12, 30])
        obs, _, _, _, _ = self.env.step(Action.WAIT, Action.GUARD)
        self.assertEqual([round(x * 14) for x in obs[12:14]], [16, 17])
        obs, reward, _, _, info = self.env.step(Action.WAIT, Action.WAIT, repeat=32)
        self.assertEqual(info["hp"], [100, 90])
        self.assertAlmostEqual(reward, 0.1)
        self.assertAlmostEqual(obs[0] * 1120, 150)
        for jump, speed in ((Action.JUMP, 5.6), (Action.NEUTRAL_JUMP, 0), (Action.BACK_JUMP, -4.8)):
            self.env.reset()
            obs, _, _, _, info = self.env.step(jump, Action.WAIT)
            self.assertAlmostEqual(obs[0] * 1120, 430 - 6 * speed)
            self.assertEqual(info["policy_slots"][0], 45)

    def test_versus_startup_and_guard(self):
        self.close_range()
        obs, _, _, _, info = self.env.step(Action.JAB, Action.UPPERCUT, repeat=5)
        self.assertEqual(info["hp"], [100, 92])
        self.assertEqual(obs[25], 1)
        self.close_range()
        _, _, _, _, info = self.env.step(Action.WAIT, Action.UPPERCUT, repeat=14)
        self.assertEqual(info["policy_slots"][0], 18)
        obs, _, _, _, info = self.env.step(Action.GUARD, Action.WAIT, repeat=2)
        self.assertEqual(round(obs[12] * 14), 20)
        self.assertGreater(obs[29], 0)
        self.assertEqual(info["hp"], [100, 100])

    def test_both_jab_routes_at_every_decision_offset(self):
        for offset in range(6):
            for route in (Action.KICK, Action.DASH):
                self.close_range()
                obs, _, _, _, info = self.env.step(Action.JAB, Action.WAIT, repeat=5 + offset)
                self.assertEqual(info["policy_slots"][0], 44)
                self.assertEqual(info["opponent_obs"][26], 1)
                for _ in range(4):
                    action = route if obs[25] else Action.WAIT
                    obs, _, _, _, info = self.env.step(action, Action.GUARD)
                self.assertEqual(info["hp"], [100, 82 if route == Action.KICK else 94])
                if route == Action.DASH:
                    self.assertLess(obs[1], 0.5)
                    self.assertAlmostEqual(obs[0] * 1120, 115)

    def test_policy_boundaries(self):
        obs, _ = self.env.reset()
        for i, boundary in enumerate((104, 130, 175, 193, 340)):
            obs[0] = boundary / 1120
            self.assertEqual(state_index(obs), i)
            obs[0] += 0.1 / 1120
            self.assertEqual(state_index(obs), i + 1)
        obs[25], obs[1] = 1, 0.0
        self.assertEqual(state_index(obs), 43)
        obs[3] = 0.12
        self.assertEqual(state_index(obs), 42)

    @unittest.skipUnless(find_spec("gymnasium"), "Gymnasium is optional")
    def test_gymnasium(self):
        from gymnasium.utils.env_checker import check_env
        env = make_gym()
        self.addCleanup(env.close)
        check_env(env, skip_render_check=True)


if __name__ == "__main__":
    unittest.main(verbosity=2)

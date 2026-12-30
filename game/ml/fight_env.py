"""Python 3.10+ client for the headless Godot simulation. No dependencies."""

from enum import IntEnum
import json
import operator
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import time

PROJECT = Path(__file__).resolve().parents[1]
OBS_SIZE = 33
# State IDs retain the v1 divisor of 14, including new IDs up to 21.
OBS_HIGH = [1.0] * OBS_SIZE
OBS_HIGH[12:14] = [21 / 14, 21 / 14]


class Action(IntEnum):
    WAIT = 0
    ADVANCE = 1
    RETREAT = 2
    JUMP = 3
    GUARD = 4
    JAB = 5
    KICK = 6
    UPPERCUT = 7
    DASH = 8
    THROW = 9
    NEUTRAL_JUMP = 10
    BACK_JUMP = 11


def _godot():
    if binary := os.environ.get("GODOT_BIN"):
        return binary
    for name in ("godot4", "godot"):
        if binary := shutil.which(name):
            return binary
    # The Windows standalone installation often includes the full version.
    if os.name == "nt":
        for folder in os.get_exec_path():
            if folder and Path(folder).is_absolute():
                for binary in Path(folder).glob("Godot_v4*_win64.exe"):
                    return str(binary)
    if os.name == "posix" and Path("/Applications/Godot.app").is_dir():
        return "/Applications/Godot.app/Contents/MacOS/Godot"
    raise FileNotFoundError("Install Godot 4.6+ or set GODOT_BIN to the Godot executable.")


class FightEnv:
    """One isolated match worker. Use a context manager or call close() when done."""

    def __init__(self, repeat=6):
        self.repeat = operator.index(repeat)
        if not 1 <= self.repeat <= 600:
            raise ValueError("repeat must be in 1..600")
        self._process = self._socket = self._reader = None
        self._logs = tempfile.TemporaryDirectory(prefix="inkstrike-")
        try:
            # The OS chooses a unique loopback port. Release the listener as soon
            # as our Godot process connects, so workers can run in parallel.
            with socket.socket() as listener:
                listener.bind(("127.0.0.1", 0))
                listener.listen(1)
                listener.settimeout(0.2)
                command = [
                    _godot(), "--headless", "--path", str(PROJECT),
                    "--log-file", str(Path(self._logs.name) / "worker.log"),
                    "--script", "res://ml/server.gd",
                    "--", "--connect-port", str(listener.getsockname()[1]),
                ]
                self._process = subprocess.Popen(
                    command, stdout=subprocess.DEVNULL,
                    creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0),
                )
                deadline = time.monotonic() + 15
                while self._process.poll() is None and time.monotonic() < deadline:
                    try:
                        self._socket, _ = listener.accept()
                        break
                    except socket.timeout:
                        pass
                if self._socket is None:
                    raise RuntimeError("Godot worker failed to connect. Check GODOT_BIN and script errors.")
            self._socket.settimeout(15)
            self._socket.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            self._reader = self._socket.makefile("rb")
        except BaseException:
            self.close()
            raise

    def _request(self, **request):
        if self._socket is None:
            raise RuntimeError("This environment is closed")
        self._socket.sendall((json.dumps(request) + "\n").encode())
        line = self._reader.readline(65536)
        if not line:
            raise RuntimeError("Godot worker disconnected")
        result = json.loads(line)
        if "error" in result:
            raise ValueError(result["error"])
        obs = result.pop("obs")
        reward = result.pop("reward")
        done = result.pop("done")
        result["opponent_reward"] = -reward
        return obs, reward, done, False, result

    def reset(self, seed=0):
        """Start a round. Return (33-float observation, info)."""
        obs, _, _, _, info = self._request(op="reset", seed=operator.index(seed))
        return obs, info

    def step(self, action, opponent=None, *, repeat=None):
        """Hold actions for repeat ticks. None selects the scripted bot for a seat.

        Return (obs, reward, terminated, truncated, info). Timeouts are scored
        by the game and terminate the round. No external truncation is applied.
        """
        return self._request(
            op="step",
            action=-1 if action is None else operator.index(action),
            opponent=-1 if opponent is None else operator.index(opponent),
            repeat=self.repeat if repeat is None else operator.index(repeat),
        )

    def close(self):
        if self._reader is not None:
            self._reader.close()
            self._reader = None
        if self._socket is not None:
            self._socket.close()
            self._socket = None
        if self._process is not None:
            try:
                self._process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self._process.kill()
                self._process.wait()
            self._process = None
        self._logs.cleanup()

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self.close()


def make_gym(repeat=6):
    """Optional Gymnasium adapter. Install gymnasium and numpy only to use this."""
    import gymnasium as gym
    import numpy as np

    class InkstrikeEnv(gym.Env):
        action_space = gym.spaces.Discrete(len(Action))
        observation_space = gym.spaces.Box(
            low=np.full(OBS_SIZE, -1.0, dtype=np.float32),
            high=np.asarray(OBS_HIGH, dtype=np.float32), dtype=np.float32,
        )
        render_mode = None

        def __init__(self):
            super().__init__()
            self.match = FightEnv(repeat)

        def reset(self, *, seed=None, options=None):
            super().reset(seed=seed)
            game_seed = int(self.np_random.integers(2**31)) if seed is None else seed % 2**31
            obs, info = self.match.reset(game_seed)
            return np.asarray(obs, dtype=np.float32), info

        def step(self, action):
            obs, reward, done, truncated, info = self.match.step(action)
            return np.asarray(obs, dtype=np.float32), reward, done, truncated, info

        def close(self):
            self.match.close()

    return InkstrikeEnv()

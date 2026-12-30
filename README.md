# Inkstrike

[Download for Windows](https://github.com/andrewsnyder328/Inkstrike/releases/latest/download/Inkstrike-Windows-x64.zip) · [Watch CPU vs. agent](build/Inkstrike%20-%20CPU%20vs%20Agent.mp4) · [Animation reel](build/Inkstrike%20Reel.mp4) · [Godot project](game/project.godot) · [ML interface](game/ml/README.md)

One stick fighter, Kai, faces a mirrored opponent on a rooftop. The red scarf is yours. The cyan scarf belongs to your opponent.

![Kai demonstrates a throw, a jab combo, a perfect guard and a flying kick](build/Inkstrike.gif)

**Windows x64** — Extract the release ZIP and run `Inkstrike.exe`. The game includes the trained opponent. To use the training scripts with this download, extract the ZIP into the source checkout’s `build` folder.

**From source** — Import `game/project.godot` into Godot 4.7.2 and press F5.

Choose **VS CPU**, **Practice** or **VS Model** with Left and Right. Press the bottom face button or **Enter** to fight. Press the left face button or **V** at the title screen to watch the CPU spar with the learned model. A round lasts 60 seconds or until a knockout. The fighter with the most health wins on timeout.

Watch Kai shift weight into a kick, tuck through a throw and brace on landing. The scarves follow each fighter’s momentum, and the rooftop moves in layers as the camera follows the action. The opening bow and victory pose bookend each match. Combat still runs at 60 ticks per second with the same hit and guard timing.

## Controller setup

Press **Menu** on Xbox, **Options** on PlayStation, **+** on Nintendo or **F1** at Fighter Select to open [controller options](build/Controller%20Options.png). Use the D-pad or left stick to move between rows and columns. The bottom face button confirms and the right face button goes back. Menu controls stay fixed when you change combat buttons.

- Select a combat action, confirm, then press a face button, bumper, trigger or left stick click. If the button already has a move, the two moves swap. Press Menu, Options or + to cancel capture.
- Adjust the stick dead zone from 20% to 60%. If diagonal movement causes unintended jumps, turn **Stick up / down** off. The D-pad still jumps and guards.
- Choose **Off**, **Light** or **Full** vibration on supported devices. Use **Button labels** to override automatic Xbox, PlayStation or Nintendo prompts. These settings and the button layout save locally.
- If the active controller disconnects during your match, the game pauses. Press the menu button on a replacement pad to resume. To switch pads between fights, press a button on the other pad at Fighter Select.

| Action | Keyboard | Xbox defaults |
|---|---|---|
| Move | A / D or Left / Right | D-pad or left stick |
| Jump straight up | W or Up | A or Up |
| Jump toward or away | Hold a direction and jump | Hold a direction and jump |
| Guard or perfect guard | S or Down | LB or Down |
| Dash forward | Space | RB |
| Jab, kick, uppercut | J, K, L | X, B, Y |
| Shoulder throw | U | LT |
| Move list | H | Press right stick, or Y in menus |
| Rebind throw in move list | T | Y |
| Pause or resume | Esc | Menu / Start |
| Change dummy in practice | Tab | View / Back |
| Fighter Select, watch CPU vs model | V | X |
| Options | F1 in menus | Menu at Fighter Select, X on pause or results |
| Restart | R | Pause, then Restart |
| Rematch | Enter at results | A on Rematch |
| Mute, fullscreen | M, F11 | Options, then Sound or Fullscreen |
| Quit | Options | Options, then confirm Exit game |

## Try the new moves

**Press H or click the right stick** to open the move list. It pauses combat and works from Fighter Select too. Choose **Rebind throw** to assign a controller button or an unused keyboard letter or digit.

- **Hold guard** to block any strike, including the uppercut. Start guarding within the final three simulation ticks before or on impact to earn **Perfect Guard**. It pushes the attacker farther away and reduces your recovery to five ticks. A fresh attempt requires releasing guard and waiting out the 18-tick cooldown. At 60 ticks per second the window is 50 ms.
- **Press U at close range** to throw for 10 damage. The grab connects on tick seven within 104 units. A jab started at the same time wins. Jump, back away or match the throw to escape. Missing leaves 20 ticks of recovery. Fallen, rising, airborne and stunned fighters are safe from grabs, with five ticks of protection after getting up.
- **Press J, then K as the jab connects** to deal 18 total damage. **J, then Space** keeps the jab’s 6 damage and swaps sides. Only a hit on a grounded target unlocks either branch. If the kick is late the opponent can block it. The side switch ends with both fighters able to act together.
- **Press W alone** for a neutral jump. Hold left or right at takeoff to commit to that direction. Tap any strike once in the air for a flying kick.
- **Interrupt an attack or throw during its windup** to score a counter hit. It adds 2 damage and two ticks of impact pause. Trades and hits on recovery do ordinary damage.

### Practice

**Tab** cycles through seven opponents and resets spacing. **R** restarts the current drill. The health bars refill between exchanges.

| Dummy | Try this |
|---|---|
| Stand | Walk in, practice jump arcs, then hit a stationary target. |
| Guard | Blocked uppercuts leave you open. Use U to throw the defender. |
| Spar | Try the scripted CPU with unlimited health and time. |
| Guard after hit | Try both jab branches. A late kick gets blocked. |
| Kick drill | Watch the red timing bar fill, then guard just before the kick lands. |
| Throw drill | Press J as the dummy reaches or jump straight up to avoid the throw. |
| Random guard | Recognize the difference between a hit and a block. |

## Play the self-trained opponent

The Windows game and source project include the same [v2 self-play opponent](game/ml/checkpoints/selfplay-v2.json). The Windows executable first checks for [a local override](build/policy.json) at Fighter Select. Copy the checkpoint over the override to restore the default. The [previous self-play model](game/ml/checkpoints/selfplay.json) still works.

The [evaluation](game/ml/checkpoints/selfplay-v2-results.json) recorded 196 wins across 100 paired CPU seeds played in both seats. All 60 fixed-input trials against advance, guard and neutral jump finished before timeout. This opponent favors the jab–kick route. The scripted CPU also uses the side switch when cornered.

## Train against the scripted CPU

With Godot and Python 3.10+ on PATH, double-click [Train opponent.cmd](Train%20opponent.cmd) on Windows. It trains a new 300-round policy with a random seed and replaces the local override at `build/policy.json`. Restart the executable, then choose **VS Model** or press **V**. Rename that JSON file to return to the embedded example.

For repeatable experiments, run these commands from this directory. The example uses only the Python standard library and a headless Godot process.

```powershell
python game/ml/train.py --evaluate
python game/ml/train.py --episodes 300 --seed 17 --model build/policy.json
python game/ml/test_env.py
```

The [training guide](game/ml/README.md) covers custom agents, self-play, 33 observations, 12 actions, rewards and the optional Gymnasium wrapper. Both v1 and v2 action tables load in the game. New models use 47 decisions.

## Project and tests

- [sim.gd](game/sim.gd) contains fixed-tick combat, damage, collisions, CPU decisions and observations. Both the game and training worker call it.
- [controls.gd](game/controls.gd) tracks the active controller, button presses and holds, stick thresholds, saved layouts and feedback. [options.gd](game/options.gd) handles setup and rebinding.
- [rig.gd](game/rig.gd) defines the poses and draws the fighters. [motion.gd](game/motion.gd) blends poses, aligns strikes with targets, simulates the scarves and tracks previous poses for afterimages.
- [effects.gd](game/effects.gd) draws impact bursts and trails. [stage.gd](game/stage.gd) animates the rooftop and skyline. [foley.gd](game/foley.gd) generates sound.
- [main.gd](game/main.gd) handles the menus, keyboard and gamepad controls, camera, match flow and policy selection. The Windows export preset embeds the project and model in one executable. [Godot notices](build/Godot%20notices.txt) accompany it.

Replace `godot` below with the name of your engine executable if needed. Use a fresh output name if the Windows executable is open. The final command records the move examples.

```powershell
godot --headless --path game --script res://tests/combat_test.gd
godot --headless --path game --script res://tests/animation_test.gd
godot --headless --path game --script res://tests/play_test.gd
godot --headless --path game --script res://tests/controller_test.gd
godot --headless --path game --export-release "Windows Desktop" (Join-Path (Get-Location) "build/Inkstrike-new.exe")
godot --path game -- --watch 290
godot --path game --fixed-fps 60 --write-movie (Join-Path $env:TEMP "inkstrike.avi") --script res://tests/preview.gd
```

---

## What makes a good fighting game?

[How to deepen Inkstrike](research/inkstrike/Mechanics.html) compares ten fighting games with the original prototype. Try the interactive kick spacing test, see the corner knockdown results and compare two proposed jab endings. The [Godot tests](research/inkstrike/measure.gd) and [measurements](research/inkstrike/measurements.json) accompany the study.

[Open the searchable guide](Fighting%20Game%20Design.html) · [Read the 40-page PDF](output/pdf/Fighting%20Game%20Design.pdf)

**The most revealing playtest is the rematch.** After losing an exchange, can a player explain what happened, choose a different answer and carry it out? Can the opponent then adapt? These questions connect the combat system, presentation, engineering and learning tools.

## Five decisions to make early

1. **Choose what the fight rewards.** A side-view duel might reward controlling the ground just outside an opponent’s reach. A platform fighter can reward recovering from being launched. A combat-sport simulation might ask whether pursuing a finish is worth the energy. Put that choice into the first playable version. Compare [Nintendo’s launch and recovery rules](https://www.smashbros.com/en_US/howtoplay/basic.html) with [EA’s stamina changes](https://www.ea.com/games/ufc/ufc-5/news/ufc-5-patch-notes-4).
2. **Make a powerful option costly somewhere.** Strength can create a whole game plan when an opponent has a practical way to exploit its weakness. In a Strive beta, small vulnerable regions helped jump attacks beat grounded counters. A separate issue made a simple combo so rewarding that alternatives had little appeal. Those need different fixes. [Arc System Works’ beta analysis](https://www.arcsystemworks.jp/guiltygear/db/en/volume2.php)
3. **Decide what players should see coming.** A quick strike can reward anticipation. A slower overhead meant to be blocked on sight needs a distinguishing cue early enough to use. Test both with competing threats, a loud mix and realistic online conditions. [Infil on reaction time](https://ki.infil.net/reaction.html) and [Killer Instinct’s audio postmortem](https://www.gamedeveloper.com/audio/postmortem-greater-accessibility-through-audio-in-i-killer-instinct-i-)
4. **Make the same situation reproducible.** Save the inputs, starting state and rules version. A designer can inspect a bug, a player can retry a loss, and an online match can correct a prediction. [GGPO’s developer guide](https://github.com/pond3r/ggpo/blob/master/doc/DeveloperGuide.md) and [Chris Huval on replay rewind](https://cdhuval.tech/thems-fightin-herds-2020/)
5. **Build for different reasons to return.** Include a short solo goal, a quick route back to a friend and a way to practice a difficult matchup. Interest in solo play and story was especially visible among newer respondents to [Arc System Works’ voluntary survey](https://www.guiltygear.com/ggst/en/news/post-5340/). Test the mix with your own audience.

## Reading paths

| Question | Pages |
|---|---|
| What makes a duel deep, fair and expressive? | 3-11 |
| What changes in 3D, platform, tag, arena, brawler or sport formats? | 12-13 |
| How should controls, animation, audio, accessibility and learning work together? | 14-20 |
| How do we measure responsiveness and test online play? | 21-24 |
| How do we balance, support and fund the game? | 25-28 |
| What should the first prototype and paired test contain? | 29-32 |
| Which sources support each claim? | 33-40 |

The web guide works offline. Open page 6 to experiment with attack timing. Its model assumes both attacks reach, both start immediately, and simultaneous hits trade. Pages 29-30 show how changing distance can reverse the result.

The proposed move values and playtests are examples. No original playtest was conducted. Source links describe the builds, methods or perspectives cited.

## Editing

The text and references live in [chapters.txt](research/chapters.txt) and [sources.txt](research/sources.txt). Run `python research/build.py` with Python 3 to rebuild the standalone HTML. To refresh the PDF, print the HTML from a Chromium browser on US Letter paper at 100% scale with backgrounds enabled, margins off and browser headers and footers disabled. Check each page after editing.

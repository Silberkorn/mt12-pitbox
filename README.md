# MT12 PitBox

Setup wizard, dashboard, drive aids, steering and feel page for 2-channel electric RC race cars on the **RadioMaster MT12** (EdgeTX 2.12, ExpressLRS or 4in1 module). Everything you need at the track, without the EdgeTX menus.

Includes a ready-made base model for the car, set up by the **Race Setup** wizard in a few steps.

**Found a bug or have a wish?** Please [tell us](#feedback-bugs-and-wishes), every report helps.

<p align="center"><img src="docs/pitbox-screens.gif" alt="MT12 PitBox screens on a RadioMaster MT12: dashboard, steering page, Race Setup new car, car created, ELRS settings" width="480"></p>

## Why PitBox?

The MT12 is a great radio for RC racing, but getting it race ready is hard for many drivers:

- **RadioMaster's RM OS** (beta) is not race ready yet. It uses classic menus and still lacks things racers need, for example trimming the brake rate during a run, and its home screen is very basic.
- **RadioMaster's MT12 Racing Lua** has many features, but it is far too complicated to set up: mixers installed by hand, many menus to work through, and the scripts are compiled, so nobody can read or adapt them.
- **Plain EdgeTX** can do all of it, but only for people who know their way around inputs, mixes, logical switches and special functions.

PitBox keeps EdgeTX and puts a simple layer on top, made for the track.

### What you get

- **A new car in minutes:** the Race Setup wizard creates the model, picks a free receiver ID and guides you through steering, throttle and failsafe. No EdgeTX menus, no renaming of model files.
- **ELRS or 4in1:** works with both MT12 versions. ELRS is set up for racing by the wizard: 500 Hz, Wide switch mode, telemetry 1:32, 100 mW (EU) or 250 mW (FCC) with dynamic power. With the 4in1 module the wizard sets the protocol (FrSky, Futaba SFHSS, Radiolink, Corona, Hitec) and shows how to bind.
- **Adjust everything at the track:** steering and brake rate and the steering feel on the trims, drive aids on their own page (steer cut also on T5), steering end points, center and expo on the steering page, run time on the dashboard. All with the rotary, no menus.
- **Drive aids without a mixer script:** soft launch, steer cut, corner brake and steer limit are plain EdgeTX mixes. If a script stops, steering and throttle keep working.
- **Feel:** smoother steering and gas response in 15 levels, similar in idea to the *Feeling* setting of Futaba race radios. The only mixer script in PitBox, and built so it can fail safely: it only adds a correction, and if it stops or hangs, EdgeTX or a watchdog switches the correction off and the car drives on without it.
- **A dashboard made for racing:** steering and throttle output, rates, expo, TX power, arming state and a run timer that counts down and announces the last minutes.
- **Safe by default:** throttle cut on SD (with ELRS also ELRS arming), LED shows the state.
- **Open and readable:** MIT license, plain Lua and YAML, comments in every file. Drive aid profiles and settings are tables at the top of the scripts, easy to change.
- **Stock EdgeTX 2.12:** no custom firmware, nothing to flash. Copy the `SCRIPTS` folder to the SD card and start Race Setup. So far tested only with **EdgeTX 2.12.6** on the MT12.

### The dashboard at a glance

```
+--------------------------------+
|#RACECAR###########7.7V##14:32##|  model name, TX battery, clock (inverted bar)
|ST [#####|        ]       -38%  |  steering output (CH1)
|TH [     |####    ]       +25%  |  throttle/brake output (CH2)
|[STR ] [FEEL] [BRK ] [EXP ]     |  steering rate, steering feel, brake rate, expo
| 100     5      50     10       |
| ====   ==     ==     =         |  fill bar (feel: 0-15)
|TX 250mW    [ARM]      > 03:21  |  TX power, arming state, run timer
+--------------------------------+
```

## Model template (`MODELS/racecar.yml`)

- **Channels:** CH1 steering, CH2 throttle/brake. CH9–CH13 are internal helper channels for the drive aids (see below), CH14 is the steering input for the feel filter; the receiver only needs CH1 and CH2.
- **Inputs:** *GAS* (trigger forward, rate GV2), *ST* (steering, rate GV1, expo on SA), *BRK* (trigger back, rate GV3).
- **Rates via global variables, adjustable on the trims:**
  - GV1 *Str*: steering dual rate (100 %, T2)
  - GV2 *Thr*: forward throttle (100 %, no trim: T3 sets the steering feel, change it in the GVAR menu if needed)
  - GV3 *Brk*: brake/reverse (50 %, T4)
- **Steering expo on SA:** three lines in input *ST* with 0 % (SA up), 10 % (SA middle) and 20 % (SA down). The switch warning expects SA up at startup.
- **Safety:** SD toggles throttle cut (CH2 forced to neutral). The LED shows green when safe and red when armed. With ELRS, ELRS arming is on SD position 2 as well (a 4in1 module has no arming, there throttle cut alone keeps the car safe).
- **Session:** SB starts and stops the run timer (RUN), the total timer (GES), telemetry logging and the start/stop voice calls.
  - The run timer counts down from 5:00 by default. The remaining time is announced at 3, 2 and 1 minute (by the dashboard script), the last seconds are counted down by voice. Change the run time on the dashboard (see below).
  - Logging writes a CSV to `/LOGS` on the SD card every 0.2 s while the session is running.
  - It is independent of arming: it also logs while throttle cut is active, and it does not log when the car is armed without a running session.
- **Extras:** P2 sets the volume, SC takes a screenshot.
- **Display:** telemetry page 1 is the `dash` script, page 2 (PAGE>) the `aids` script, page 3 the `steer` script, page 4 the `feelpg` script.
- **Custom script:** slot 1 runs the mixer script `feel` (see *Feel* below), with logical switches L7–L9 as its watchdog and GV8 *Fel* for its levels.
- **Clean start:** timers are reset, no endpoints or trims are stored, receiver ID 5.
- **Setup flag:** GV9 *Set* is used by the Race Setup wizard (next setup step, 0 = done).

## Dashboard script (`SCRIPTS/TELEMETRY/dash.lua`)

Shows the model name (a blinking *SETUP>TOOLS* instead while Race Setup is not finished, see below), TX battery voltage (blinks below the radio's battery warning), clock, steering/throttle monitor, four tiles with a fill bar: steering rate (GV1), steering feel level (GV8, 0-15, see *Feel*), brake rate (GV3) and the steering expo of the active line of input *ST* (a rate of 0 blinks; forward throttle GV2 is not shown), TX power (ELRS `TPWR` sensor; *TX --* with a 4in1 module, which does not report it), arming state (`ARM` inverted, `DISARM` while throttle cut is active) and the session timer with a play triangle while it runs and a pause sign while it is stopped. Settings (GVARs, channels, expo input, timer, cut switch) are at the top of the script.

**Run time:** while the run timer is stopped, press **ENTER** on the dashboard. The time blinks next to *RUN*; the rotary changes it in steps of 15 s (0:30 to 60:00), **ENTER** sets it and resets the timer to the full time, **EXIT** cancels. ENTER followed by ENTER simply resets the timer.

## Drive aids (`SCRIPTS/TELEMETRY/aids.lua`)

Four drive aids, built from plain EdgeTX mixes in the model. There is no mixer script, so nothing stops working if Lua runs out of memory; the `aids` page only shows and sets the values. **All aids are off in the template.**

| Tile | GVAR | What it does | Range |
|---|---|---|---|
| LNCH | GV4 *Lch* | Soft launch: gas rises slower, lifting stays instant | OFF, 1 = 0.3 s, 2 = 0.6 s, 3 = 1.0 s to full gas |
| CUT | GV5 *Cut* | Steer cut: less gas with steering. **Also on T5** | 0–100 % reduction at full lock |
| CBRK | GV6 *CBk* | Corner brake: less brake with steering | 0–100 % reduction at full lock |
| SLIM | GV7 *SLm* | Steer limit: less steering with gas | 0–100 % reduction at full gas |

```
+--------------------------------+
|#DRIVE AIDS###############14:32#|
|[LNCH] [CUT ] [CBRK] [SLIM]     |  value and fill bar; the tile is inverted
| OFF     30     40     25       |  while the aid is working right now
|         ^                      |  selected tile
|Less gas when steering          |
|now -12%                        |  live effect of the selected aid
|Turn=select ENT=edit    T5=CUT  |
+--------------------------------+
```

**Controls:** turn the wheel to select a tile, ENTER to edit, turn to change the value, ENTER (or EXIT) to finish. PAGE< / PAGE> switch between dashboard and aids page.

**How it works:**

- CH9 = gas: input *GAS* through one of four mixer lines with *Slow up* 0 / 0.6 / 1.2 / 2.0 s, selected by L3–L6 (GV4 = 0…3). EdgeTX's slow time is for the full −100…+100 travel, so 0…100 % gas takes half of it. Slow can't be a GVAR in EdgeTX, hence the levels.
- CH10 = brake: input *BRK*. Gas and brake are separate inputs so the slow-up only affects the gas and never holds back releasing the brake.
- CH11–CH13 are factors (100 % = no effect): 100 % − GV5·|ST|, 100 % − GV6·|ST|, 100 % − GV7·TH(gas only).
- CH9 × CH11 → steer cut, CH10 × CH12 → corner brake, CH2 = CH9 + CH10, CH1 = steering × CH13.
- Throttle cut still overrides CH2, so it covers everything.

**Starting points:** steer cut 20–30, corner brake 20–40, steer limit 15–25, soft launch 1. Change one value at a time and test at low speed first.

## Steering page (`SCRIPTS/TELEMETRY/steer.lua`)

Third telemetry page: adjust the steering end points, center and the steering expo for each SA position at the track, without the EdgeTX menus.

```
+--------------------------------+
|#STEERING#################14:32#|
|[  L  ]   [ CTR ]   [  R  ]     |  left end point, center, right end point
|   92%      +1.5       88%      |  (CH1 output limits)
|[EXP UP]  [EXP MD*] [EXP DN]    |  steering expo for SA up / middle / down
|    0        10        20       |  (* = current SA position)
|[#####|          ]       -92%   |  CH1 output live
|Wheel=side  ENT=edit            |
+--------------------------------+
```

- **Turn the steering wheel** to one side: that side's end point is selected (it stays selected when you let go). The rotary selects any value, including CTR and the three expo values.
- **ENTER** starts editing, the rotary changes the value (right = more travel / more expo), ENTER or EXIT ends editing.
- Hold the wheel at the side while turning the rotary until the wheels just reach the stop: no buzzing servo at full lock.
- End points and center are the normal CH1 limits (Model → Outputs). The expo values are the three lines of input *ST* (0–100 %, steps of 5). Both are stored in the model.
- The bar and the percentage show the real CH1 output, after end points and center.

## Feel (`SCRIPTS/MIXES/feel.lua` and `SCRIPTS/TELEMETRY/feelpg.lua`)

Makes the car react more softly to fast wheel and trigger movements, similar in idea to the *Feeling* setting of Futaba race radios. Futaba does not publish how *Feeling* works, so this is not a copy, just the same goal: a calmer car without giving up steering or throttle travel.

The mixer script is a first-order low-pass filter (PT1, like an RC element): every run the servo value moves a part of the way towards the wheel or trigger, quickly at first and then gently into the target. Level *n* is a time constant of *n* × 15 ms, so level 15 is 225 ms. **Both levels are OFF in the template.**

- **Steering:** smoothed in both directions.
- **Gas:** only smoothed while it rises. Lifting stays instant, and the brake is never smoothed.

```
+--------------------------------+
|#FEEL#####################14:32#|
|[    STEER    ] [     GAS     ] |  feel level 0-15 (OFF = 0), fill bar
|       5               3        |
|Steering soft: 75 ms            |  time constant of the selected value
|[=====|          ]  IN          |  live: real value (top) and
|[===  |          ]  OUT         |  smoothed value (bottom)
|Turn=select ENT=edit      T3=ST |  trim T3 = steering feel
+--------------------------------+
```

Fourth telemetry page (PAGE> from the steering page). The rotary selects STEER or GAS, **ENTER** starts and ends editing, the rotary changes the level, **EXIT** ends editing. The steering level is also on **trim T3** (one click = one level, the value pops up), so you can change it while driving. Start with steering 3–5 and gas 0–3 and change one value at a time.

**How it is safe:** the script does not drive the car. It only returns the difference between the smoothed and the real value, and a mixer line adds it to CH1 or CH2.

- If the script stops with an error, EdgeTX switches these mixer lines off.
- If the script hangs (Lua out of memory, or a tool like Race Setup or ExpressLRS is running), its third output *Alv* stops toggling. After 0.3 s, logical switch L7 or L8 turns on, L9 turns off, and the mixer lines are off as well.
- In both cases the car drives on unfiltered. Throttle cut on SD works as before, the filter can't change it.

**In the model:** CH14 = steering input *ST* (the filter reads it), CH1 line *Feel* = script output *dSt*, CH2 line *Feel* = script output *dTh*, both switched by L9. GV8 *Fel*: the flight mode 0 value is the steering level (also on T3 by special function *Adjust GV8, Src, T3*), the flight mode 1 value the gas level. Flight mode 1 is never active, it only stores the second value; the model gives it its own GV8 value, because EdgeTX links it to flight mode 0 by default.

## Installation

> **Tested with EdgeTX 2.12.6 only.** Other 2.12.x versions will probably work but have not been checked yet. If you try one, please [report it](#feedback-bugs-and-wishes).

1. Connect the MT12 via USB in storage mode.
2. Copy the folder `SCRIPTS` to the SD card (it merges with the existing `SCRIPTS` folder): `TELEMETRY/dash.lua`, `TELEMETRY/aids.lua`, `TELEMETRY/steer.lua`, `TELEMETRY/feelpg.lua`, `MIXES/feel.lua`, `TOOLS/RaceSetup.lua` and the folder `RACE/`.
3. Eject the radio and unplug it.
4. **SYS → Tools → Race Setup → New car** (see below).

**Manual way without the wizard:** copy `MODELS/racecar.yml` to `MODELS/` on the SD card and **rename it to a free slot**, e.g. `model09.yml` (black-and-white EdgeTX radios only load files named `model00.yml` … `model59.yml`). Make sure not to overwrite an existing model.

**Upgrading from the version without drive aids:** the model file changed (new inputs, mixes, logical switches L3–L6, GV4–GV7, special function for T5). Create the car as a new model rather than editing an existing car by hand.

## Race Setup wizard (`SCRIPTS/TOOLS/RaceSetup.lua`)

Gets a new car ready without any EdgeTX menu. Wheels up for phase 2!

**Phase 1, New car** (no car needed):

1. Suggests the name *CAR 01*, *CAR 02* … (editable, up to 10 characters) and the smallest receiver ID not used by another model.
2. **RF module:** *ELRS* or *4in1*, preselected from the model that is loaded (ENTER on the field switches it).
3. Copies `SCRIPTS/RACE/template.yml` to the first free model slot (for *4in1* with a Multi module instead of ELRS).
4. **Restart the radio** (black-and-white radios read the model list only at startup), select the new car and start Race Setup again.

**Phase 2, set up the car** (8 steps, starts by itself in a new car):

1. **ELRS settings:** choose the region, the wizard sets Packet Rate 500Hz, Switch Mode Wide, Telem Ratio 1:32, Max Power 100 mW (EU) or 250 mW (FCC) with dynamic power. The ELRS module stores them for this receiver ID.
2. **Receiver:** shows *LINK OK*, *NO LINK* or *WRONG RECEIVER ID*. With Model Match on, a receiver only connects to its own ID: leave the wizard, **SYS → Tools → ExpressLRS → Model Match** Off, wait for the link, On, then start Race Setup again. It continues at this step. (No binding needed when receivers use a binding phrase.)

With a **4in1 module** steps 1 and 2 are different:

1. **4in1 protocol:** FrSky X2 D16, FrSky X D16, FrSky X EU LBT, FrSky D8, Futaba SFHSS, Radiolink (surface), Corona V1 or Hitec Optima (the MT12 4in1 is a CC2500 module).
2. **Bind receiver:** put the receiver into bind mode, leave the wizard, **MDL → Setup → Internal RF → Bind**, then start Race Setup again. It shows *LINK OK* or *NO LINK* and continues at this step.
3. **Steering direction:** Yes/No, *No* reverses CH1.
4. **Steering center:** rotary moves the CH1 center.
5. **Steering end points:** hold the wheel to one side and turn the rotary until the wheels just reach the stop, then the other side.
6. **Throttle direction:** arm, a little throttle, Yes/No, *No* reverses CH2. Calibrate the ESC as its manual says if needed.
7. **Failsafe check:** a reminder how to test it.
8. **Track surface:** *None* (default), *Carpet*, *Asphalt* or *Offroad* set start values for the drive aids:

| Profile | LNCH | CUT | CBRK | SLIM |
|---|---|---|---|---|
| None | OFF | 0 | 0 | 0 |
| Carpet | OFF | 10 | 10 | 20 |
| Asphalt | 1 | 20 | 20 | 15 |
| Offroad | 2 | 30 | 40 | 10 |

The profiles are a table at the top of `SCRIPTS/RACE/setup2.lua`.

EXIT leaves the wizard at any step; it continues there next time. As long as the setup is not finished, the dashboard shows a blinking *SETUP>TOOLS* instead of the model name. GV9 (*Set*) holds the next step (0 = done). To clear the hint without the wizard, e.g. for a car you set up by hand, set GV9 to 0 under **MDL → Global Variables**. In a finished car, **Race Setup → Set up this car** runs phase 2 again, e.g. after changing the servo.

## Feedback, bugs and wishes

PitBox is young, and it gets better with every report from the track. Please tell us:

- **Something does not work?** [Report a bug](https://github.com/Silberkorn/mt12-pitbox/issues/new?template=bug_report.yml). Please add your EdgeTX version and, if you can, a screenshot (SC on the MT12).
- **An idea or a wish?** [Suggest a feature](https://github.com/Silberkorn/mt12-pitbox/issues/new?template=feature_request.yml).
- **Tried it with another EdgeTX version?** Let us know if it works, so we can add it to the tested list.

All issues: <https://github.com/Silberkorn/mt12-pitbox/issues>

## License

[MIT](LICENSE)

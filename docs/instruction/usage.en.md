# sim-front user guide

[中文](usage.zh.md) · [formatInput message interface](formatinput-interface.en.md) · [Documentation index](../README.md)

This guide goes from nothing to a working loop: build a scenario, run the simulation, watch and answer by hand in the monitoring panel, attach an external program, and export for Python. Complete details of every feature live in the [project README](../../README.md) and the technical documents (in Chinese); this page covers usage and steps only.

Current versions: node / project format 9, scene export 8, external protocol 5. Run all commands from the repository root.

The application's UI is in Chinese. Labels are quoted here as they appear on screen, with an English gloss the first time, e.g. 「运行」 (Run).

## 1. Parts and data flow

```
 simulation process (any one)                 panel middleware                external program
 editor 「运行」 (Run)   4 ticks/s ─┐
 Godot command-line runner  unthrottled ──┼─ sim port 5577 ─►  pysim.gateway  ◄─ external port 5578 ─ your program
 pysim connect              unthrottled ──┘                    web page 8765 (view and operate in a browser)

 pysim / pysim.rl in-process: no panel involved; for scripts and batch training
```

| Part | Role |
| --- | --- |
| Editor | The Godot application. Create projects, import a base map, place terrain / characters / items / cameras, write rules, export scenes, and run the simulation directly |
| Simulation kernel | Two implementations with byte-identical results: the Godot kernel (used by the editor and the command-line runner) and the Python kernel pysim (reads exported files) |
| Panel middleware | `pysim.gateway`. Simulation processes and external programs connect only to it, never to each other. Its web page shows status, lets a person answer requests, controls the session and records all traffic |
| External program | Your program. It decides for formatInput characters over a JSON-lines TCP protocol (sim-protocol v5) |

**Three ports**, all on `127.0.0.1` only:

| Port | Default | Who connects | Where to change it |
| --- | --- | --- | --- |
| Simulation port | 5577 | Simulation processes dial the panel | Editor settings 「运行 → 仿真端口」 (Run → Simulation port); panel `--sim-port` |
| External program port | 5578 | External programs connect to the panel | The 「外部程序」 (External program) card on the panel page, saved when changed; `--listen` for one run only |
| Web port | 8765 | Browser | Panel `--panel` |

**Three ways to control a character** (Controller in the character's Inspector):

| Controller | Who decides |
| --- | --- |
| directInput | A person clicking action buttons on the editor's 「运行」 tab |
| FormatInput(resp) | An external program, or a person choosing actions on the panel page |
| 行为树 (behaviour tree) | The kernel, automatically, following the tree |

## 2. Requirements

1. **Godot 4.7** (verified with 4.7.2 on macOS). On macOS the executable is `/Applications/Godot.app/Contents/MacOS/Godot`; substitute it for `godot` in the commands below.
2. **uv**, which manages Python 3.12 and dependencies. Sync once after installing:

   ```sh
   uv sync --project pysim --locked
   # for the PyTorch batch environment and training example
   uv sync --project pysim --extra torch --locked
   ```

3. **Tell the editor where uv is** (only needed if the editor should start the panel for you): run `which uv` in a terminal for the absolute path, then enter it or press 「选择…」 (Choose…) under the 「运行」 category of Project menu →「设置…」 (Settings…).

## 3. Start the editor, create a project and a map

```sh
godot --path . res://editor/application.tscn    # project manager (normal entry)
godot --path .                                   # development preview: a project with a sample base map
```

1. **Project:** on the project manager page pick a parent folder to create a project, or open an existing project folder.
2. **Map:** press ＋ at the end of the map tabs (or Mod+N) → choose a base image (PNG recommended) → measure a line in the calibration window and enter its real length and the cell size → preview the grid and confirm. A map has at most 10,000 cells.
3. **Save:** Mod+S saves the whole project. Mod is Command on macOS and Ctrl elsewhere.

## 4. Build a scenario

Right-click a category in the scene tree on the left to create objects, place them on the canvas, and edit properties in the Inspector on the right.

| Category | Object | Use |
| --- | --- | --- |
| staticEntity | terrain | Ground, floor, walls, doors. Walls and doors block movement and sight; rules can open doors |
| staticEntity | object | Items that can be picked up or destroyed, with optional custom properties |
| dynamicEntity | character | Characters: faction, facing, vision, action parameters, controller |
| dynamicEntity | camera | Cameras with looping detection frames that detect enemies entering and leaving |
| semantic | detection / area / jump | Fixed detection zone (enemies) / area (all characters) / jump link |
| rule | 规则 (rule) | "When … if … do": open a door, close a door, emit an outbound signal |
| signal | 对外信号 (outbound signal) | A channel of custom events for the external program; fields are ordered text key / value pairs |
| behavior | behaviorTree | A behaviour tree for characters to reference |

**Key character settings:**

| Setting | Meaning |
| --- | --- |
| 阵营 (faction) | Red / blue. Different factions are enemies |
| vision | Initial facing, vision range (cells), vision angle, close awareness; 「观测」 (observation) selects own observation only, initial map + own observation, or global |
| Priority | 1–10, unique within a scene. Actions due at the same instant resolve in ascending Priority |
| Action | Available actions and their durations: up, down, left, right, wait, pick, destroy, jump |
| Quota | Action opportunities per tick, 1–5 |
| Controller | directInput / FormatInput(resp) / 行为树. Choose a tree under 「行为树」 before selecting the behaviour-tree controller |

**Map interaction rule:** select the map root node and choose 「交互规则」 in the Inspector: none, pursuit with capture on collision (capture), or fps (every character has health and attack).

**To deliver custom events to the external program** (such as "goal reached" or "score"): create an 「对外信号」 under signal and declare its fields, then create a rule that performs 「发送信号」 (emit signal) at the right moment (entering an area, picking up an item, every N ticks, …). The external program receives it among the world events. The simulation itself computes no rewards and no winners.

**Minimum for attaching an external program:** one character whose Controller is FormatInput(resp).

### 4.1 Analyse: path analysis

The top bar offers **2D / Script / Analyse**. Analyse keeps the same canvas and makes the map read-only: the scene tree, Inspector / Node pages, editing tools, undo/redo, node creation/deletion and terrain painting are unavailable through menus, keys and buttons. Return to 2D or Script to edit. Pan, zoom, fit, coordinates and analysis endpoint/route tools remain available. The Analyse grid toggle changes only the temporary view. The left dock shows 时间链 (time chain), and the right dock shows only 分析 (analysis). Leaving restores both previous tabs while retaining the canvas, camera, selection and bottom dock.

1. Choose an intruder (the unique red character is selected automatically), then use 选起点 / 选终点 to pick the start and goal. The start defaults to the character position. Blocked or out-of-grid points and identical endpoints are rejected. Esc cancels a gesture.
2. Click ＋ 规则. Choose a node type, a registered rule and target, and enter PD in 0–1 (default 0.5). Terrain supports passage/destruction, areas and hostile detection zones support entry/per-cell passage, and objects support destruction. **Characters support vision entry; cameras support detection-frame entry.** Node-specific rules override the same class rule. Deleted targets remain invalid; friendly sources and the intruder itself are ignored with reasons in the rule row and result details.
3. Enter **风险代价 (risk cost)** and an integer response time. Risk cost defaults to 10 and accepts decimals greater than zero and no greater than 100000. It expresses ticks per unit of risk −ln(1−PD). Live examples show the equivalent time: at the default, PD 0.4 ≈ 5.11 ticks, PD 0.64 ≈ 10.22 ticks, and PD 0.87 ≈ 20.4 ticks. Leave **时间上限** empty for twice the static fastest duration; its numeric value appears after preparation. A manual limit must be an integer in 1–100000 ticks. **搜索强度** offers low / medium / high (低 / 中 / 高), defaulting to medium. Each map retains its own settings and saves them with the project. Invalid input restores the previous value. Pending PD and parameter text is committed to the original map before switching. Unapplied Script drafts block analysis; apply or discard them first. Analysis never applies drafts itself.
4. Click 开始分析. With effective dynamic rules, status shows preplay, search, review number, correction round and progress. Analysis inputs and canvas analysis tools are locked while running; 取消 remains available. Cancellation keeps inputs and clears results. Map edits in 2D / Script (including undo/redo), external reloads, map switches, project close and simulation start cancel the task with a reason. Switching to 2D or Script lets the task continue; return to see progress or results.
5. The table shows ticks, steps, destructions, total PD, PI and CDP; identical action paths share labels. Completion status reports how many successful objectives yielded how many distinct routes and names coincident objectives, for example four objectives yielding two routes with compromise, stealthiest and weakest identical. Custom routes are separate from these four objectives. All seven columns fit the default dock width. Labels use 折 / 快 / 隐 / 脆 / 自; 折 means 折中 (compromise). Ticks and steps in 0–99999 have a display error of at most 0.5, with 1000–99999 rounded to integers. Tooltips retain full names and values. Event details show source, rule, time, probability, remaining time and timeliness. Dynamic results also show native review status, agreement with preplay, the selected review's correction round, and rejected-candidate failures with step, tick and object names.
6. Select a row to draw the cyan path, red destruction crosses, orange PD rings, purple CDP ring and S/G markers. Dynamic vision/detection events have labels. **Blue pause rings mark waits, with total waiting ticks at that cell.** Changes to PD, risk cost or response time reuse preplay when the map, intruder and time range remain applicable; status reports cache reuse.
7. Use 路线 to add, drag or right-click/remove waypoints, or use the list and 从角色路线载入. Loading copies coordinates without changing the character route or waits. Esc cancels dragging; right-click does not remove a point during a drag. Main analysis excludes user waypoints. The custom route is computed separately, with static fastest segments and no inserted waits, then reviewed in the native kernel for dynamic scenes. A custom failure keeps all automatic results and appears in its own error row. Empty routes have no custom label; without a goal, waypoints are stored first. Script drafts reject every route change as a whole.

The canvas shows read-only guidance in Analyse, or the active analysis tool’s own instructions. After editing a map with previous successful results, the whole result table is grey and its header says 已过期 (stale). Values and events remain inspectable; breakpoints are disabled until reanalysis restores the normal table. A map with no previous result instead says 请开始分析 (start analysis).

**Time chain and breakpoints:** Selecting a successful result displays route labels, total ticks, PD / PI / CDP and review status on the left. Key moments include the start, PD events (source, rule, probability, timeliness and CDP), destruction, consecutive waits merged into one entry, preplay deviations and the goal. 显示每一步 (show every step) adds each completed action. Failed candidates remain in result details. Running analysis, stale results and missing successful selections show explanations and disable breakpoints.

Click an entry, use 上一个 / 下一个 (previous/next), or drag the tick slider to set a breakpoint. The slider supports 1/60 tick resolution between key moments. Characters remain at their previous cell until an action completes; movement is not interpolated. Bright cyan marks the completed route, a muted color marks the remaining route, and a pale yellow ring marks the intruder. Dynamic routes display guard positions and vision, current camera frames, destruction and door states recorded by that route’s **actual native review**, including after preplay deviations. Static playback projects only the intruder, route and destruction; it does not simulate guards or cameras. Breakpoints change no model data, undo history, dirty state or analysis input. Traces and breakpoints stay in memory, are never saved, and have no automatic playback.

Without effective dynamic rules, the original static A* analysis is used: no preplay or native review, time limit and intensity are unused, and other characters, camera scans and rule-driven doors are not simulated. With dynamic rules, low proposes a static fastest route and distinct exposure-weighted routes from preplay, then searches movement and waiting inside their corridor. Each objective receives one native review and no repairs. Medium keeps its original full-map candidate and repair pipeline within the scale cap; oversized maps use a wide corridor and progressively narrow it. Radius and route count are reduced before falling back to wait insertion when even the narrowest domain exceeds 30 million states across time. High includes medium’s full-map or wide-corridor candidates, retains more breach histories, and proposes continuations using the complete observed coverage of detection or deviation sources, with at most five cumulative repair rounds. Only the actual distinct continuations are reviewed; there is no promised minimum count. High mainly improves the fastest and compromise objectives: accepting detection can buy a faster route that still escapes capture. Improvement is not guaranteed on every map. **Dynamic metrics come from native kernel review; heuristic search does not guarantee an optimum.** Guard reactions, breach visibility, rule-driven doors, blocking and capture affect review. Blocked, captured or over-limit candidates cannot become results. Result details explain corridor narrowing or fallback. High uses the same medium wide corridor above the scale cap and may reduce retained width. If even the narrowest corridor exceeds the cap, high falls back to the same wait-insertion candidates as medium and explains the fallback; only native-reviewed successes are reported. High takes roughly 5–9 times as long as medium, and some maps take longer: for example, about 1 minute on a 40×30 map and 7–10 minutes on a 100×100 map. Analysis can be cancelled at any time.

Compromise always compares `ticks + risk_cost × (−ln(1−PD))`, breaking ties by fewer ticks. Smaller risk costs favor speed; larger values favor lower risk. The other three objectives and PD / PI / CDP calculations are unchanged. The default preserves the previous 1.0 / 0.1 weighting results. PD and PI combine independent events. Dynamic rules count entry from outside, not continued presence; a covered start may count at time zero. An event is timely only when response time is strictly less than its remaining time to the goal. CDP is the last timely event, or —. Blocking objects must be destroyable and have destruction rules; dynamic detection rules grant no destruction permission. A camera may still be a prerequisite target on a breachable cell. Static search completes a breach and immediately enters, excluding leaving first and returning later. Dynamic candidates retain destruction history and can wait or revisit.

Use **Mod+S to save the project**, including each map’s intruder, endpoints, waypoints, risk cost, response time, time limit, intensity and PD rules. Changed inputs mark the map unsaved and trigger the usual save prompt on close or quit. Restoring saved values clears that part of the dirty state. Settings do not enter undo history, scene node files or exports. Results, preplay cache and current selection remain in memory and clear on close or reload.

重新读取 (Re-read) discards unsaved settings and restores disk values. Clean external reloads also restore disk settings; unsaved settings instead cause a conflict report without automatic reload. The project format is v10; v9 projects are rejected without migration. V10 projects without analysis settings open with clean defaults: no warning, dirty flag or disk write until an explicit save. Structurally invalid settings fall back to defaults for that map, with a map/field warning in Validation. Deleted targets and out-of-grid coordinates are reported at analysis time; stale rule targets remain visible. Failed saves retain the old manifest and unsaved inputs. Map edits mark old results stale and hide derived path/metric overlays while retaining S/G and waypoints.

## 5. Five ways to run

| Way | How to start | Speed | Through the panel | Good for |
| --- | --- | --- | --- | --- |
| Editor, local | Press 「运行」 on a scene with no formatInput character | 4 ticks/s | No | Playing directInput characters by hand, watching behaviour trees |
| Editor + panel | Press 「运行」 on a scene with a formatInput character | 4 ticks/s | Yes | Answering by hand while watching, or watching an external program in control |
| Godot command-line runner | `run_sim.gd`, see section 7 C | Unthrottled | Yes | Running a map of a saved project without a window |
| pysim simulation process | `python -m pysim connect`, or start it from the panel page | Unthrottled | Yes | Running an exported file without Godot; training and testing external programs |
| pysim in-process | `Session` or `pysim.rl` in Python | Unthrottled | No | Script analysis, batch training |

While the editor runs: 「运行 / 暂停 / 结束」 (Run / Pause / End) at the top right, and a 「运行」 tab on the right. Time is frozen while waiting for input and otherwise advances 4 ticks per second. Running never changes the scene, the undo history or files on disk.

Speed reference (this idle Apple M5, the 12×8 key-and-door scene, one decision round trip through the panel with a standard-library JSON client): about 3,600 decisions per second with pysim (2026-11-12) and about 1,900 with the Godot command-line runner (2026-11-13, median of three trials). Larger scenes and slower clients reduce throughput; see the [method and full results](../python_sim.md#传输性能记录2026-11-12).

## 6. Monitoring panel

### 6.1 Starting it

Any one of three ways:

1. **Started by the editor automatically:** press 「运行」 on a map with a formatInput character; if no panel is running the editor starts one with the uv from its settings and opens the browser once.
2. **Started from the editor by hand:** the 「监控面板」 (Monitoring panel) button at the top right, or the Run menu item of the same name. Run →「停止监控面板」 (Stop monitoring panel) stops it; so do closing the project and quitting the editor.
3. **Started from the command line:**

   ```sh
   uv run --project pysim python -m pysim.gateway [--sim-port 5577] [--listen 5578] [--panel 8765] \
       [--mode manual|external] [--record FILE] [--config FILE]
   ```

| Option | Meaning |
| --- | --- |
| `--sim-port` | Simulation port, default 5577 |
| `--listen` | External program port for this run only. Without it the panel uses its saved setting, or 5578 if none was saved |
| `--panel` | Web port, default 8765 |
| `--mode` | Mode at start: `manual` (manual input, the default) or `external` (external program) |
| `--record` | Append all traffic to a JSONL file as it happens |
| `--config` | Panel settings file, default `~/.config/sim-front/gateway.json` |

On success the terminal prints one ready line; open `http://127.0.0.1:8765/` in a browser (the editor opens it for you when it starts the panel). The panel serves one simulation process and one external program at a time.

### 6.2 The page

- **Status cards:** simulation (scene name, simulation port), session (episode, tick, world_state, characters awaiting a reply), external program (connected or not, port setting), and the mode switch.
- **Session controls:** 「开始」 (Start, with the 「附带世界状态」 "include world state" option), 「结束」 (End), 「重置」 (Reset), 「关闭」 (Close), enabled according to the session state.
- **Manual input:** when a request is pending, lists each character's actions and the reason for any that are unavailable; choose and press 「提交动作」 (Submit actions).
- **Start a pysim simulation process:** choose an exported file; the panel validates it, starts pysim and attaches it, no Godot needed.
- **Data views:** message timeline (origin, forwarding status, type, summary; click a row for the full JSON), character observations and actions, world events, signals (one table per channel).
- **Records:** 「保存当前记录」 (Save current record) downloads a JSONL file; 「打开记录」 (Open record) browses an earlier record offline, and 「返回实时」 (Back to live) returns.

### 6.3 Two modes

| | 人工输入 (manual input, default) | 外部程序 (external program) |
| --- | --- | --- |
| Requests from the kernel | Recorded only; a manual form is generated | Forwarded to the external program |
| Messages from the external program | Recorded only, marked 「未转发」 (not forwarded) | Passed to the kernel unchanged |
| Who answers requests | A person on the web page | The external program |
| Control buttons | Available | Available |

The mode can be switched on the page at any time. After switching to external program mode, only kernel messages that arrive **afterwards** are forwarded automatically.

### 6.4 Manual forwarding and preflight notes

- **Manual forwarding:** in external program mode, select a kernel message of the current simulation link in the timeline and press 「转发给外部程序」 (Forward to external program) in the detail pane to resend it unchanged. The request awaiting a reply is marked 「当前待回复」 (currently pending) and earlier ones 「已过期」 (expired). Forwarding an expired request asks for confirmation, because the external program's reply will only ever apply to the currently pending one.
- **Preflight notes:** a message from the external program that is certain to be rejected by the kernel is marked 「预计被拒」 (expected rejection) with the reason. It is forwarded as usual and the kernel decides.

### 6.5 External program port

Enter a port on the 「外部程序」 card and press 「应用端口」 (Apply port). It can only be changed while no external program is connected; the change takes effect at once, is saved and is used on the next start. If the port is taken, the old port stays and the reason is shown.

## 7. Common workflows

### A. Test a formatInput scene by hand in the editor

1. Open a map with a formatInput character and press 「运行」.
2. The editor starts the panel and opens the browser; the 「运行」 tab shows 「已接入面板 · 等待开始」 (attached to the panel · waiting for start).
3. Press 「开始」 on the panel. The pending request and the manual form appear.
4. Choose actions and press 「提交动作」. The editor advances at 4 ticks per second to the next decision point and asks again.
5. Finish with 「结束」 on the panel or 「结束」 in the editor.

### B. Let an external program control a run in the editor (watch it live)

1. Press 「运行」 in the editor and wait for the panel to show 「已接入 · 等待开始」. Do not press 「开始」.
2. Switch the panel mode to 「外部程序」.
3. Start the external program and connect to 5578. It receives hello and sends start itself. The repository example:

   ```sh
   python3 tools/sim_client_example.py --editor --port 5578 --steps 10
   ```

4. When the external program sends end or close, the editor ends this run. To run again, go back to the editor and press 「运行」.

If the scene also has directInput characters, their actions must be clicked on the editor's 「运行」 tab when their turn comes; time continues only once both sides have submitted.

### C. Run fast without a window (training and batch tests)

Use three terminals. Start the panel first; the simulation process and the external program may connect in either order.

```sh
# Terminal 1: the panel, in external program mode
uv run --project pysim python -m pysim.gateway --mode external

# Terminal 2: a simulation process, either one
uv run --project pysim python -m pysim connect /absolute/path/scene.simscene.json
godot --headless --no-header --path . -s res://tools/run_sim.gd -- /absolute/path/project <map uid or unique name>

# Terminal 3: the external program
python3 tools/sim_client_example.py --port 5578 --steps 10 --seed 0
```

- pysim reads an **exported file** (section 8); the Godot command-line runner reads a **saved project** on disk. Their output is byte-identical, and pysim is much faster.
- Within one connection the external program can play many episodes with reset. After close the simulation process exits while the panel keeps running and can accept the next simulation process.
- A simulation process prints one ready line once it is attached. If attaching fails (no panel, or the panel already has a simulation), it states the reason and exits with a non-zero code.

### D. Start by hand, then hand over to an external program

1. In manual input mode press 「开始」; answer a few steps by hand if you like.
2. Switch the mode to 「外部程序」 and start the external program. It receives hello; the start it sends is absorbed by the panel and has no effect.
3. In the timeline select the request marked 「当前待回复」 and press 「转发给外部程序」.
4. Once the external program replies with actions the kernel advances, and later requests are forwarded automatically.

### E. Run directly in Python, without the panel

```sh
uv run --project pysim python -m pysim check /absolute/path/scene.simscene.json          # validate and summarise the scene
uv run --project pysim python -m pysim run   /absolute/path/scene.simscene.json --steps 10 --seed 0   # one episode of random actions
```

```python
from pysim import Session, load_scene

session = Session(load_scene("scene.simscene.json"))
request = session.start(world_state=True)[0]
while request["type"] == "request" and request["time"] < 600:
    request = session.actions({agent["character"]: "wait" for agent in request["agents"]})[0]
session.close()
```

The messages are exactly those received through the panel. For the batch environment, tensor encoding and the training example see [Python 仿真](../python_sim.md#pytorch-适配与批量环境).

### F. Key-and-door example scene

The 12×8 map has two rooms. The character picks up the key at (2,1), which opens the door at (6,4), then reaches (10,1) to emit the 「到达目标」 (Goal reached) signal. The character uses FormatInput(resp) and initial-map-plus-own observation (`map`).

Run these commands from the repository root. The generator prints the project directory, map uid and export path.

```sh
godot --headless --no-header --path . -s res://tests/pysim_parity/key_door_example.gd -- "$PWD/.godot/examples/key-door"
godot --path . res://editor/application.tscn
```

On the project manager page open the absolute path of `.godot/examples/key-door` and select the 「钥匙开门」 map. Its uid is `ca800000-0000-4000-8000-000000000002`. The committed [key_door.simscene.json](../../pysim/examples/key_door.simscene.json) export can be loaded directly by pysim.

**Run by hand using workflow A.** Press 「运行」, press 「开始」 on the panel, then submit right, up×5, pick, down×3, right×8, up×3, for 21 decisions. Picking up the key emits action, rule and open events in that order. At tick 21 the world events contain one 「到达目标」 signal with the field `目标=目标点`. Press 「结束」 on the panel to finish.

**Attach an external program using workflow B.** Start a fresh run in the editor, switch the panel to 「外部程序」, and launch the repository example client.

```sh
python3 tools/sim_client_example.py --editor --port 5578 --steps 60
```

This client demonstrates external control with random actions. A program solving the task should identify the 「到达目标」 channel's signal in `world.events`, send end and wait for ended. The shortest solution takes 21 decisions. The external program sets its own 60-tick episode limit.

## 8. Export and command-line tools

| Goal | How |
| --- | --- |
| Export the current map from the editor | Scene → Export Scene, or Mod+E, producing a `.simscene.json`. Unsaved changes are included |
| List the maps of a project on disk | `godot --headless --no-header --path . -s res://tools/export_scene.gd -- /absolute/path/project` |
| Export one map of a project on disk | The same, followed by `<map uid or unique name> /absolute/path/output.simscene.json` |
| Validate an exported file | `uv run --project pysim python -m pysim check FILE` |
| Schema of the export format | `godot --headless --no-header --path . -s res://tools/dump_schema.gd > schema.json` |
| Run all automated verification | `./tools/verify.sh`; add `--native` when the UI is involved |

The exported file is the official format for outside readers: it holds every simulated property and the stable ids, and omits the base map and display state. The project folder and the output path must be absolute.

## 9. Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| Pressing 「运行」 reports 「无法运行：监控面板没有启动…」 and Output mentions 「未设置 uv 路径」 | The scene has a formatInput character and needs the panel, but the editor does not know where uv is. Choose uv under the 「运行」 category of the settings, or start the panel from the command line first and then press 「运行」 |
| 「无法运行：面板已有仿真接入。」 | The panel serves one simulation process at a time. Press 「关闭」 on the panel, or stop the simulation process that is attached |
| 「监控面板启动失败：无法监听 127.0.0.1:8765（面板端口）」 | The port is taken, most likely by a panel process left over from before. Find it with `pgrep -fl pysim.gateway` and stop it |
| The panel fails to start because the external program port is taken | Stop the program using the port; or start with `--listen ANOTHER_PORT`, then change it back on the web page and save |
| The external program receives hello and then no request | The panel is in manual input mode: switch to 「外部程序」. Or the session has already started: forward the current request by hand as in workflow D |
| The external program gets busy and is disconnected right after connecting | Another external program is already connected to the panel |
| Scripts that used to connect straight to 5577 stopped working | Simulation processes no longer listen on any port. Connect the external program to the panel's external program port (5578 by default); the message format is unchanged |
| 「无法运行：…请先停止监控面板，再按新的仿真端口…运行」 | The simulation port was changed while the panel started by the editor is still on the old port. Run →「停止监控面板」, then run again |
| Running in the editor is slow | The editor is fixed at 4 ticks per second, for watching. Use workflow C or E for training and batch tests |
| Expected command-line throughput through the panel | On this idle machine, the small examples reach about 3,500–3,600 decisions/s with pysim and 1,900–2,000 with Godot. This benchmark includes JSON round trips and no policy network; larger scenes and client computation reduce throughput |
| pysim reports `UPDATE_REQUIRED` | The exported file's version does not match the current pysim. Export again with the current editor |
| close was sent but no ended arrived | The external program closed or half-closed the connection too early. Keep the connection open after sending and read until EOF |
| The panel is still there after the editor crashed | Stop the leftover `pysim.gateway` process by hand |
| The `--record` file keeps growing | It records all traffic and is never trimmed. Leave it off for long training runs |

## 10. Further reading

| Document | Content |
| --- | --- |
| [formatInput message interface](formatinput-interface.en.md) | Every message, field and timing rule needed to write an external program |
| [Project README](../../README.md) | Complete description of every editor feature (Chinese) |
| [仿真外部协议 v5](../sim_protocol.md) | The formal protocol contract (Chinese) |
| [场景格式](../scene_format.md) | Node properties, action rules, vision algorithm, export format (Chinese) |
| [地图交互规则](../interaction_rules.md) | Resolution details of capture and fps (Chinese) |
| [行为树](../behavior_tree.md) | Behaviour-tree nodes, templates and execution rules (Chinese) |
| [Python 仿真](../python_sim.md) | pysim, the panel middleware, record files, the pysim.rl batch environment (Chinese) |

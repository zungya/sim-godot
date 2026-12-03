# sim-front user guide

[中文](usage.zh.md) · [formatInput message interface](formatinput-interface.en.md) · [Documentation index](../README.md)

This guide is for people who use the editor and for authors of external programs. It goes from nothing to a working loop: create a project, build a scenario, analyse routes, run the simulation, watch and answer by hand in the monitoring panel, attach an external program, and export for Python. The technical documents (in Chinese) hold the precise definition of every field and message.

Run all commands from the repository root. Current format versions: node files 9, project manifest 10, scene export 8, external protocol 5.

This guide quotes the English editor interface. Registered names stay English in both editor languages; explanatory text follows the selected language. The monitoring web page has its own English / 简体中文 selector and follows the same data boundary. User-supplied names and example data keep their original spelling.

## Interface language

The editor starts in English even on a Chinese OS. Open Project → Settings... (Mod+,), or Settings on the project manager page, then Interface → Language. Choose English or 简体中文. The setting saves immediately; Restart now applies it through the normal Save / Discard / Cancel decision. Cancel leaves the editor running with its previous language. Labels supplied by registries, modes, the panel names listed in the [fixed English vocabulary](../i18n.md#固定术语的完整名单), actions, units and protocol data stay English in both languages. Names and signal values you enter are never translated. The monitoring web page has an independent Language selector, described in section 6.

This guide uses English editor labels. For example, Start analysis, Set start, Set goal, Clear, Low / Medium / High, Balanced / Fastest / Stealthiest / Weakest are localized explanatory controls; Inspector property labels and PD rule names stay English. The play icon is referred to by its Run / Resume tooltip. The dock titles Simulation, Analysis and Timeline are localized in the Chinese interface, as is the Timeline panel heading. Settings categories are Run and Interface; the Run fields are Simulation port and uv path.

## 1. Parts and data flow

```
 simulation process (any one)                 panel middleware                external program
 editor “Run / Resume”   4 ticks/s ─┐
 Godot command-line runner  unthrottled ──┼─ sim port 5577 ─►  pysim.gateway  ◄─ external port 5578 ─ your program
 pysim connect              unthrottled ──┘                    web page 8765 (view and operate in a browser)

 pysim / pysim.rl in-process: no panel involved; for scripts and batch training
```

| Part | Role |
| --- | --- |
| Editor | The Godot application. Create projects, import a base map, place terrain, characters, items and cameras, write rules, analyse routes, export scenes, and run the simulation directly |
| Simulation kernel | Two implementations with identical results: the Godot kernel (used by the editor and the command-line runner) and the Python kernel pysim (reads exported files) |
| Panel middleware | `pysim.gateway`. Simulation processes and external programs connect only to it, never to each other. Its web page shows status, lets a person answer requests, controls the session and records all traffic |
| External program | Your program. It decides for formatInput characters over a JSON-lines protocol on TCP (sim-protocol v5) |

**Three ports**, all on `127.0.0.1` only:

| Port | Default | Who connects | Where to change it |
| --- | --- | --- | --- |
| Simulation port | 5577 | Simulation processes dial the panel | Editor settings “Run → Simulation port”; panel `--sim-port` |
| External program port | 5578 | External programs connect to the panel | The “External program” card on the panel page, saved when changed; `--listen` for one run only |
| Web port | 8765 | Browser | Panel `--panel` |

**Three ways to control a character**, chosen under Controller in the character's Inspector:

| Controller | Who decides |
| --- | --- |
| directInput | A person clicking action buttons on the editor's “Simulation” tab |
| FormatInput(resp) | An external program, or a person choosing actions on the panel page |
| behaviorTree | The kernel, automatically, following the tree |

## 2. Requirements

1. **Godot 4.7** (verified with 4.7.2 on macOS). On macOS the executable is `/Applications/Godot.app/Contents/MacOS/Godot`; substitute it for `godot` in the commands below.
2. **uv**, which manages Python 3.12 and dependencies. Sync once after installing:

   ```sh
   uv sync --project pysim --locked
   # for the PyTorch batch environment and training example
   uv sync --project pysim --extra torch --locked
   ```

3. **Tell the editor where uv is:** only needed if the editor should start the monitoring panel for you. Run `which uv` in a terminal for the absolute path, then enter it in the settings as described in 2.1.

### 2.1 Editor settings

Open the settings window from Project → Settings..., with Mod+, or with Settings on the project manager page; it works without an open project. Categories are on the left, the settings of the chosen category on the right.

- Run settings take effect and are saved as soon as you press Enter, leave the field, close the window or choose a file. There is no OK button.
- Invalid input is rejected and the old value restored, with the reason shown under the setting.
- Settings live only in `user://settings.cfg` on this machine and never go into projects, scenes or exports. Invalid or unknown entries in the file are reported in Output and replaced by defaults.

The Run category, which Run → Run Settings... opens directly, has two settings:

| Setting | Description |
| --- | --- |
| Simulation port | The port of the local monitoring panel that the editor attaches to when you press “Run / Resume” on a map with a formatInput character; the editor also hands it to a panel it starts. An integer in 1–65535, default `5577`. Cannot be changed while running |
| uv path | Absolute path of the uv used to start the monitoring panel; type it or press Choose..., e.g. `/opt/homebrew/bin/uv`. Before saving, the editor runs `<path> --version` and rejects a missing, non-executable or non-uv file. The editor never searches for uv itself: Godot started from Finder does not get the terminal's PATH. A change applies the next time the panel starts |

## 3. Start the editor, create a project and a map

```sh
godot --path .                                                  # project manager
godot --path . res://tests/scenes/workspace_preview.tscn        # development preview: a project with a sample base map
```

Opening project.godot in the Godot editor and pressing F5 also starts at the project manager.

### 3.1 Projects

- **Create or open:** on the project manager page pick a parent folder to create a project, or open an existing project folder. A folder without `project.sim.json` is an empty project.
- **Save:** Save project at the top, the save menu or Mod+S saves the whole project (Mod is Command on macOS and Ctrl elsewhere). The next open restores every map, node, base map, visibility setting and the current map.
- **What a project folder holds:** `project.sim.json` is the manifest; each node is stored as `scenes/<uid>/<revision>/<id>.simnode.json`; base images are copied into `assets/` when a map is created, named by the SHA-256 of their content, and the original image is never modified.
- **How saving works:** only changed nodes get new files, and the manifest is replaced in one step at the end. If saving fails, the old version stays on disk and your unsaved changes remain in the editor. Old version files and unused base images are not cleaned up automatically for now.
- **Closing:** going back to the project list, closing the window or quitting with unsaved changes asks whether to save, discard or cancel; if saving fails, the editor does not close.
- **Files changed on disk by something else:** a project without unsaved changes is reloaded automatically; one with unsaved changes keeps your content and reports an EXTERNAL_CHANGE conflict.
- **Old projects:** during development the formats are not backward compatible. Projects of an older version are rejected and must be rebuilt.

### 3.2 Maps

Press + beside the map tabs, the create button on an empty canvas, or Mod+N to create a map:

Choose one of the two options in **New Map**.

- **Use a black basemap:** enter Columns, Rows and Cell size / m, then press Create. Columns and rows are integers from 1 to 10000; the total is at most 10000 cells. The cell size is finite and greater than zero (the existing project numeric limit is 1e15, including columns × cell size). This creates a black image and calibrated grid directly, without the calibration window.
- **Import basemap...:** follows the image workflow below.

1. **Choose a base image:** PNG is recommended. The editor recognises PNG, JPEG, WebP and BMP by content; on macOS it can also decode AVIF / HEIF through the system.
2. **Calibrate:** in the calibration window, measure a line on the image and enter its real length and the cell size (metres).
3. **Confirm:** preview the grid and drag the image into alignment if needed. A map has at most 10,000 cells. Confirming imports a copy of the image and creates the map; cancelling creates nothing.

Map tabs have equal widths (200 px, shrinking together to 96 px before scrolling). Long names use an ellipsis; hover to see the full name, grid dimensions and cell size. The active map has an information button; other unsaved maps show a dot in the same fixed slot. The separate + button stays visible even when tabs overflow. Editing, saving and switching between visible maps leave the tab positions unchanged.

Black PNGs use 32 pixels per cell, proportionally reduced to an integer pixel size when the longest edge would exceed 16384 px. Calibration uses the full upper edge; the image is imported into assets/ by its content hash and the temporary source is deleted. It can be saved, reopened and resized like any imported map.

Each map remembers its own view, selection and coordinate display. Right-click in the scene tree to delete a map, change the grid rows and columns, or create objects under a category (section 4).

- **Changing grid rows and columns:** keeps the calibration and cell size. Shrinking removes, in one undoable step, the cells of terrain, detection zones, areas and every camera detection frame that fall outside. If a character, item or camera position, or a jump endpoint, would fall outside, the whole shrink is rejected and the field is named.
- **Deleting a map:** asks for confirmation. Base images and old version files stay on disk.

## 4. Build a scenario

Right-click a category in the scene tree on the left to create objects, place them on the canvas, and edit properties in the Inspector on the right.

| Category | Object | Use |
| --- | --- | --- |
| staticEntity | terrain | Ground, floor, walls, doors. Walls and doors block movement and sight; rules can open doors |
| staticEntity | object | Items that can be picked up or destroyed, with optional custom properties |
| dynamicEntity | character | Characters: faction, facing, vision, action parameters, controller |
| dynamicEntity | camera | Cameras with looping detection frames that detect enemies entering and leaving |
| semantic | detection / area / jump | Fixed detection zone (enemies) / area (all characters) / jump link |
| Rule | rule | "When … if … do": open a door, close a door, emit an outbound signal |
| Signal | signalFormatOut | A channel of custom events for the external program; fields are ordered text key / value pairs |
| Behavior | behaviorTree | A behaviour tree for characters to reference |

The eye in front of each scene-tree node toggles local visibility, which only affects the canvas. Hiding a parent does not change its children's own toggles.

**To attach an external program, the scene needs at least one** character whose Controller is FormatInput(resp).

### 4.1 Terrain

With a terrain selected, the Terrain kind library appears at the bottom, and the toolbar offers paint, line, filled rectangle, rectangle outline, erase and rectangle erase.

- **Editing cells:** dragging only previews; releasing commits one step, and Esc cancels. Cells can be edited before a kind is loaded. The canvas hint bar shows the number of selected cells.
- **Kinds:** four presets, ground_preset, floor_preset, wall_preset and entrance_preset. Loading or switching a kind writes that preset's properties; undo brings earlier edits back. Unloading only clears the kind, keeping the cells and current properties. Kind-specific properties cannot be edited while no kind is loaded.
- **Inspector:** name, cells, visibility, opacity, RGB, 32-bit Layer / Mask, the destroy switch and the Quota cost.
- **At run time:** rules can open and close doors, and destroying terrain triggers events.

**Occupancy rule:** when two loaded terrains both have IndependentOccupy checked and share a Layer bit on the same cell, the whole operation is rejected and the occupant is named.

- All four presets check IndependentOccupy by default; if either side leaves it unchecked or has Layer 0, there is no occupancy;
- visibility, opacity and Mask do not affect the check;
- adding cells, loading a kind, changing Layer and applying text all follow this rule.

### 4.2 Characters

**Placing and moving:** choose character from the dynamicEntity right-click menu, then click a cell to create it.

- A character can share a cell with items, cameras and ground; walls, closed doors and other characters reject placement and name the occupant.
- With the select tool, click the figure icon to select a character; with the move tool, click or drag to the target cell to commit one undoable move.
- Esc, switching node or map, or entering Script cancels a creation that is still waiting for a click.
- The icon shows the character's own color, opacity and initial facing (a triangle with a dark outline). Hiding the character or its parent hides the icon and prevents moving it.

**Faction:** characters default to red, cameras and detection zones to blue, and the Inspector can set any of them to red or blue. Different factions are enemies; faction is independent of display color.

**Vision (vision group):** initial facing, vision range (1–30 cells), vision angle (1–360°) and close awareness (0–5 rings).

- A selected, visible character shows its vision on the canvas, translucent in its own color, regardless of the character's opacity.
- Only loaded, occupying terrain on the same Layer blocks sight. A wall cell itself is visible, the cells behind it are not, and sight cannot pass through the gap where two walls meet diagonally. Close awareness obeys the same blocking.
- The highlight cannot be edited or clicked, and updates after moving the character, changing parameters, terrain or grid, and after undo or redo. The full rules are in [视野计算 (vision)](../scene_format.md#视野计算).

**Observation level (“Observation” in the vision group):** decides what a formatInput character and a behaviour tree can see; both follow the same rules. The value in code font is the one used in exported files and the protocol.

| Level | Sees |
| --- | --- |
| Local (own observation only, default; `local`) | Only what is in its own vision at each moment |
| Map (initial map + own observation; `map`) | Its own vision, plus the map at the start (without any other characters) |
| Global (god's-eye view; `global`) | Additionally every other character on the map, the remaining items and cameras, and terrain changes |

What each level contains exactly is in [仿真外部协议 (external protocol)](../sim_protocol.md).

**Action settings:**

| Setting | Description |
| --- | --- |
| Priority (controller group) | 1–10, unique within a scene; lower numbers act first. A new character takes the lowest free value, and a scene holds at most 10 characters. The drop-down shows who uses each number; choosing a number already in use swaps the two characters' Priority, and one undo restores both. A duplicate written in text is rejected, not swapped |
| Action | Shown in the fixed order up, down, left, right, wait, pick, destroy, jump. The first five are present by default at 1 quota each; directions can be removed and pick, destroy, jump added, but wait cannot be removed. Costs are integers 1–100; destroy shows “Set by target” (set by the target) and jump shows “Set by jump” (set by the jump) |
| Quota | Action opportunities per tick, 1–5 |
| Controller | directInput, FormatInput(resp) or behaviorTree. Choose a tree under “Behavior tree” before selecting the behaviour-tree controller (see 4.5) |

Costs on other objects are also in quota: QuotaCost in the `destory` group of terrain, cameras and items defaults to 5, and a jump's QuotaCost defaults to 1, all in 1–100. Camera detection frames and the “Every N ticks” rule interval are in ticks. The full action timeline and faction conventions are in [角色与行动模型 (characters and actions)](../scene_format.md#角色与行动模型).

These integer inputs reject decimals, non-numbers and out-of-range values, and restore the old value.

### 4.3 Items, areas, cameras, detection zones and jumps

**Items (object):** choose object from the staticEntity right-click menu and click a cell.

- Shown as a gold icon in its own color and opacity. It has no IndependentOccupy, so it can share a cell with walls, cameras or other items.
- When selected, move it with the move tool by clicking or dragging to the target cell, as with cameras.
- The Inspector has the groups Visibility, Collision, `destory`, pickup and property; canBePicked is checked by default.
- **Custom properties (property):** an ordered list of text key / value pairs that can be added, edited, removed and moved up or down, each as its own undo step. At most 100 rows; a key is 1–64 characters, single-line, without leading or trailing whitespace, case-sensitive and unique; a value is single-line text of 0–256 characters, and empty values and spaces are kept. Invalid input restores the old value; the current input is committed on Enter, leaving the field, switching node or map, applying or saving.

**Areas (area):** created under semantic and edited with the six cell tools. Green with 50% opacity by default, with a Mask. An area detects every character entering and leaving, and takes no part in occupancy.

**Cameras (camera):** choose camera from the dynamicEntity right-click menu and click a cell.

- Layer 3 with IndependentOccupy checked by default, so it can share a cell with the four terrain presets; by default it is not on the characters' Layer, so a character can share its cell. Other occupancy rules are the same as for terrain. A conflicting placement names the occupant and keeps waiting for a click.
- With the move tool, click a target cell or drag there; releasing commits. Detection frames use absolute cells, so moving the camera does not move its detection range.
- **Detection frames (detectionAction):** the list shows each frame's index, duration in ticks and cell count, and frames can be added, removed and moved up or down. At least 1 and at most 100 frames, each lasting 1–2147483647 ticks. A new frame is appended with 1 tick and no cells. The plus and minus buttons next to the tick value repeat while held, and one whole adjustment is one undo step.
- **Editing one frame's range:** click the frame's row; the toolbar switches to select plus the six cell tools (paint by default). Click the same row again to deselect.
- **Display:** while editing, only the selected frame's detection range is shown; while running, the current frame of every camera not destroyed plays in a loop. Hiding the camera or its parent hides its marker and range and disables the tools, but detection still happens at run time.
- **Rule triggers:** a camera being destroyed and enemies entering or leaving its detection range can all trigger rules (see 4.4).

**Fixed detection zones (detection):** created under semantic and edited with the six cell tools. Orange with 50% opacity by default, with visibility, opacity, color and Mask. It detects enemies entering and leaving, which you configure in rules; it has no Layer or IndependentOccupy and takes no part in occupancy.

**Jumps (jump):** choose jump from the semantic right-click menu and click two cells for the start S and the end E. The node is created only after both clicks (one undo step), and the canvas tells you which endpoint comes next. S and E may be the same cell.

- A character standing on S can choose the jump action and lands on E with its facing unchanged.
- With a jump selected, the move tool drags S and E separately; the Inspector also accepts coordinates directly. Out-of-grid values are rejected, never clamped. QuotaCost is 1–100 quota, default 1.
- Clicking the S or E marker selects the jump. Hiding the jump or its parent hides the markers and prevents moving them.

**Pending creations are cancelled:** while a character, item, camera or jump waits for a click, Esc, pressing a tool button, switching node or map, entering Script, editing, undo or redo, and closing the project all cancel it without leaving a node or history.

**Icons on the same cell:** icons of characters, cameras, items and jumps sharing a cell shrink and go to the top-left, bottom-right, top-right and bottom-left corners in turn, with characters on top. With more than four, the first three keep their icons and the fourth corner shows how many remain, e.g. `+2` for five. Clicking a small icon selects that object, while the count badge cannot be clicked; objects that are not shown can be selected in the scene tree.

**Deleting objects:** right-click “Delete”, or press Delete / Backspace when no text field has focus; the deletion is one undo step. Fixed nodes cannot be deleted; a node with an unapplied text draft, or still referenced by another object, is not deleted and the reason is given.

### 4.4 Rules and outbound signals

Right-click the Rule category to create a “rule”; the first one's id is `rule_1`. In the Inspector, edit the name, “Maximum runs” (maximum runs; 0 means unlimited, 1 means once), and the three lists “When / Conditions / Actions” (when / if / do):

- Use each list's “+ Add” to choose a trigger, condition or action. Each row shows references, faction, ticks or channel fields according to its parameters, and can be moved up, down or deleted; clicking a row title collapses it into a one-line summary.
- Each list holds 0–100 rows. A rule without a trigger never runs, but can be saved.
- Script can edit the full lists too; the format is in [规则与通道 (rules and channels)](../scene_format.md#规则与通道).

Common uses:

1. **Pick up a key to open a door:** select the item → “rule” at the end of the Inspector → new rule “On pickup” (when picked up) → in the new rule's “Actions”, add “Open terrain” and choose the loaded door.
2. **Camera alarm:** select the camera → new rule “On enemy entry” (when an enemy enters) → add “Send signal” (emit signal) → in the channel drop-down choose “New signalFormatOut” (new outbound signal), go to the channel and declare a `text` field with “+ Add field”, then return to the emit row and fill in the text. When no channel exists yet, adding “Send signal” first asks you to choose or create one, then adds the complete action in one go.
3. **Red only, once only:** in “Conditions” add “Actor faction is” (trigger's faction is), choose “Red”, and set “Maximum runs” to 1.
4. **Timer:** create a rule and add “Every N ticks” in “When” with the interval. The plus and minus buttons next to the number repeat while held, and one whole adjustment is one undo step.
5. **Report events to the external program:** create an “signalFormatOut” under Signal, named e.g. 「目标」 (an example user-supplied name), and declare `team` (default red) and `points` (default 0); a rule emitting it fills in only the values to change, such as blue and 10. If you then rename `points` to `score` and add a `note` field, every action emitting the channel updates at once, and one undo restores everything. The external program receives these data as signal events in the world events `world.events`. **The simulation itself computes no rewards and no winners.**
6. **See who uses an object:** select a terrain, item or channel; the “rule” group at the end lists the rules referencing it and what for, and clicking one jumps to that rule. The “Go to” button of a reference control jumps back to the target, and a character's behaviour-tree reference works the same way. Deleting an object still referenced by a rule is rejected, naming the rule.

**Rule templates:** a new rule can start from a template, covering an item, camera or loaded terrain being destroyed, an enemy leaving a detection zone, a character entering or leaving an area, a character being eliminated, opening or closing terrain, and emitting a signal. A template prefills the current object, picks a unique name and selects the new rule; creating from a template and quick-creating a channel are each one undo step. A required target preselects the first node of a matching type; when none exists, the add menu is greyed out with a hint to create the object first, and only loaded terrain is offered for opening and closing.

**Outbound signal fields:** the Signal category holds only “signalFormatOut”, in any number. Fields are an ordered list of text key / value pairs that can be added, removed, renamed and reordered, and every action emitting the channel updates at once; changing only a default value leaves existing actions unchanged.

- The field names on an emit row are fixed and cannot be added, removed or renamed there.
- Switching an emit action to another channel keeps the values of same-named fields; other fields take the new channel's defaults, in its order.
- When you change field declarations in Script, the rules referencing the channel must be updated too, or the whole change is rejected and the exact rule field is reported.
- A field-bearing run log looks like `Rule "得分" -> "目标": team=blue, score=10, note=`; the quoted names are user data, a channel without fields shows only the channel name.

### 4.5 Behaviour trees and patrol routes

Right-click the Behavior category to create a behaviorTree; it starts from the “Patrol guard” template.

- **Editing:** the Inspector shows nodes with fixed English names and parameters as a tree list. You can add children grouped as Composites, Decorators, Conditions and Actions, wrap a node in a new parent, delete a subtree, reorder, change a node's type and edit parameters. The root cannot be deleted, and changing a type cannot drop children. Every operation is its own undo step; invalid integers or target cells are rejected and the old value restored. Script can edit the whole tree too.
- **Templates:** the template menu at the top replaces the whole tree with Patrol, Patrol guard, Stationary guard or Fleeing actor.
- **Using a tree:** first choose a tree under the character's “Behavior tree”, then switch the Controller to behaviorTree. Several characters may share one tree; a referenced tree cannot be deleted.

**Patrol routes:** with a character selected, use the “Route” toolbar tool to click cells and add route points, and drag a numbered point to move it (Esc cancels the drag). In the Inspector you can change coordinates and wait ticks, delete, move up or down, or clear. Route mode is Loop or Ping-pong; the canvas draws numbered points and connecting lines, and loop mode connects back to the start. Hiding the character also hides its route and disables the route tool.

**At run time:** behaviour-tree characters patrol, chase, remember where they last saw an enemy, and choose actions by the tree automatically; with an empty route and no runnable branch they wait in place. Select such a character while running and the “Simulation” tab shows its tree, the node path currently running and its memory; the tree and route are read-only while running. Format, execution rules and the four templates are in [行为树 (behaviour trees)](../behavior_tree.md).

### 4.6 Map interaction rules

Select the map root node and choose under “Interaction rule” in the Inspector:

| Rule | Description |
| --- | --- |
| None (none, default) | No capture or attack |
| Collision capture (capture) | Set which side is the catcher (red / blue). Moving or jumping into the other side captures the runner, including a blocked move |
| fps | Set the shared health, attack cost and damage (integers 1–100). At run time every character automatically has attack, available only when an enemy is in sight; the nearest enemy is locked when deciding, and eliminations are settled after all attacks of the same instant |

Only the chosen rule's settings are shown, and switching keeps the other rules' values.

In an fps scene, every character's Action list in the Inspector ends with a read-only attack row showing its cost (quota) and damage (health). It is changed in the map's fps settings; attack is an action shared by all characters and is not stored in the character's actions.

**Elimination:** a captured or defeated character disappears from the canvas, no longer acts or occupies a cell, and drops what it carries on its last cell. The “Simulation” tab shows the localized elimination explanation, the opponent's name and the time, and Output records attacks, captures and eliminations. When every formatInput character is eliminated, the editor sends `ended` with the final world events and stops the run; without formatInput characters you end the run yourself. The full rules are in [地图交互规则 (interaction rules)](../interaction_rules.md).

### 4.7 Inspector, Script and diagnostics

The top bar has three modes: 2D, Script and Analyse. The text icon in the scene tree, the text button in the Inspector, or Script at the top opens the selected node's text (JSON).

- Switching modes keeps the map, base image, camera position and drafts; 2D and Analyse share the same canvas. Entering Script cancels any unfinished canvas operation.
- The bottom dock's Output, Validation, Map overview and Terrain (when a terrain is selected) pages do not change with the mode; Script and Output can be visible together.

| Action | Result |
| --- | --- |
| Change in the Inspector or on the canvas | The map updates at once and its canonical text is regenerated; undoable |
| Type in Script | Kept as a draft and validated; the map keeps the last applied content |
| Apply text / Mod+Enter | Validates all drafts of the current scene together and applies them as one undo step if they pass |
| Discard text changes | Deletes the current node's draft and returns to the valid text; a broken scene returns to the original text on disk |
| Save project / Mod+S | Commits the field being edited, applies the drafts of every scene, then saves the project |
| Revert Project to Saved | After you confirm discarding unsaved content, reloads the whole project from disk |

**Text restrictions:** a node's id, type and parent cannot be changed in text; the base map's path and size are read-only. Unknown or missing properties, and syntax, type, range, reference and occupancy errors all reject the apply.

**Draft conflicts:** when a node has a text draft and was also changed in the Inspector, it is marked SOURCE_CONFLICT and neither side is overwritten. Discard the old draft or undo the Inspector change first, then decide which to keep. A node with a draft cannot be deleted.

**Diagnostics:** Output and Validation record structured diagnostics that point to the scene, node, file and line. Nodes with errors turn red in the tree; warnings do not, and do not block saving. Clearing the activity log does not clear diagnostics.

**Broken scenes:** a scene whose file cannot be parsed opens as plain text with its whole original content kept; edit the text and the whole scene is parsed again to repair it. The editor never builds a substitute model on its own.

### 4.8 Analyse: path analysis

Analyse finds routes for an intruder from a start to a goal and compares the best route under different objectives. In Analyse the map is read-only: the left dock shows “Timeline” (time chain), the right dock shows “Analysis”, and leaving restores the previous tabs. Editing is unavailable, but pan, zoom, fit, coordinates and the analysis endpoint and route tools work.

**Steps:**

1. **Choose the intruder and endpoints:** a single red character is selected automatically. Use “Set start” (pick start) and “Set goal” (pick goal) on the canvas; the start defaults to the character's position. Blocked or out-of-grid points, and a start equal to the goal, are rejected.
2. **Add PD rules:** press “+ Rule”, choose a node type, a rule kind and a target, and enter the detection probability PD in 0–1 (default 0.5).

   | Object | Rules available |
   | --- | --- |
   | terrain | Increase on pass, Increase on destruction |
   | area, hostile detection | Increase on entry, Increase on pass |
   | object | Increase on destruction |
   | character | Increase on vision entry |
   | camera | Increase on camera entry |

   A rule for a single node overrides the class rule of the same kind. After its target is deleted, a rule row shows as invalid; friendly sources and the intruder itself have no effect, with the reason in the rule row and the result details.
3. **Set parameters:**

   | Parameter | Description |
   | --- | --- |
   | Risk cost | How many ticks one unit of risk is worth, used to trade speed against staying unseen. Default 10; greater than 0 and at most 100000, decimals allowed. The examples next to it update as you type: at the default, PD 0.4 is worth about 5.11 extra ticks, PD 0.64 about 10.22 and PD 0.87 about 20.4 |
   | Response / tick | Integer ticks, used to decide whether a detection is "timely"; see Metrics below |
   | Time limit / tick | Empty means automatic: twice the static fastest duration, shown once preparation finishes. Or enter an integer 1–100000 ticks |
   | Search strength | Low / Medium / High, default medium; see Search intensity below |

   Parameters are kept per map. Invalid input is rejected and the old value restored. If the current map has unapplied Script drafts, apply or discard them first; analysis never applies them for you.
4. **Start:** press “Start analysis”. The status area shows the current stage and progress: preplay, search, which review, which repair round. While running, the parameters and analysis tools are locked and “Cancel” stays available; cancelling keeps the settings and clears the results. Analysis runs in the background and continues if you switch to 2D or Script. Editing the map (including undo and redo), reloading, switching map, closing the project or starting the simulation cancels it with a reason.
5. **Read the results:** each row of the result table is a route, with ticks, steps, destructions, total PD, PI and CDP.

   - **Four route classes:** compromise, fastest, stealthiest and weakest, abbreviated “Bal / Fast / Stl / Weak”. Routes with identical actions share one row with joined labels, such as “BalStlWeak”; hover to see the full names and values.
   - **Merging:** when finished, the status area says how many distinct routes there actually are, e.g. “4 categories produced 2 routes: Balanced, Stealthiest, Weakest are identical.” (four classes gave two routes: compromise, stealthiest and weakest identical).
   - **Precision:** ticks and steps are displayed within 0.5, and values of 1000 and above as integers.
   - **Event details:** each detection event's source, rule, time, pd, remaining time to the goal and whether it was timely. Dynamic routes also show the kernel review result, whether it agreed with the preplay, how many repair rounds it went through, and why rejected candidates failed.
6. **On the canvas:** selecting a row draws the cyan route, red destruction crosses, orange PD rings, the purple CDP ring and the S / G markers; **blue pause rings mark waits, labelled with the total ticks waited at that cell**. Changing only PD, risk cost or response time reuses the last preplay when the map and intruder are unchanged, and the status area says so.
7. **Custom route (optional):** press “Route” and click cells to add route points, drag to move them and right-click to remove; or use “Load character route” (load from character route) to copy a character's patrol route (coordinates only; the character is not changed). The custom route is computed separately, with static fastest segments and no inserted waits, and in dynamic scenes it is also reviewed by the kernel. It has its own row in the table labelled “Cust” (custom) and does not affect the four automatic classes; if it fails, only an error row is shown.

**Stale results:** if you edit the map after analysing, the whole result table turns grey with “Stale” in its header. Values can still be inspected but breakpoints are disabled, and the route and metric markers on the canvas are hidden while S / G and route points remain. Analysing again restores it. A map never analysed shows “Please start an analysis” (start analysis).

**Time chain and breakpoints:** after you select a successful route, the time chain on the left lists, in time order, the start, each detection event (with timeliness and CDP), destructions, waits, deviations from the preplay and the goal; consecutive waits are merged into one entry. Tick “Show every step” to list every action.

- Click an entry, use “Previous / Next”, or drag the tick slider to set a breakpoint; the slider has 1/60 tick resolution.
- The canvas shows the completed route in bright cyan (50e3d2) and the remaining route in grey (53727d). Both are continuous strokes about 4 screen pixels wide, with round corners and caps; zoom does not change their width, and jumps remain straight segments. Without a breakpoint, the whole route is cyan. A pale yellow ring marks the intruder's current cell. A character stays on its cell until an action completes; movement is not interpolated.
- Dynamic routes show the guard positions and vision, current camera frames, destructions and door states recorded during that route's **actual kernel review**; static routes show only the intruder, the route and destructions, without simulating guards or cameras.
- Breakpoints change no map data, undo history or analysis settings, and are never saved.

**Search intensity:** press ? next to Search strength for the three approaches, repair limits and relative costs. Click outside the popup or press Esc to close it. The risk conversion examples stay visible below the parameters.

- **Without dynamic rules:** a static A* search is used. There is no preplay or review; the time limit and intensity are unused, and other characters, camera scans and rule-driven doors are not simulated.
- **With dynamic rules** (character vision, camera detection frames): the scene is first played through once (the "preplay"), then movement and waiting are searched over time. Every candidate route is replayed in the real simulation kernel (the "review"), and the table shows only reviewed results. Guard pursuit, vision through breaches, rule-driven doors, occupancy and capture all show up in the review; candidates that are blocked, captured or over the time limit never become results. **A heuristic search does not guarantee the optimal route.**

| Intensity | Approach | Time |
| --- | --- | --- |
| Low | Searches a corridor around a few candidate routes; each class is reviewed once, with no repairs | Fastest |
| Medium | Searches the whole map (a wide corridor on maps that are too large); when a review disagrees with the preplay, up to 2 repair rounds | Moderate |
| High | Medium plus more retained candidates and stronger repairs, at most 5 repair rounds in total. It mainly improves fastest and compromise: it may accept being seen once in exchange for a faster route that still escapes. Improvement is not guaranteed on every map | About 5–9 times medium, more on some maps; e.g. about 1 minute on a 40×30 map and 7–10 minutes on 100×100 |

On large maps or with long time limits the search area narrows automatically; if even the narrowest area exceeds 30 million states across time, it falls back to simple candidates that only insert waits along fixed routes. The result details say which approach was used.

**Metrics:**

- **PD and PI:** PD is the probability that the route's detection events, combined, detect the intruder; PI counts only "timely" events, i.e. the probability that the defence can intercept in time. Events are combined as independent. Dynamic rules count once on entry from outside the range, not for staying inside; a start inside a range counts once at time 0.
- **Timely and CDP:** a detection is timely when the response time is strictly less than the intruder's remaining time to the goal. CDP (critical detection point) is the last timely detection on the route, or “—” if there is none.
- **Compromise:** compares `ticks + risk_cost × (−ln(1−PD))`, preferring fewer ticks on a tie. A smaller risk cost favours speed, a larger one low risk. It affects only the compromise class, not the other three classes or how PD, PI and CDP are computed.
- **Destruction:** the scene decides whether a breach is allowed: the intruder must have destroy in Action and every required target must have canBeDestoryed enabled, including a blocking camera. Targets follow the kernel order camera → object → terrain. Increase on destruction adds detection risk only; without a matching rule, that destruction has PD 0. Walls and doors are destroyable by default; add a destruction rule with PD greater than 0 if breaking them should carry risk. Each destruction takes the target’s QuotaCost ÷ the intruder’s Quota: 5 ÷ 1 takes 5 ticks, while 5 ÷ 5 takes 1 tick. The time chain shows action completion times; the interval after a destruction entry is usually the next movement, rather than the destruction duration. In static search, a breach is completed and the cell entered immediately; dynamic candidates remember destroyed cells and may wait or turn back on the way.

**Saving:** the intruder, endpoints, route points, risk cost, response time, time limit, search intensity and PD rules are saved per map with the project (Mod+S). Changes show the unsaved mark and trigger the usual save prompt on close; changing values back to the saved ones clears that part of the mark. These settings do not enter undo history, scene nodes or exports. Results and the preplay cache stay in memory and are cleared on close or reload. “Revert Project to Saved” (Re-read) discards unsaved analysis settings. If a map's analysis settings in the project file are broken, only that map falls back to defaults, with a warning in Validation.

## 5. Running the simulation

| Way | How to start | Speed | Through the panel | Good for |
| --- | --- | --- | --- | --- |
| Editor, local | Press “Run / Resume” on a scene with no formatInput character | 4 ticks/s | No | Playing directInput characters by hand, watching behaviour trees |
| Editor + panel | Press “Run / Resume” on a scene with a formatInput character | 4 ticks/s | Yes | Answering by hand while watching, or watching an external program in control |
| Godot command-line runner | `run_sim.gd`, see 7.C | Unthrottled | Yes | Running a map of a saved project without a window |
| pysim simulation process | `python -m pysim connect`, or start it from the panel page | Unthrottled | Yes | Running an exported file without Godot; training and testing external programs |
| pysim in-process | `Session` or `pysim.rl` in Python | Unthrottled | No | Script analysis, batch training |

**Speed reference:** on an idle Apple M5, with the 12×8 key-and-door scene and a standard-library JSON client making one decision round trip through the panel: about 3,600 decisions per second with the pysim simulation process and about 1,900 with the Godot command-line runner. Larger scenes and slower clients reduce throughput. The method is in [传输性能 (transport performance)](../python_sim.md#传输性能).

### 5.1 Running in the editor

Press “Run / Resume” at the top right of the window or use the Run menu. The editor first commits the input being edited and applies only the current map's text drafts; if the current map is broken, a draft has errors or the scene has errors, the status bar and Output explain why. Drafts of other maps are neither applied nor discarded, and do not block the current map. The run uses the current data in memory, including unsaved changes.

**The “Simulation” tab:** a “Simulation” tab appears on the right.

- When a directInput character is due to act, it is selected automatically and the tab shows action buttons, costs, faction, Quota, carried items and the result of its last action; click an action to submit it.
- By default the tab shows the selected character, or the character waiting for input when none is selected; fps scenes also show live health. While you view another character its action buttons are disabled; select the waiting character again to act.
- Time is frozen while waiting for input and otherwise advances 4 ticks per second.

**How actions take effect:**

- A move takes effect when its cost has elapsed; if blocked or off the grid, the character still turns and the time is still spent. Actions due at the same instant are resolved by Priority.
- pick picks up the first pickable item underfoot. destroy targets the cell in front according to the current facing, preferring a camera, then an item, then a loaded terrain cell; terrain is destroyed one cell at a time, and characters cannot be destroyed. jump requires standing on the jump's S.
- Buttons show the actual cost; without a target a button is disabled with the reason. The target is locked when the action is submitted and the effect happens on completion; if the target is removed first, or the jump's E is occupied, the full cost is still spent and the failure reason shown.

**Changes in the scene:** every camera shows its current detection frame in a loop; cameras and detection zones detect enemies entering and leaving, and areas detect every character entering and leaving. Rules check conditions and execute actions in document order: opened terrain turns pale and no longer blocks movement or sight; closing fails if a character is in the way. Output and the “Simulation” tab record events and failure reasons in actual order.

**Pausing and ending:** “Pause” freezes time and disables input, “Run / Resume” continues, and “End” returns to editing and the previous right-hand tab.

- While running you can select, pan and zoom, and switch to the Inspector or Script to view the initial data read-only; editing, undo, redo, adding or removing objects, resizing the grid and adding or removing maps are locked.
- A run never changes the map, the undo history or files on disk; saving and exporting still write the scene as it was when editing.
- Switching map or closing the project stops the run first.
- Running has no shortcut, no single-step and no speed control.

**With formatInput characters:** “Run / Resume” builds the kernel, stops at tick 0 and attaches to the local monitoring panel's simulation port (section 2.1, default `5577`).

- If no panel is running, the editor starts one with the uv from its settings, attaches once it is ready and opens the browser once; if a panel is already running (whoever started it), the editor attaches directly.
- If uv is not set, the panel fails to start, or the panel already has a simulation attached, the run is refused and the status bar and Output explain why.
- The “Simulation” tab shows in turn “Attaching to panel...” (attaching to panel…), “Attached to panel - Waiting for start” (attached to panel · waiting for start) and `Waiting for replies: "role name"`, with the panel's address; the external program port is shown on the panel.
- The kernel sends its first request only after “Start” is pressed on the panel. Each decision point's request is sent once, and the panel decides how it is answered: in manual input mode by choosing actions in the web form, in external program mode by forwarding it to the external program (default port `5578`). formatInput characters needing a decision at the same instant share one request; if there are also directInput characters, time continues only after their actions are submitted in the editor too.
- reset restarts from the initial scene; end or close ends the run and disconnects, and the editor stays usable. Pressing “End” in the editor, switching map or closing the project sends `ended` first. If the link to the panel drops, the editor ends the run and says why; it does not pause, reconnect or resend. Manual pause disables both local and external input; once “Run / Resume” continues, external actions can be sent again.

## 6. Monitoring panel

The monitoring panel (`pysim.gateway`) is the only meeting point of simulation processes and external programs. The full forwarding rules, ports and command-line options are in [面板中间件 (panel middleware)](../python_sim.md#面板中间件) and [协议 · 外部程序与面板 (protocol: external program and panel)](../sim_protocol.md#外部程序与面板).

### 6.1 Starting it

Any one of three ways:

1. **Started by the editor automatically:** press “Run / Resume” on a map with a formatInput character; if no panel is running, the editor starts one with the uv from its settings and opens the browser once.
2. **Started from the editor by hand:** the “Monitoring Panel” button at the top right, or the Run menu item of the same name. Once ready it opens in the system browser, and Output gives the panel address and simulation port; pressing it again while the panel runs only reopens the browser. Each editor starts at most one panel.
3. **Started from the command line:**

   ```sh
   uv run --project pysim python -m pysim.gateway [--sim-port 5577] [--listen 5578] [--panel 8765] \
       [--mode manual|external] [--language en|zh_CN] [--record FILE] [--config FILE]
   ```

| Option | Meaning |
| --- | --- |
| `--sim-port` | Simulation port, default 5577 |
| `--listen` | External program port for this run only. Without it the panel uses its saved setting, or 5578 if none was saved |
| `--panel` | Web port, default 8765 |
| `--mode` | Mode at start: `manual` (manual input, the default) or `external` (external program) |
| `--record` | Append all traffic to a JSONL file as it happens |
| `--language` | Interface language for this run: en / zh_CN. Overrides the saved choice; defaults to English when neither is set |
| `--config` | Panel settings file, default `~/.config/sim-front/gateway.json` |

On success the terminal prints one ready line; open `http://127.0.0.1:8765/` in a browser. The panel serves one simulation process and one external program at a time.

**A panel started by the editor:**

- Run →“Stop Monitoring Panel”, closing the project or quitting the editor stops it. If the editor crashes it cannot stop the panel; end the leftover `pysim.gateway` process by hand.
- If the uv path is unset or no longer valid, Output says why and opens the Run settings category; if a port is taken, starting fails or the panel exits unexpectedly, Output shows the panel's reason and exit code and the browser is not opened. You can try again.
- If you change the simulation port while it runs, it keeps waiting on the old port, and pressing “Run / Resume” on a map with a formatInput character is refused. Stop the monitoring panel and run again to use the new port.

### 6.2 The page

Use Language at the top right to switch between English and 简体中文 immediately. The choice is saved in the panel's gateway.json, separately from editor settings. A new command-line panel defaults to English unless a choice is saved; `--language` overrides it for the current run. A panel newly launched by the editor follows its active language. Reopening an existing panel leaves that panel's choice in place. A save failure keeps the previous language and shows the reason. Switching preserves manual action choices, an unapplied port and offline records; names, actions, protocol JSON and recording bytes stay unchanged.

- **Status cards:** simulation (scene name, simulation port), session (episode, tick, world_state, characters awaiting a reply), external program (connected or not, port setting), and the mode switch.
- **Session controls:** “Start” (with the “Include world state (world_state)” option), “End”, “Reset”, “Close”, enabled according to the session state.
- **Manual input:** when a request is pending, lists each character's available actions and the reason for any that are unavailable; choose and press “Submit actions”.
- **Start a pysim simulation process:** choose an exported file; the panel validates it, starts pysim and attaches it, no Godot needed.
- **Data views:** message timeline (origin, forwarding status, type and summary; click a row for the full JSON), character observations and actions, world events, signals (one table per channel). The forwarding status is one of Forwarded, Not forwarded and Absorbed.
- **Records:** “Save current recording” downloads a JSONL file (record format version 2); “Open recording” browses an earlier record offline, and “Return to live” returns to the current session.

### 6.3 Two modes

| | Manual input (default) | External program |
| --- | --- | --- |
| Requests from the kernel | Recorded only; a manual form is generated | Forwarded to the external program |
| Messages from the external program | Recorded only, marked “Not forwarded” | Passed to the kernel unchanged |
| Who answers requests | A person on the web page | The external program |
| Control buttons | Available | Available |

The mode can be switched on the page at any time. After switching to external program mode, only kernel messages that arrive **afterwards** are forwarded automatically.

### 6.4 Manual forwarding and preflight notes

- **Manual forwarding:** in external program mode, select a kernel message of the current simulation link in the timeline and press “Transfer to external program” in the detail pane to resend it unchanged. The request awaiting a reply is marked “Current pending request” and earlier ones “Expired”. Forwarding an expired request asks for confirmation, because the external program's reply only ever applies to the currently pending one.
- **Preflight notes:** a message from the external program that is certain to be rejected by the kernel is marked “Predicted rejection” with the reason. It is forwarded as usual and the kernel decides.

### 6.5 External program port

Enter a port on the “External program” card and press “Apply port”. It can only be changed while no external program is connected; the change takes effect at once, is saved and is used on the next start. If the port is taken, the old port stays and the reason is shown.

## 7. Common workflows

### A. Test a formatInput scene by hand in the editor

1. Open a map with a formatInput character and press “Run / Resume”.
2. The editor starts the panel and opens the browser; the “Simulation” tab shows “Attached to panel - Waiting for start” (attached to panel · waiting for start).
3. Press “Start” on the panel. The pending request and the manual form appear.
4. Choose actions and press “Submit actions”. The editor advances at 4 ticks per second to the next decision point and asks again.
5. Finish with “End” on the panel or “End” in the editor.

### B. Let an external program control a run in the editor (watch it live)

1. Press “Run / Resume” in the editor and wait for the panel to open and show “Attached to panel - Waiting for start”. Do not press “Start”.
2. Switch the panel mode to “External program”.
3. Start the external program and connect to 5578. It receives hello and sends start itself. The repository example:

   ```sh
   python3 tools/sim_client_example.py --editor --port 5578 --steps 10
   ```

4. When the external program sends end or close, the editor ends this run. To run again, go back to the editor and press “Run / Resume”.

If the scene also has directInput characters, their actions must be clicked on the editor's “Simulation” tab when their turn comes; time continues only once both sides have submitted.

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

- pysim reads an **exported file** (section 8); the Godot command-line runner reads a **saved project** on disk. Their output is identical, and pysim is much faster.
- A simulation process prints one JSON ready line once it is attached; if there is no panel or the panel already has a simulation attached, it states the reason and exits with a non-zero code. The command-line runner advances unthrottled to the next decision point and listens on no port itself.
- After connecting to the panel, the external program first receives hello and then sends start. Within one connection it can play many episodes with reset; end finishes the current episode and keeps the connection. After close or a dropped connection the simulation process exits, while the panel keeps running and can accept the next simulation process.
- One request covers all characters needing a decision at the same instant, with each one's observation and the global events, and can optionally include the complete world state. Message details are in [仿真外部协议 (external protocol)](../sim_protocol.md).
- On the command line, directInput characters wait in place and print a note to stderr; behaviour-tree characters are run by the kernel automatically, and their actions go into the world events.
- The example client uses only the Python standard library and by default demonstrates end and reset with random available actions; with `--editor` it plays a single episode.

### D. Start by hand, then hand over to an external program

1. In manual input mode press “Start”; answer a few steps by hand if you like.
2. Switch the mode to “External program” and start the external program. It receives hello; the start it sends is absorbed by the panel and has no effect.
3. In the timeline select the request marked “Current pending request” and press “Transfer to external program”.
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

The messages are exactly those received through the panel. For the batch environment, tensor encoding and the training example see [Python 仿真](../python_sim.md#pytorch-适配与批量环境). Training tools built on pysim live in the sibling repository [sim-rl](../../../sim-rl/README.md): PPO training, evaluation, a training monitor and the key-and-door scenario package.

### F. Key-and-door example scene

The 12×8 map has two rooms. The character picks up the key at (2,1), opens the door at (6,4), then reaches (10,1) to emit the 「到达目标」 (Goal reached) signal. The character uses FormatInput(resp) and the “Map” (initial map + own observation, `map`) level.

Run these commands from the repository root. The generator prints the project directory, map uid and export path.

```sh
godot --headless --no-header --path . -s res://tests/pysim_parity/key_door_example.gd -- "$PWD/.godot/examples/key-door"
godot --path .
```

On the project manager page open the absolute path of `.godot/examples/key-door` and select the 「钥匙开门」 (key and door) map. Its uid is `ca800000-0000-4000-8000-000000000002`. The committed export [key_door.simscene.json](../../pysim/examples/key_door.simscene.json) can be loaded directly by pysim.

**Run by hand using workflow A:** press “Run / Resume”, press “Start” on the panel, then submit right, up×5, pick, down×3, right×8, up×3, 21 decisions in all. When pick completes, the door opens with action, rule and open events in that order. At tick 21 the world events contain one 「到达目标」 signal with the field `目标=目标点`. Press “End” on the panel to finish.

**Attach an external program using workflow B:** press “Run / Resume” again, switch the panel to “External program”, and launch the example client:

```sh
python3 tools/sim_client_example.py --editor --port 5578 --steps 60
```

This client only demonstrates external control with random actions. A program that actually solves the task should recognise the 「到达目标」 channel's signal in `world.events`, send end and wait for ended. The shortest solution is 21 decisions; the 60-tick episode limit is set by the external program itself.

## 8. Export and command-line tools

| Goal | How |
| --- | --- |
| Export the current map from the editor | Scene → Export Scene, or Mod+E, producing a `.simscene.json`. Unsaved changes are included |
| List the maps of a project on disk | `godot --headless --no-header --path . -s res://tools/export_scene.gd -- /absolute/path/project` |
| Export one map of a project on disk | The same, followed by `<map uid or unique name> /absolute/path/output.simscene.json` |
| Validate an exported file | `uv run --project pysim python -m pysim check FILE` |
| Schema of the export format | `godot --headless --no-header --path . -s res://tools/dump_schema.gd > schema.json` |

**The exported file** is the official format for outside readers:

- It holds every simulated property, the stable object ids and cell coordinates, and omits the base map and the editor's display state. Hidden objects are exported as usual; terrain without a loaded kind exports only its name, kind and cells.
- Exporting first applies the current scene's text drafts (an ordinary undoable edit); if that fails, no file is written. Exporting does not save the project.
- External programs should read exported files, not the project folder. The fields are defined in [场景导出 (scene export)](../scene_format.md#场景导出对外格式).

**The command-line tools** read the project as saved on disk; the project folder and the output file must be absolute paths.

- Listing gives each map's uid, name, and whether it is exportable or broken.
- Export by uid or unique name; a duplicate or missing name, a broken map or a failed write returns a non-zero exit code. Warnings from reading go to standard error.

## 9. Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| Pressing “Run / Resume” reports “Cannot run: Monitoring panel did not start; cannot attach to 127.0.0.1:5577.” and Output mentions “uv path is not set” | The scene has a formatInput character and needs the panel, but the editor does not know where uv is. Choose uv under the Run settings category, or start the panel from the command line first and then press “Run / Resume” |
| “Cannot run: A simulation is already attached to the panel.” | The panel serves one simulation process at a time. Press “Close” on the panel, or stop the simulation process that is attached |
| “Monitoring panel failed to start: Cannot listen on 127.0.0.1:8765 (panel port): …” | The port is taken, most likely by a panel process left over from before. Find it with `pgrep -fl pysim.gateway` and stop it |
| The panel fails to start because the external program port is taken | Stop the program using the port; or start with `--listen ANOTHER_PORT`, then change it back on the web page and save |
| The external program receives hello and then no request | The panel is in manual input mode: switch to “External program”. If the session has already started, forward the current request by hand as in workflow D |
| The external program gets busy and is disconnected right after connecting | Another external program is already connected to the panel |
| The external program cannot connect to 5577 | 5577 is where simulation processes connect to the panel. Connect the external program to the panel's external program port (5578 by default); the message format is the same |
| “Cannot run: The editor's monitoring panel is still waiting on simulation port 5577. Stop it before using the new simulation port 5599.” | The simulation port was changed while the panel started by the editor is still on the old port. Run →“Stop Monitoring Panel”, then run again |
| Running in the editor is slow | The editor is fixed at 4 ticks per second, for watching. Use workflow C or E for training and batch tests |
| pysim reports `UPDATE_REQUIRED` | The exported file's version does not match the current pysim. Export again with the current editor |
| close was sent but no ended arrived | The external program closed or half-closed the connection too early. Keep the connection open after sending and read until EOF |
| The panel is still there after the editor crashed | Stop the leftover `pysim.gateway` process by hand |
| The `--record` file keeps growing | It records all traffic and is never trimmed. Leave it off for long training runs |

## 10. Further reading

| Document | Content |
| --- | --- |
| [formatInput message interface](formatinput-interface.en.md) | Every message, field and timing rule needed to write an external program |
| [仿真外部协议 v5](../sim_protocol.md) | The formal protocol definition (Chinese) |
| [场景格式](../scene_format.md) | Node properties, action rules, vision algorithm, export format (Chinese) |
| [地图交互规则](../interaction_rules.md) | Resolution details of capture and fps (Chinese) |
| [行为树](../behavior_tree.md) | Behaviour-tree nodes, templates and execution rules (Chinese) |
| [Python 仿真](../python_sim.md) | pysim, the monitoring panel, record files, the pysim.rl batch environment (Chinese) |

## Appendix: keyboard shortcuts

Mod is Command on macOS and Ctrl elsewhere. Shortcuts do nothing while a modal window is open.

| Action | Keys |
| --- | --- |
| Pan / zoom | Mod + left-drag / mouse wheel or trackpad scroll |
| Fit view / grid / coordinates | Home / G / C in 2D mode |
| Undo / redo | Mod+Z / Mod+Shift+Z; inside a text field, undo affects only that field |
| Apply drafts / save / export | Mod+Enter (in Script) / Mod+S / Mod+E |
| New map / settings / quit | Mod+N / Mod+, / Mod+Q |
| Delete object | Delete / Backspace when no text field has focus (delete on a Mac keyboard) |
| Focus mode | Tab when no text field has focus |
| Maximise / full screen | F10 / F11 |

# formatInput message interface (sim-protocol v5)

[中文](formatinput-interface.zh.md) · [User guide](usage.en.md) · [Documentation index](../README.md)

This document is for authors of external programs. Characters whose Controller is formatInput are driven by an external program; this page explains when that program receives which message, what it must send back, and what each JSON structure looks like.

- **Versions:** protocol `sim-protocol` version 5; the scene information is `sim-scene` version 8.
- **Formal definition:** fields and their order are defined by [仿真外部协议 v5](../sim_protocol.md) (Chinese); automated tests check byte for byte that the implementation matches it. Where this page disagrees with it, that document wins.
- **Two identical kernels:** the Godot kernel and the Python kernel (pysim) emit exactly the same bytes, so an external program never needs to know which one it is talking to.
- **Examples:** Complete messages and structural fragments contain validatable JSON with no omitted fields. Comments in `jsonc` blocks are explanatory; wire messages are compact single-line JSON.
- **Text:** protocol `message` strings and registered field/type labels use fixed English. The editor offers English (default) and 简体中文; explanatory UI text follows the saved language after a restart, while registered labels remain English; user-supplied names and values are preserved.

## 1. Connection and framing

```
simulation process ──(sim port 5577)──► panel middleware ◄──(external port 5578)── external program
```

- **Where to connect:** the external program is a TCP client of the panel's external program port, `127.0.0.1:5578` by default; the panel web page shows the port actually in use. Do not connect to 5577, which is where simulation processes attach.
- **Mode:** the panel must be in 「外部程序」 (external program) mode, switched on the web page or set with `--mode external` at start. In 「人工输入」 (manual input) mode, messages from the external program are only recorded, never forwarded, and no request reaches it.
- **One at a time:** the panel serves a single external program. Any extra connection receives `{"type":"error","code":"busy","message":"A client is already connected."}` and is closed.
- **Framing:** every message is one UTF-8 JSON object on one line, terminated by LF (`\n`); CRLF is accepted. Every server message is exactly one line too.
- **Strict parsing:** invalid JSON, duplicate keys, missing fields, wrong types and unknown fields are all rejected with an error.
- **No timeout, no heartbeat:** the simulation waits for a reply indefinitely, so the external program may take as long as it needs.
- **Closing:** to receive the final replies, keep the connection open and keep reading. Shutting down only the write side (a half-close) counts as a disconnect. After sending `close`, read until EOF and then close.

### Machine-readable schema

The [JSON Schema 2020-12 definition](../sim_protocol.schema.json) describes complete current v5 messages. Field order, encoding and compatibility are specified by the [formal protocol](../sim_protocol.md#机器可读规范与兼容策略). Only the format and version of hello.scene are checked here; its full content follows the scene export format. Strict object fields in this schema detect implementation/documentation drift; clients should still ignore future server fields under the compatibility policy.

After `uv sync --project pysim --locked` at the repository root, the development environment includes the test dependency jsonschema. It is not a pysim runtime dependency. For offline validation (server_line is one received message):

```python
import json
from pathlib import Path
from jsonschema import Draft202012Validator

schema = json.loads(Path("docs/sim_protocol.schema.json").read_text(encoding="utf-8"))
Draft202012Validator.check_schema(schema)
validator = Draft202012Validator(schema)
validator.validate(json.loads(server_line))
```

The schema cannot check raw framing, duplicate keys, key order or session-dependent references. Apply those boundaries and semantics as specified by the protocol; see the [jsonschema validation API](https://python-jsonschema.readthedocs.io/en/stable/validate/).

### Parsing and performance

The server guarantees standard JSON output. Use the standard-library `json.loads`, check the complete line, top-level object and known type, and handle error as a rejection. Neither per-decision schema validation nor a pure Python strict parser is required. world_state=true adds global state and increases message size and processing cost; use false when character observations and world events are enough.

Reference throughput (idle Apple M5, standard-library JSON client, world_state=true):

| Simulation process | Scene | Through the panel ×1 | ×4 total | ×8 total |
| --- | --- | ---: | ---: | ---: |
| pysim | key-door | about 3,635 | about 10,453 | about 13,674 |
| pysim | fps | about 3,547 | about 10,125 | about 13,337 |
| Godot runner | key-door | about 1,891 | — | — |
| Godot runner | fps | about 2,018 | — | — |

Rates are decisions per second. Each stack owns a separate panel, simulation process and free ports, with one client thread per connection; the rates include JSON round trips and no policy network. The method is in [传输性能 (transport performance)](../python_sim.md#传输性能). In-process batch training uses BatchEnv and does not go through the panel.

## 2. Sequence: when output arrives and when input is expected

```
external program                       panel / simulation
   │── TCP connect ─────────────────────►│
   │◄── hello ───────────────────────────│  sent on connect; if no simulation is attached yet, once one attaches
   │── start {world_state} ─────────────►│
   │◄── request (episode 1, time 0) ─────│  decision point ①
   │── actions ─────────────────────────►│  covers exactly the characters in request.agents
   │        (the simulation advances to the next decision point; no acknowledgement)
   │◄── request (time 60) ───────────────│  decision point ②
   │        …
   │◄── ended (reason=eliminated) ───────│  sent automatically once every formatInput character is eliminated
   │── reset ───────────────────────────►│
   │◄── request (episode 2, time 0) ─────│
   │── close ───────────────────────────►│
   │◄── ended (reason=client) ───────────│  only while an episode is active
   │◄── EOF ─────────────────────────────│
```

**When a request arrives:** at the start of an episode, and afterwards whenever at least one formatInput character has finished its previous action and needs a new one. Characters that need a decision at the same instant are merged into one request. Each decision point's request is sent once, and the simulation then waits for the reply.

| State of the external program | It receives | It may send |
| --- | --- | --- |
| Connected, not started | hello | start, close |
| A request is pending | — | actions, observe, end, reset, close |
| Replied, next request not yet here | request or ended | end, reset, close. Sending actions / observe now yields `not_waiting` |
| Episode ended (ended received) | — | reset, close |

**Key points:**

1. A valid actions message gets no separate acknowledgement; the next request (or ended) is the result.
2. Reply only after the next request has arrived. Do not send several actions messages ahead.
3. actions carries no request number. It always applies to the request the simulation is currently waiting on.

## 3. Message overview

| Direction | type | Purpose | When |
| --- | --- | --- | --- |
| sim → external | `hello` | **Scene information:** the complete initial scene and the list of controlled characters | Once per connection |
| sim → external | `request` | **Decision request:** world events, optional world state, and the observation of every character that must decide | Once per decision point |
| sim → external | `observation` | Reply to `observe`: current observations of the named characters | Once per observe |
| sim → external | `ended` | The episode is over | end, close, all controlled characters eliminated, or the editor stopped the run |
| sim → external | `error` | The previous message was rejected | Invalid or ill-timed message |
| external → sim | `start` | Start episode 1 | After hello, once |
| external → sim | `actions` | One action for every character of the current request | Once per request |
| external → sim | `observe` | Query the current observation of any character without advancing the simulation | While a request is pending |
| external → sim | `end` | End the current episode | During an episode |
| external → sim | `reset` | Discard the current episode and start a new one from the initial scene | Any time after start |
| external → sim | `close` | End the session | Any time |

By content there are four kinds of information, each covered below:

- **Scene information:** `hello.scene`, given once on connect (section 5).
- **Character information:** each character's own `observation` (section 7).
- **Event information:** the global `world.events` and each character's own `observation.events` (section 8).
- **World state:** the optional `world.state`, global ground truth (section 9).

## 4. Time and units

- Every `time` and `elapsed` is an integer number of units, **60 units per tick** (`hello.units_per_tick`). `time` counts from the start of the current episode.
- A character's `quota` is its number of action opportunities per tick (1–5). An action's `cost` is the number of opportunities it consumes.
- An action completes `cost × 60 ÷ quota` units after the decision. Example: a character with quota=2 performing a cost=1 action needs 30 units (half a tick).
- `elapsed` is the number of units since this character was last asked; 0 the first time in an episode.
- The command-line runner and pysim run unthrottled: the simulation jumps straight to the next decision point. The editor host plays at 4 ticks per second.

## 5. hello: scene information

<!-- protocol-schema: hello -->
```jsonc
{
  "type": "hello",
  "protocol": "sim-protocol",
  "version": 5,
  "units_per_tick": 60,
  "scene": {  // complete initial scene, see below
    "format": "sim-scene",
    "version": 8,
    "uid": "a3b694c3-d1ee-47ea-a206-c85a54c1b710",
    "name": "仓库演示",
    "grid": {"columns": 10, "rows": 6, "cell_m": 1.0},
    "rule": {"type": "none"},
    "nodes": [
      {
        "id": "terrain_2",
        "type": "terrain",
        "parent": "staticEntity",
        "properties": {
          "name": "隔墙",
          "kind": "wall_preset",
          "cells": [[5, 0], [5, 1], [5, 3], [5, 4], [5, 5]],
          "collision_layer": 2,
          "collision_mask": 0,
          "independent_occupy": true,
          "can_be_destroyed": true,
          "destroy_quota_cost": 5
        }
      },
      {
        "id": "character",
        "type": "character",
        "parent": "dynamicEntity",
        "properties": {
          "name": "红方队员",
          "position": [1, 2],
          "faction": "red",
          "collision_layer": 2,
          "collision_mask": 0,
          "independent_occupy": true,
          "facing": "right",
          "vision_range": 5,
          "vision_angle": 90,
          "awareness_range": 1,
          "observation_level": "local",
          "action_priority": 1,
          "actions": [{"name": "up", "quota": 1}, {"name": "down", "quota": 1}, {"name": "left", "quota": 1}, {"name": "right", "quota": 1}, {"name": "wait", "quota": 1}, {"name": "pick", "quota": 1}],
          "quota": 1,
          "controller": "formatInput",
          "behavior": "",
          "route": [],
          "route_mode": "loop"
        }
      },
      {
        "id": "object",
        "type": "object",
        "parent": "staticEntity",
        "properties": {"name": "钥匙", "position": [3, 2], "collision_layer": 2, "collision_mask": 0, "can_be_destroyed": false, "destroy_quota_cost": 5, "can_be_picked": true, "custom_properties": []}
      }
    ]
  },
  "controlled": ["character"]  // ids of all formatInput characters, ascending Priority
}
```

`scene` is exactly the content of a scene file exported by the editor:

<!-- protocol-schema: scene -->
```jsonc
{
  "format": "sim-scene",
  "version": 8,
  "uid": "a3b694c3-d1ee-47ea-a206-c85a54c1b710",
  "name": "仓库演示",
  "grid": {"columns": 10, "rows": 6, "cell_m": 1.0},  // columns, rows, cell edge in metres
  "rule": {"type": "none"},  // map interaction rule, see below
  "nodes": [  // every object, in document order
    {
      "id": "terrain_2",
      "type": "terrain",
      "parent": "staticEntity",
      "properties": {
        "name": "隔墙",
        "kind": "wall_preset",
        "cells": [[5, 0], [5, 1], [5, 3], [5, 4], [5, 5]],
        "collision_layer": 2,
        "collision_mask": 0,
        "independent_occupy": true,
        "can_be_destroyed": true,
        "destroy_quota_cost": 5
      }
    },
    {
      "id": "character",
      "type": "character",
      "parent": "dynamicEntity",
      "properties": {
        "name": "红方队员",
        "position": [1, 2],
        "faction": "red",
        "collision_layer": 2,
        "collision_mask": 0,
        "independent_occupy": true,
        "facing": "right",
        "vision_range": 5,
        "vision_angle": 90,
        "awareness_range": 1,
        "observation_level": "local",
        "action_priority": 1,
        "actions": [{"name": "up", "quota": 1}, {"name": "down", "quota": 1}, {"name": "left", "quota": 1}, {"name": "right", "quota": 1}, {"name": "wait", "quota": 1}, {"name": "pick", "quota": 1}],
        "quota": 1,
        "controller": "formatInput",
        "behavior": "",
        "route": [],
        "route_mode": "loop"
      }
    },
    {
      "id": "object",
      "type": "object",
      "parent": "staticEntity",
      "properties": {"name": "钥匙", "position": [3, 2], "collision_layer": 2, "collision_mask": 0, "can_be_destroyed": false, "destroy_quota_cost": 5, "can_be_picked": true, "custom_properties": []}
    }
  ]
}
```

**Coordinates:** `[x, y]`, zero-based, x to the right, y downwards. `cells` is an array of cells sorted by y, then x.

**Identity:** every object has a stable `id`. All later messages refer to objects by id; `name` is only a display name.

**rule (map interaction rule):**

| rule | Meaning |
| --- | --- |
| `{"type":"none"}` | No adversarial rule |
| `{"type":"capture","catcher":"red"}` | Pursuit: the catcher faction chases, the other faction runs. Whenever either side moves or jumps into a cell held by the other, the runner is captured and eliminated |
| `{"type":"fps","health":4,"attack_quota":1,"attack_damage":1}` | Every character has health and an attack action; a character at 0 health is eliminated |

**Object types and properties (`nodes[].properties`):**

| type | parent | Properties | Notes |
| --- | --- | --- | --- |
| terrain | staticEntity | name, kind, cells; when kind is non-empty also collision_layer, collision_mask, independent_occupy, can_be_destroyed, destroy_quota_cost | Terrain cells. kind is ground_preset / floor_preset / wall_preset / entrance_preset; an empty kind means not loaded and not simulated |
| object | staticEntity | name, position, collision_layer, collision_mask, can_be_destroyed, destroy_quota_cost, can_be_picked, custom_properties | An item; never occupies a cell; can be picked up or destroyed |
| character | dynamicEntity | name, position, faction, collision_layer, collision_mask, independent_occupy, facing, vision_range, vision_angle, awareness_range, observation_level, action_priority, actions, quota, controller, behavior, route, route_mode | A character. controller is directInput / formatInput / behaviorTree |
| camera | dynamicEntity | name, position, faction, collision_layer, collision_mask, independent_occupy, can_be_destroyed, destroy_quota_cost, detection_action | A camera. detection_action is a looping list of frames, each `{"ticks":1,"cells":[[0,0]]}` |
| detection | semantic | name, cells, faction, collision_mask | A fixed detection zone for enemy entry and exit |
| area | semantic | name, cells, collision_mask | An area that detects every character entering or leaving |
| jump | semantic | name, start, end, quota_cost | A jump link: standing on start allows a jump to end |
| rule | rule | name, max_runs, when, conditions, actions | A scenario rule: when … if … do (open a door, close a door, emit a signal) |
| signalFormatOut | signal | name, fields | An outbound signal channel; fields is an ordered list of `{"key":"区域","value":"仓库"}` declarations |
| behaviorTree | behavior | name, root | A behaviour tree referenced by characters with controller=behaviorTree |

**Occupancy:** two objects block each other when both have `independent_occupy=true` and their `collision_layer` values share a bit. This applies to characters, cameras and loaded terrain; items never block. Value ranges for every property are in [场景格式](../scene_format.md#场景导出对外格式).

hello always contains the complete initial scene, including every character. How much of it a policy may use depends on the character's observation level; see section 13.

## 6. request: decision request

<!-- protocol-schema: request -->
```jsonc
{
  "type": "request",
  "episode": 1,  // episode number, starting at 1; +1 on every reset
  "time": 180,  // current time in units
  "world": {
    "events": [{"time": 180, "kind": "action", "actor": "character", "action": "pick", "success": true, "target": "object"}],  // every world event since the previous request, see section 8
    "state": {  // only when start had world_state=true, see section 9
      "characters": [{"id": "character", "exists": true, "position": [3, 2], "facing": "right", "carried": ["object"]}],
      "objects": [{"id": "object", "exists": false, "position": [3, 2]}],
      "cameras": [],
      "terrain": {"destroyed": [], "open": []}
    }
  },
  "agents": [  // formatInput characters that must decide now, ascending Priority
    {
      "character": "character",  // character id
      "elapsed": 60,  // units since this character was last asked
      "observation": {  // this character's observation, see section 7
        "time": 180,
        "self": {"id": "character", "faction": "red", "position": [3, 2], "facing": "right", "quota": 1, "carried": ["object"], "last_action": {"action": "pick", "success": true}},
        "visible_cells": [[5, 0], [2, 1], [3, 1], [4, 1], [5, 1], [2, 2], [3, 2], [4, 2], [5, 2], [6, 2], [7, 2], [8, 2], [2, 3], [3, 3], [4, 3], [5, 3], [5, 4]],
        "seen": {
          "characters": [],
          "objects": [],
          "cameras": [],
          "terrain": [
            {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 0], "blocked": true},
            {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 1], "blocked": true},
            {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 3], "blocked": true},
            {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 4], "blocked": true}
          ]
        },
        "actions": [
          {"name": "up", "cost": 1, "enabled": true},
          {"name": "down", "cost": 1, "enabled": true},
          {"name": "left", "cost": 1, "enabled": true},
          {"name": "right", "cost": 1, "enabled": true},
          {"name": "wait", "cost": 1, "enabled": true},
          {"name": "pick", "cost": 1, "enabled": false, "reason": "no_target"}
        ],
        "events": [{"time": 180, "kind": "action", "action": "pick", "success": true}]
      }
    }
  ]
}
```

- `agents` lists only the characters that **must decide now**. Characters still performing an action, and eliminated characters, are absent.
- In the first request of an episode `time` and `elapsed` are 0 and every present formatInput character is listed.
- The reply must give one action for each character in `agents`; see section 11.

## 7. observation: character information

A character's observation contains only what that character can perceive. The field order is fixed:

<!-- protocol-schema: localMapObservation -->
```jsonc
{
  "time": 180,
  "self": {  // under the fps rule there is an extra "health": 3 here
    "id": "character",
    "faction": "red",
    "position": [3, 2],
    "facing": "right",
    "quota": 1,
    "carried": ["object"],  // ids of carried items, in pick-up order
    "last_action": {"action": "pick", "success": true}  // {} before the first completed action
  },
  "visible_cells": [[5, 0], [2, 1], [3, 1], [4, 1], [5, 1], [2, 2], [3, 2], [4, 2], [5, 2], [6, 2], [7, 2], [8, 2], [2, 3], [3, 3], [4, 3], [5, 3], [5, 4]],  // cells currently in view, sorted by y, then x
  "seen": {
    "characters": [],  // other present characters in view
    "objects": [],  // items in view that still exist
    "cameras": [],  // cameras in view that still exist
    "terrain": [  // loaded terrain cells in view
      {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 0], "blocked": true},
      {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 1], "blocked": true},
      {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 3], "blocked": true},
      {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 4], "blocked": true}
    ]
  },
  // characters with observation_level=global also get a global field; see section 7.3 for the complete structure
  "actions": [  // the action list and availability right now
    {"name": "up", "cost": 1, "enabled": true},
    {"name": "down", "cost": 1, "enabled": true},
    {"name": "left", "cost": 1, "enabled": true},
    {"name": "right", "cost": 1, "enabled": true},
    {"name": "wait", "cost": 1, "enabled": true},
    {"name": "pick", "cost": 1, "enabled": false, "reason": "no_target"}
  ],
  "events": [{"time": 180, "kind": "action", "action": "pick", "success": true}]  // this character's own events since it was last asked
}
```

### 7.1 self

| Field | Meaning |
| --- | --- |
| id, faction | Character id; faction `red` / `blue`. Different factions are enemies |
| position, facing | Current cell `[x,y]`; facing `up` / `down` / `left` / `right` |
| quota | Action opportunities per tick |
| health | fps rule only: current health |
| carried | Array of carried item ids |
| last_action | The last completed action: `action`, `success`; on failure also `reason` and either `by` or `target` (section 12) |

### 7.2 seen: what is in view

<!-- protocol-schema: seen -->
```jsonc
{
  "characters": [
    // under the fps rule "health" follows facing
    {"id": "character_2", "faction": "blue", "position": [2,2], "facing": "up", "health": 3, "blocked": false}
  ],
  "objects": [
    {"id": "object", "position": [3,2]}
  ],
  "cameras": [
    {"id": "camera", "faction": "blue", "position": [9,0], "frame": 0, "blocked": false}
  ],
  "terrain": [
    {"terrain": "terrain",   "kind": "ground_preset",   "cell": [5,2], "blocked": false},
    {"terrain": "terrain_3", "kind": "entrance_preset", "cell": [5,2], "blocked": true}
  ]
}
```

- `characters` excludes the observer itself and eliminated characters; allies are listed too.
- `cameras[].frame` is the index of the current detection frame, starting at 0.
- Each `terrain` entry is one cell: `terrain` is the id of the owning terrain object, and one cell may hold several layers (for example ground plus a door). Destroyed cells no longer appear; an opened door still appears but with `blocked=false`.
- `blocked` says whether the thing blocks the movement of **this observer**.

The field of view follows from the character's `vision_range`, `vision_angle`, `awareness_range` and the occluding terrain; the algorithm is in [视野计算](../scene_format.md#视野计算). External programs normally just use `visible_cells`.

### 7.3 global: global information (global level only)

<!-- protocol-schema: global -->
```jsonc
{
  "characters": [   // all other present characters; under the fps rule "health" follows carried
    {"id": "character_2", "faction": "blue", "position": [2,2], "facing": "up", "carried": [], "blocked": false}
  ],
  "objects": [{"id": "object", "position": [3,2]}],
  "cameras": [{"id": "camera", "faction": "blue", "position": [9,0], "frame": 0, "blocked": false}],
  "terrain": {"destroyed": [], "open": [{"terrain": "terrain_3", "cell": [5,2]}]}
}
```

`global` ignores the field of view but excludes the observer, eliminated characters and removed items / cameras. `global.terrain` holds the changes relative to the initial scene: destroyed cells and doors that are currently open.

### 7.4 actions: action list and availability

<!-- protocol-schema: availableActions -->
```jsonc
[
  {"name": "up",      "cost": 1, "enabled": true},
  {"name": "down",    "cost": 1, "enabled": true},
  {"name": "left",    "cost": 1, "enabled": true},
  {"name": "right",   "cost": 1, "enabled": true},
  {"name": "wait",    "cost": 1, "enabled": true},
  {"name": "pick",    "cost": 1, "enabled": false, "reason": "no_target"},
  {"name": "destroy", "cost": 0, "enabled": false, "reason": "no_target"},
  {"name": "jump",    "cost": 2, "enabled": true},
  {"name": "attack",  "cost": 1, "enabled": true}        // fps rule only
]
```

- The list holds the actions registered in the character's Action bar, always in the order up, down, left, right, wait, pick, destroy, jump; the fps rule appends attack. Actions the character does not have are absent.
- Only actions with `enabled=true` may be chosen. With `enabled=false` a `reason` is given: `no_target`, or `not_on_jump` (not standing on a jump start).
- `cost` is the duration in opportunities. destroy / jump have `cost=0` when there is no target.
- Listed directions and wait are always enabled. A move into a blocked cell or off the grid can still be submitted; it is judged a failure when it completes.

### 7.5 events: the character's own events

<!-- protocol-schema: ownEvents -->
```jsonc
[
  {"time": 360, "kind": "action", "action": "right", "success": true},
  {"time": 360, "kind": "enter", "source": "camera"}
]
```

Only three kinds, in order of occurrence:

| kind | Fields | Meaning |
| --- | --- | --- |
| action | action, success; on failure reason and either by or target | The character completed an action |
| enter | source | The character entered the detection range of an enemy camera / detection; source is the detector's id |
| exit | source | The character left a detection range |

Rules, signals, areas and eliminations never appear here; they are only in `world.events`.

## 8. world.events: event information

`world.events` is the global event stream: every character's actions, detections, rules, signals and eliminations, in the order they actually happened. Each entry starts with `time` and `kind`, followed by the fields in the order of this table.

<!-- protocol-schema: worldEvents -->
```jsonc
[
  {"time": 180, "kind": "action", "actor": "character", "action": "pick", "success": true, "target": "object"},
  {"time": 180, "kind": "rule",   "actor": "character", "source": "rule_1", "cause": "picked_up"},
  {"time": 180, "kind": "open",   "actor": "character", "source": "terrain_3", "rule": "rule_1"}
]
```

| kind | Fields | Meaning |
| --- | --- | --- |
| action | actor, action, success; on failure reason and by (if any); pick / destroy / jump / attack add target; destroying terrain also adds cell | Any character completed an action, behaviour-tree characters included |
| enter, exit | actor, source | A character entered / left the detection range of an enemy camera or detection |
| area_enter, area_exit | actor, source | A character entered / left an area |
| rule | actor, source, cause | Rule source fired; cause is the trigger type: picked_up, destroyed, enemy_enter, enemy_exit, area_enter, area_exit, eliminated, every |
| open | actor, source, rule | A rule opened terrain source (a door) |
| close | actor, source, rule, success; on failure by | A rule closed terrain; it fails while something occupies it, and by is the blocker |
| signal | actor, source, rule, name, fields | A rule emitted a signal on an outbound channel |
| eliminated | actor, by, cause | actor was eliminated; by is the character responsible; cause is `capture` or `health` |
| drop | actor, source | The eliminated actor dropped item source |

Real examples:

<!-- protocol-schema: worldEvent -->
```jsonc
// Entering a monitored zone triggers the alarm rule, which emits a signal
{"time": 360, "kind": "enter",  "actor": "character", "source": "camera"}
{"time": 360, "kind": "rule",   "actor": "character", "source": "rule_2", "cause": "enemy_enter"}
{"time": 360, "kind": "signal", "actor": "character", "source": "signalFormatOut", "rule": "rule_2",
 "name": "警报", "fields": [{"key": "区域", "value": "东侧仓库"}, {"key": "等级", "value": "高"}]}

// fps: both sides attack, then the opponent is eliminated
{"time": 180, "kind": "action", "actor": "character",   "action": "attack", "success": true, "target": "character_2"}
{"time": 180, "kind": "action", "actor": "character_2", "action": "attack", "success": true, "target": "character"}
{"time": 180, "kind": "eliminated", "actor": "character_2", "by": "character", "cause": "health"}

// A failed move
{"time": 360, "kind": "action", "actor": "character", "action": "left", "success": false, "reason": "out_of_grid"}
```

**Cursors (nothing repeated, nothing lost):**

- `world.events` covers every world event **since the previous request**. The first request of an episode includes the events produced by initialisation at tick 0.
- `observation.events` covers that character's own events **since it was last asked**.
- When characters decide at different times, several requests may pass between two decisions of the same character. To accumulate events per character (for a reward, say), the external program must add up the `world.events` of those requests itself.
- `observe` moves no cursor.

**signal is the channel meant for external programs:** scenario authors use rules to emit a signal at chosen moments (entering an area, picking up an item, every N ticks, …). The keys and order of `fields` match the channel's declaration in `hello.scene`, and all values are text. Use it to deliver custom events such as "goal reached" or "score". For an every rule with no triggering character, `actor` is an empty string.

## 9. world.state: complete world state (optional)

With `world_state=true` in `start`, the `world` of every request also carries `state`, the global ground truth unrestricted by any field of view:

<!-- protocol-schema: worldState -->
```jsonc
{
  "characters": [   // every character, eliminated ones included; under the fps rule "health" follows carried
    {"id": "character",   "exists": true,  "position": [1,2], "facing": "up", "carried": [], "health": 1},
    {"id": "character_2", "exists": false, "position": [2,2], "facing": "up", "carried": [], "health": 0}
  ],
  "objects": [{"id": "object", "exists": false, "position": [3,2]}],   // exists=false: picked up or destroyed
  "cameras": [{"id": "camera", "exists": true, "frame": 0}],
  "terrain": {"destroyed": [], "open": [{"terrain": "terrain_3", "cell": [5,2]}]}
}
```

An eliminated character keeps its last position and facing with `exists=false`, and its `carried` is empty because the items were dropped. The global information in `world` is meant for computing rewards or feeding a centralised critic; set `world_state=false` for smaller messages when it is not needed.

## 10. ended, the observe reply, and error

### ended: the episode is over

<!-- protocol-schema: ended -->
```jsonc
{"type": "ended", "episode": 1, "time": 360, "reason": "client"}

{
  "type": "ended",
  "episode": 1,
  "time": 300,
  "reason": "eliminated",
  "world": {
    "events": [
      {"time": 300, "kind": "action", "actor": "character", "action": "wait", "success": true},
      {"time": 300, "kind": "action", "actor": "character_2", "action": "attack", "success": true, "target": "character"},
      {"time": 300, "kind": "eliminated", "actor": "character", "by": "character_2", "cause": "health"}
    ],
    "state": {  // state only with world_state=true
      "characters": [
        {"id": "character", "exists": false, "position": [1, 2], "facing": "up", "carried": [], "health": 0},
        {"id": "character_2", "exists": true, "position": [2, 2], "facing": "up", "carried": [], "health": 3}
      ],
      "objects": [],
      "cameras": [],
      "terrain": {"destroyed": [], "open": []}
    }
  }
}
```

| reason | Trigger | Afterwards |
| --- | --- | --- |
| client | The external program sent end or close (or 「结束 / 关闭」 was pressed on the panel) | After end: reset or close |
| eliminated | Every formatInput character has been eliminated. Carries `world`, whose events run from the previous request, so the final instant is not lost | reset or close |
| editor | The user pressed 「结束」 (End) in the editor, switched maps or closed the project | The connection is closed next |

**The simulation ends an episode on its own only when every formatInput character is eliminated.** Any other end condition (goal reached, time limit, all opponents down, …) is decided by the external program, which then sends `end` or `reset`. The simulation computes neither rewards nor winners.

### observation: reply to observe

<!-- protocol-schema: observation -->
```json
{
  "type": "observation",
  "agents": [
    {
      "character": "character_2",
      "observation": {
        "time": 0,
        "self": {"id": "character_2", "faction": "blue", "position": [2, 2], "facing": "up", "quota": 1, "health": 3, "carried": [], "last_action": {}},
        "visible_cells": [[0, 0], [1, 0], [2, 0], [3, 0], [4, 0], [0, 1], [1, 1], [2, 1], [3, 1], [4, 1], [0, 2], [1, 2], [2, 2], [3, 2], [4, 2], [0, 3], [1, 3], [2, 3], [3, 3], [4, 3], [0, 4], [1, 4], [2, 4], [3, 4], [4, 4]],
        "seen": {"characters": [{"id": "character", "faction": "red", "position": [1, 2], "facing": "up", "health": 3, "blocked": false}], "objects": [], "cameras": [], "terrain": []},
        "actions": [
          {"name": "up", "cost": 1, "enabled": true},
          {"name": "down", "cost": 1, "enabled": true},
          {"name": "left", "cost": 1, "enabled": true},
          {"name": "right", "cost": 1, "enabled": true},
          {"name": "wait", "cost": 1, "enabled": true},
          {"name": "pick", "cost": 1, "enabled": false, "reason": "no_target"},
          {"name": "destroy", "cost": 0, "enabled": false, "reason": "no_target"},
          {"name": "jump", "cost": 0, "enabled": false, "reason": "not_on_jump"},
          {"name": "attack", "cost": 1, "enabled": true}
        ],
        "events": []
      }
    }
  ]
}
```

Entries follow the order of the query; each `observation` has the structure of section 7, without `elapsed`.

### error: a message was rejected

<!-- protocol-schema: error -->
```jsonc
{"type": "error", "code": "invalid_action", "message": "Action is currently unavailable.",
 "character": "character", "action": "attack", "reason": "unavailable"}
```

Programs should test `code` and the extra fields and never parse `message`, a fixed English explanation for humans.

| code | Trigger | Extra fields |
| --- | --- | --- |
| malformed_json | Invalid JSON, duplicate keys or invalid UTF-8 | — |
| unknown_type | type is not one of the six client messages | — |
| invalid_message | Not an object, type missing, a field missing / mistyped / unknown, a repeated character in observe, or a second start | — |
| not_started | actions, observe, end or reset before start | — |
| not_waiting | actions or observe while no request is pending; also actions while the editor is paused | — |
| missing_actions | The characters in actions are not exactly those of the current request | — |
| unknown_character | actions / observe names a character that does not exist | character |
| eliminated | observe queried an eliminated character | character |
| invalid_action | The action is not in the character's list (reason=not_listed) or is currently unavailable (reason=unavailable) | character, action, reason |
| episode_ended | Anything other than reset / close after the episode ended | — |
| busy | Another external program is already connected; sent by the panel, which then closes the connection | — |

**State after an error:** a rejected message consumes no time, moves no event cursor and is never applied in part. The original request is still pending; send one complete, valid actions message again.

## 11. What the external program must send

Every client message must contain exactly the fields listed, no more and no fewer.

| type | Required fields | Example | Effect |
| --- | --- | --- | --- |
| start | world_state: boolean | `{"type":"start","world_state":false}` | Starts episode 1; the first request follows at once. true adds `world.state` to every later request |
| actions | actions: object, character id → action name | `{"type":"actions","actions":{"character":"right"}}` | Answers the current request, see below |
| observe | characters: array of character ids, no duplicates | `{"type":"observe","characters":["character_2"]}` | Replies with an observation; any present character may be queried, including non-formatInput ones |
| end | none | `{"type":"end"}` | Ends the current episode; the reply is ended (client) |
| reset | none | `{"type":"reset"}` | Starts a new episode from the initial scene, episode +1, first request follows at once; keeps the world_state choice made at start |
| close | none | `{"type":"close"}` | Ends the session. During an episode ended (client) is sent first, then the connection closes |

**Rules for actions:**

1. The key set must be **exactly** the set of `agents[].character` of the current request: none missing, none extra. Key order does not matter.
2. Every value must be the name of an action with `enabled=true` in that character's `observation.actions`.
3. The message is accepted only if every character's action is valid; one invalid entry rejects the whole message and no character moves.
4. There is no acknowledgement. The simulation advances to the next decision point and sends the next request or ended.

Example with several characters:

<!-- protocol-schema: actions -->
```jsonc
// request.agents lists red_0 and red_1
{"type": "actions", "actions": {"red_0": "up", "red_1": "attack"}}
```

## 12. Action semantics at a glance

Submitting an action only records an intent; the world does not change yet. The action completes `cost × 60 ÷ quota` units later, and its outcome is decided then. A running action cannot be cancelled or replaced, and a failed action still consumes its full duration.

| Action | Enabled when | cost comes from | Effect on completion | Failure reason |
| --- | --- | --- | --- | --- |
| up / down / left / right | Always | The quota of the character's action row | Turn that way and advance one cell; on failure only turn | `out_of_grid`; `blocked` (with `by`) |
| wait | Always | The action row's quota | Nothing | — |
| pick | A pickable item is underfoot | The action row's quota | The item leaves the map and its id joins `carried` | `target_missing` (someone else took or destroyed it; with `target`) |
| destroy | A destroyable target is in the cell ahead; cameras first, then items, then terrain cells | The target's destroy_quota_cost | The target is removed; for terrain only that cell | `target_missing` |
| jump | Standing on the start of a jump | That jump's quota_cost | Move to end, facing unchanged | `destination_blocked` (end occupied; with `by`) |
| attack | fps only; a present enemy is in view | rule.attack_quota | The nearest enemy, locked at decision time, loses attack_damage health | `target_missing` (the target was eliminated first) |

- **Resolution order within one instant:** by the characters' Priority (`action_priority`, 1 first), one at a time. When two characters go for the same cell, the lower Priority enters first.
- **Targets are locked at decision time:** the target of pick, destroy, jump and attack is fixed on submission and never re-selected on completion.
- **Elimination:** under capture a caught character is eliminated at once; under fps, characters at 0 health are eliminated together after all actions of that instant have resolved. Eliminated characters no longer act, occupy cells or get seen, and the items they carried drop where they stood.

Full rules: [行动约定](../scene_format.md#行动约定) and [地图交互规则](../interaction_rules.md).

## 13. Observation levels: what a policy may use

Every character has an `observation_level` that defines which information its policy **may use**. The simulation trims each observation accordingly, but hello always carries the full scene, so the external program has to respect this boundary itself.

| Level | May use |
| --- | --- |
| local (default) | Public information (`scene.rule`, grid size), its own static properties, and its own observation each time |
| map | The above plus the initial map in `hello.scene`, excluding every other character |
| global | The above plus the `global` field of each observation |

`world.events`, `world.state` and the full content of `hello.scene` belong to no character's observation; they are for computing rewards or for a centralised critic during training.

## 14. Differences between simulation processes, and panel behaviour

The message format is the same everywhere. Only pacing and lifecycle differ.

| | Command-line runner / `pysim connect` | Editor host |
| --- | --- | --- |
| Speed | Unthrottled; jumps to the next decision point | 4 ticks per second, frozen while waiting for input |
| After end | The connection stays; reset starts another episode | The editor ends the run and disconnects; press 「运行」 (Run) in the editor to run again |
| After ended (eliminated) | The connection stays; reset is allowed | The editor ends the run and disconnects |
| After close | The simulation process exits and the panel closes the external connection | Same: the run ends and the connection closes |
| Pause | None | While paused, actions is rejected with `not_waiting`; resend after resuming. observe, end, reset and close still work |
| directInput characters | Wait in place | The user enters their actions in the editor; time advances only when every input is in |
| User abort | Killing the process drops the connection | ended (editor) is sent, then the connection closes; before start it has episode=0, time=0 |

**Behaviour added by the panel:**

- **A repeated start is absorbed:** once the session has started (for example someone pressed 「开始」 (Start) on the panel first), a start from the external program is neither forwarded nor answered, and its `world_state` has no effect. The external program will not receive the request that is currently pending; someone must forward the request marked 「当前待回复」 (currently pending) by hand on the panel, after which later messages are forwarded automatically. To avoid this, connect before the session starts and let the external program send start itself.
- **Only later messages are forwarded:** after switching to 「外部程序」 mode, or right after connecting, the panel does not replay earlier kernel output. Only hello is delivered on connect.
- **External program disconnects:** the simulation keeps waiting, and the next external program to connect receives only hello.
- **Simulation disconnects:** the panel handles the last output and then closes the external program's connection.
- **Preflight notes:** the panel marks messages that are certain to be rejected as 「预计被拒」 (expected rejection). This affects the panel display only; the message is forwarded as usual.

## 15. A minimal client

Python standard library only. It picks random enabled actions, counts signals from the events and plays two episodes. Use it with the command-line runner or `pysim connect`, with the panel in external program mode.

```python
import json
import random
import socket

MAX_TIME = 20 * 60          # at most 20 ticks per episode; the time limit is the external program's own


def main(port=5578, episodes=2):
    with socket.create_connection(("127.0.0.1", port)) as sock, sock.makefile("rwb") as stream:
        def send(message):
            stream.write((json.dumps(message, ensure_ascii=False) + "\n").encode("utf-8"))
            stream.flush()

        def receive():
            line = stream.readline()
            if not line:
                raise ConnectionError("connection closed")
            message = json.loads(line)
            if message["type"] == "error":
                raise RuntimeError(f"{message['code']}: {message['message']}")
            return message

        hello = receive()
        assert hello["type"] == "hello" and hello["protocol"] == "sim-protocol" and hello["version"] == 5
        print("scene", hello["scene"]["name"], "controlled", hello["controlled"])

        send({"type": "start", "world_state": False})
        message = receive()                                   # the first request
        for episode in range(episodes):
            signals = 0
            while message["type"] == "request" and message["time"] < MAX_TIME:
                actions = {}
                for agent in message["agents"]:               # cover exactly the characters that must decide
                    enabled = [row["name"] for row in agent["observation"]["actions"] if row["enabled"]]
                    actions[agent["character"]] = random.choice(enabled)
                send({"type": "actions", "actions": actions})
                message = receive()                           # the next request, or ended
                events = message.get("world", {}).get("events", [])
                signals += sum(event["kind"] == "signal" for event in events)
            print("episode", message["episode"], "ended at tick", message["time"] / 60, "signals", signals)
            if episode + 1 < episodes:
                send({"type": "reset"})                       # first request of the new episode
                message = receive()
        send({"type": "close"})
        while stream.readline():                              # read to EOF before closing
            pass


if __name__ == "__main__":
    main()
```

[tools/sim_client_example.py](../../tools/sim_client_example.py) in the repository is another runnable example. For starting the panel and a simulation process, see the [user guide](usage.en.md#7-common-workflows).

## 16. What to know when using this for reinforcement learning

1. **Rewards and termination are defined by the external program.** The simulation computes no reward and ends an episode on its own only when every controlled character is eliminated. Compute rewards from `world.events` (action results, eliminations, signals, …) or `world.state`; decide goal-reached or time-limit termination yourself and send `reset`.
2. **The simulation is deterministic.** There is no random number anywhere: the same scene and the same action sequence produce byte-identical messages. Every episode starts from the same initial state, so exploration comes only from the policy's own randomness.
3. **Decision intervals vary.** Characters differ in quota and actions differ in cost, so the time between two decisions of a character is not constant; `elapsed` gives the interval.
4. **Characters are not synchronised.** A request lists only the characters due at that instant; mind the cursor rules of section 8 when accumulating rewards per character.
5. **The action mask is provided.** `observation.actions[].enabled` is the legal-action mask; choosing a disabled action rejects the whole message.
6. **Observation sizes vary.** The lengths of `visible_cells` and `seen` change with the view, so encode them into a fixed shape yourself (for example as channels laid out on the grid).
7. **Speed.** The command-line runner and `pysim connect` are unthrottled and suited to training; the editor plays at 4 ticks per second and is suited to watching. The two kernels agree byte for byte, so you can train on pysim and verify on Godot.
8. **The other route for batch training.** Skip the panel and TCP and use the batch environment of `pysim.rl` inside the Python process; see [Python 仿真](../python_sim.md#pytorch-适配与批量环境).

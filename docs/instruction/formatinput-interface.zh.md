# formatInput 信息接口规范（sim-protocol v5）

[English](formatinput-interface.en.md) · [使用说明](usage.zh.md) · [文档导航](../README.md)

本文写给外部程序的作者：场景里 Controller 为 formatInput 的角色由外部程序决策，这里说明外部程序何时收到什么、应该回复什么，以及每类 JSON 的样子。

- **版本：** 协议 `sim-protocol` 版本 5；场景信息是 `sim-scene` 版本 8。
- **正式定义：** 字段与顺序以[仿真外部协议 v5](../sim_protocol.md)为准，自动测试会逐字节核对实现与它一致。本文与它不一致时，以它为准。
- **两种内核一致：** Godot 内核和 Python 内核（pysim）输出的每个字节都相同，外部程序不需要区分对面是谁。
- **示例来源：** 完整消息与结构片段都给出可校验的 JSON，不在代码块中省略字段；`jsonc` 块的注释只用于解释。线上格式是紧凑的单行 JSON。

## 1. 连接与分帧

```
仿真进程 ──(仿真端口 5577)──► 面板中间件 ◄──(外部程序端口 5578)── 外部程序
```

- **连哪里：** 外部程序作为 TCP 客户端连接面板的外部程序端口，默认 `127.0.0.1:5578`，实际端口以面板网页上显示的为准。不要连 5577，那是仿真进程接入用的。
- **模式：** 面板要处于「外部程序」模式（网页上切换，或启动时加 `--mode external`）。「人工输入」模式下，外部程序发的消息只被记录、不转给仿真，也收不到 request。
- **一次一个：** 面板同时只服务一个外部程序。多余的连接收到 `{"type":"error","code":"busy","message":"A client is already connected."}` 后被关闭。
- **分帧：** 每条消息是一个 UTF-8 JSON 对象，占一行，以 LF（`\n`）结尾，CRLF 也可以。服务端每条消息也恰好一行。
- **严格解析：** 非法 JSON、重复键、缺字段、类型不对、多余字段都会被拒绝并回 error。
- **没有超时和心跳：** 仿真等待回复时不限时间，外部程序可以慢慢算。
- **关闭连接：** 想收到最后的回复，就保持连接继续读。只关闭写方向（半关闭）会被当成断开。发 `close` 后应一直读到 EOF 再关闭。

### 机器可读规范

[JSON Schema 2020-12](../sim_protocol.schema.json) 描述当前 v5 的完整消息结构；字段顺序、编码和兼容策略见[正式协议](../sim_protocol.md#机器可读规范与兼容策略)。hello.scene 只检查格式与版本，完整导出仍按场景格式校验。Schema 中对象的严格字段集合用于实现与文档的一致性测试；外部程序仍应按兼容策略忽略服务端的未来新增字段。

在仓库根目录执行 `uv sync --project pysim --locked` 后，开发环境包含测试用的 jsonschema；它不是 pysim 的运行依赖。离线校验示例（server_line 是已收到的一条消息）：

```python
import json
from pathlib import Path
from jsonschema import Draft202012Validator

schema = json.loads(Path("docs/sim_protocol.schema.json").read_text(encoding="utf-8"))
Draft202012Validator.check_schema(schema)
validator = Draft202012Validator(schema)
validator.validate(json.loads(server_line))
```

Schema 不检查原始行编码、重复键、键顺序或会话中的引用关系；这些边界与语义仍按协议处理。详见 [jsonschema 校验接口](https://python-jsonschema.readthedocs.io/en/stable/validate/)。

### 解析与性能

服务端保证输出标准 JSON，普通收发直接用标准库 `json.loads`，先检查完整行、顶层对象、已知 type，并把 error 作为拒绝处理。无需在每次决策中调用 Schema 校验，也无需使用纯 Python 严格解析器。world_state=true 会附上全局状态，增加消息大小与处理成本；只需要角色观测和世界事件时可设为 false。

参考吞吐（空闲的 Apple M5，标准库 JSON 客户端，world_state=true）：

| 仿真进程 | 场景 | 经面板 ×1 | ×4 合计 | ×8 合计 |
| --- | --- | ---: | ---: | ---: |
| pysim | key-door | 约 3,635 | 约 10,453 | 约 13,674 |
| pysim | fps | 约 3,547 | 约 10,125 | 约 13,337 |
| Godot 运行器 | key-door | 约 1,891 | — | — |
| Godot 运行器 | fps | 约 2,018 | — | — |

单位为每秒决策次数。每套有独立的面板、仿真进程和空闲端口，客户端每个连接一个线程；数值包含 JSON 往返，但没有策略网络。测量方法见[传输性能](../python_sim.md#传输性能)。进程内的批量训练用 BatchEnv，不经过面板。

## 2. 交互时序：何时输出、何时输入

```
外部程序                              面板 / 仿真
   │── TCP 连接 ───────────────────────►│
   │◄── hello ──────────────────────────│  连上即收到；仿真还没接入时，等它接入后收到
   │── start {world_state} ────────────►│
   │◄── request（回合 1，time 0）────────│  决策时刻 ①
   │── actions ────────────────────────►│  恰好覆盖 request.agents 的全部角色
   │        （仿真推进到下一个决策时刻，不回确认）
   │◄── request（time 60）──────────────│  决策时刻 ②
   │        ……
   │◄── ended（reason=eliminated）──────│  全部 formatInput 角色出局时自动发出
   │── reset ──────────────────────────►│
   │◄── request（回合 2，time 0）────────│
   │── close ──────────────────────────►│
   │◄── ended（reason=client）──────────│  回合进行中才有
   │◄── EOF ────────────────────────────│
```

**什么时候会收到 request：** 回合开始时，以及之后每当至少一个 formatInput 角色完成了上一个动作、需要新动作时。同一时刻需要决策的角色合成一条 request。每个决策时刻的 request 只发一次，仿真随后一直等待回复。

| 外部程序所处状态 | 会收到 | 可以发送 |
| --- | --- | --- |
| 已连接，还没 start | hello | start、close |
| 有待回复的 request | — | actions、observe、end、reset、close |
| 已回复，下一条 request 还没到 | request 或 ended | end、reset、close。此时发 actions / observe 会得到 `not_waiting` |
| 回合已结束（收到 ended） | — | reset、close |

**要点：**

1. 有效的 actions 没有单独的确认，下一条 request（或 ended）就是结果。
2. 收到下一条 request 之后再回复，不要提前连发 actions。
3. actions 不带请求编号，它总是作用于仿真当前待回复的那条 request。

## 3. 消息一览

| 方向      | type          | 作用                                | 出现时机                       |
| ------- | ------------- | --------------------------------- | -------------------------- |
| 仿真 → 外部 | `hello`       | **场景信息：** 完整初始场景和受控角色列表           | 每次连接一次                     |
| 仿真 → 外部 | `request`     | **决策请求：** 世界事件、可选的世界状态、每个待决策角色的观测 | 每个决策时刻一次                   |
| 仿真 → 外部 | `observation` | `observe` 的回复：指定角色的当前观测           | 每次 observe 一次              |
| 仿真 → 外部 | `ended`       | 回合结束                              | end、close、全部受控角色出局、编辑器结束运行 |
| 仿真 → 外部 | `error`       | 上一条消息被拒绝                          | 消息不合法或不合时机                 |
| 外部 → 仿真 | `start`       | 开始第 1 回合                          | 收到 hello 之后，一次             |
| 外部 → 仿真 | `actions`     | 为当前 request 的全部角色各选一个动作           | 每条 request 一次              |
| 外部 → 仿真 | `observe`     | 查询任意角色的当前观测，不推进仿真                 | 有待回复的 request 时            |
| 外部 → 仿真 | `end`         | 结束当前回合                            | 回合进行中                      |
| 外部 → 仿真 | `reset`       | 丢弃当前回合，从初始场景开始新回合                 | start 之后任何时候               |
| 外部 → 仿真 | `close`       | 结束会话                              | 任何时候                       |

信息按内容分四类，下文分节说明：

- **场景信息：** `hello.scene`，只在连接时给一次（第 5 节）。
- **角色信息：** 每个角色自己的观测 `observation`（第 7 节）。
- **事件信息：** 全局的 `world.events` 和角色自己的 `observation.events`（第 8 节）。
- **世界状态：** 可选的 `world.state`，全局真值（第 9 节）。

## 4. 时间与单位

- 所有 `time`、`elapsed` 都是整数单位，**每 tick 60 单位**（`hello.units_per_tick`）。`time` 从本回合开始计。
- 角色的 `quota` 是每 tick 的行动机会数（1–5）。动作的 `cost` 是它消耗的机会数。
- 一个动作从决策到完成经过 `cost × 60 ÷ quota` 单位。例：quota=2 的角色做 cost=1 的动作，需要 30 单位（半个 tick）。
- `elapsed` 是该角色距离上一次被请求经过的单位数，回合第一次为 0。
- 命令行运行器和 pysim 不限速：仿真直接跳到下一个决策时刻。编辑器宿主按每秒 4 tick 播放。

## 5. hello：场景信息

<!-- protocol-schema: hello -->
```jsonc
{
  "type": "hello",
  "protocol": "sim-protocol",
  "version": 5,
  "units_per_tick": 60,
  "scene": {  // 完整初始场景，结构见下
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
  "controlled": ["character"]  // 全部 formatInput 角色的 id，按 Priority 升序
}
```

`scene` 就是编辑器导出的场景文件内容：

<!-- protocol-schema: scene -->
```jsonc
{
  "format": "sim-scene",
  "version": 8,
  "uid": "a3b694c3-d1ee-47ea-a206-c85a54c1b710",
  "name": "仓库演示",
  "grid": {"columns": 10, "rows": 6, "cell_m": 1.0},  // 列数、行数、格子边长（米）
  "rule": {"type": "none"},  // 地图交互规则，见下
  "nodes": [  // 全部对象，按文档顺序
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

**坐标：** `[x, y]` 从 0 开始，x 向右，y 向下。`cells` 是格子数组，按 y、x 排序。

**身份：** 每个对象有稳定的 `id`。之后所有消息都用 id 指代对象，`name` 只是显示名称。

**rule（地图交互规则）：**

| rule | 含义 |
| --- | --- |
| `{"type":"none"}` | 没有对抗规则 |
| `{"type":"capture","catcher":"red"}` | 追逃：catcher 阵营是捕方，另一阵营是逃方。任一方因移动或 jump 撞进对方所在的格子，逃方即被抓并出局 |
| `{"type":"fps","health":4,"attack_quota":1,"attack_damage":1}` | 每个角色有 health 和 attack 动作；health 降到 0 出局 |

**对象类型与属性（`nodes[].properties`）：**

| type | parent | 属性 | 说明 |
| --- | --- | --- | --- |
| terrain | staticEntity | name、kind、cells；kind 非空时另有 collision_layer、collision_mask、independent_occupy、can_be_destroyed、destroy_quota_cost | 地形格。kind 为 ground_preset / floor_preset / wall_preset / entrance_preset；kind 为空表示未加载，不参与仿真 |
| object | staticEntity | name、position、collision_layer、collision_mask、can_be_destroyed、destroy_quota_cost、can_be_picked、custom_properties | 物品，不占位；可被拾取或摧毁 |
| character | dynamicEntity | name、position、faction、collision_layer、collision_mask、independent_occupy、facing、vision_range、vision_angle、awareness_range、observation_level、action_priority、actions、quota、controller、behavior、route、route_mode | 角色。controller 为 directInput / formatInput / behaviorTree |
| camera | dynamicEntity | name、position、faction、collision_layer、collision_mask、independent_occupy、can_be_destroyed、destroy_quota_cost、detection_action | 摄像头。detection_action 是循环播放的帧，每帧 `{"ticks":1,"cells":[[0,0]]}` |
| detection | semantic | name、cells、faction、collision_mask | 固定检测区，检测敌方进出 |
| area | semantic | name、cells、collision_mask | 区域，检测所有角色进出 |
| jump | semantic | name、start、end、quota_cost | 跳点：站在 start 可以 jump 到 end |
| rule | rule | name、max_runs、when、conditions、actions | 场景规则：当…如果…执行（开门、关门、发信号） |
| signalFormatOut | signal | name、fields | 对外信号通道，fields 是有序的 `{"key":"区域","value":"仓库"}` 声明 |
| behaviorTree | behavior | name、root | 行为树，供 controller=behaviorTree 的角色引用 |

**占位规则：** 两个对象都 `independent_occupy=true`，且 `collision_layer` 按位与非零时互相阻挡。这适用于角色、camera 和已加载地形；物品不占位。每个属性的取值范围见[场景格式](../scene_format.md#场景导出对外格式)。

hello 给的是完整初始场景，包含所有角色。按角色的观测等级，策略可以使用其中多少内容，见第 13 节。

## 6. request：决策请求

<!-- protocol-schema: request -->
```jsonc
{
  "type": "request",
  "episode": 1,  // 回合号，从 1 开始；每次 reset 加 1
  "time": 180,  // 当前时刻（单位）
  "world": {
    "events": [{"time": 180, "kind": "action", "actor": "character", "action": "pick", "success": true, "target": "object"}],  // 自上一条 request 以来的全部世界事件，见第 8 节
    "state": {  // 仅当 start 的 world_state=true 时出现，见第 9 节
      "characters": [{"id": "character", "exists": true, "position": [3, 2], "facing": "right", "carried": ["object"]}],
      "objects": [{"id": "object", "exists": false, "position": [3, 2]}],
      "cameras": [],
      "terrain": {"destroyed": [], "open": []}
    }
  },
  "agents": [  // 本时刻需要决策的 formatInput 角色，按 Priority 升序
    {
      "character": "character",  // 角色 id
      "elapsed": 60,  // 距该角色上一次被请求经过的单位
      "observation": {  // 该角色的观测，见第 7 节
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

- `agents` 只包含**此刻需要决策**的角色。动作还没做完的角色、已出局的角色不在其中。
- 回合第一条 request 的 `time`、`elapsed` 都是 0，包含全部在场的 formatInput 角色。
- 回复必须为 `agents` 里的每个角色各给一个动作，见第 11 节。

## 7. observation：角色信息

每个角色的观测只包含它自己能感知的内容。字段顺序固定：

<!-- protocol-schema: localMapObservation -->
```jsonc
{
  "time": 180,
  "self": {  // fps 规则下这里多一个 "health": 3
    "id": "character",
    "faction": "red",
    "position": [3, 2],
    "facing": "right",
    "quota": 1,
    "carried": ["object"],  // 携带物品的 id，按拾取顺序
    "last_action": {"action": "pick", "success": true}  // 还没有完成过动作时为 {}
  },
  "visible_cells": [[5, 0], [2, 1], [3, 1], [4, 1], [5, 1], [2, 2], [3, 2], [4, 2], [5, 2], [6, 2], [7, 2], [8, 2], [2, 3], [3, 3], [4, 3], [5, 3], [5, 4]],  // 当前视野内的格子，按 y、x 排序
  "seen": {
    "characters": [],  // 视野内的其他在场角色
    "objects": [],  // 视野内仍存在的物品
    "cameras": [],  // 视野内仍存在的 camera
    "terrain": [  // 视野内的已加载地形格
      {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 0], "blocked": true},
      {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 1], "blocked": true},
      {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 3], "blocked": true},
      {"terrain": "terrain_2", "kind": "wall_preset", "cell": [5, 4], "blocked": true}
    ]
  },
  // 仅 observation_level=global 的角色有 global 字段，完整结构见第 7.3 节
  "actions": [  // 此刻的动作列表与可用性
    {"name": "up", "cost": 1, "enabled": true},
    {"name": "down", "cost": 1, "enabled": true},
    {"name": "left", "cost": 1, "enabled": true},
    {"name": "right", "cost": 1, "enabled": true},
    {"name": "wait", "cost": 1, "enabled": true},
    {"name": "pick", "cost": 1, "enabled": false, "reason": "no_target"}
  ],
  "events": [{"time": 180, "kind": "action", "action": "pick", "success": true}]  // 该角色自己的事件，自它上一次被请求以来
}
```

### 7.1 self

| 字段 | 含义 |
| --- | --- |
| id、faction | 角色 id；阵营 `red` / `blue`，不同阵营互为敌人 |
| position、facing | 当前格子 `[x,y]`；朝向 `up` / `down` / `left` / `right` |
| quota | 每 tick 行动机会数 |
| health | 仅 fps 规则：当前生命值 |
| carried | 携带物品 id 数组 |
| last_action | 上一个完成的动作：`action`、`success`；失败时附 `reason`，以及 `by` 或 `target`（见第 12 节） |

### 7.2 seen：视野内的东西

<!-- protocol-schema: seen -->
```jsonc
{
  "characters": [
    // fps 规则下 facing 之后多一个 "health"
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

- `characters` 不包括自己和已出局的角色；同阵营的也会列出。
- `cameras[].frame` 是当前检测帧的序号，从 0 开始。
- `terrain` 每项是一个格子：`terrain` 是所属地形对象的 id，同一格可以有多层地形（例如地面加门）。已摧毁的格子不再出现；打开的门仍会出现，但 `blocked=false`。
- `blocked` 表示它是否挡住**当前观察者**的移动。

视野由角色的 `vision_range`、`vision_angle`、`awareness_range` 和遮挡地形决定，算法见[视野计算](../scene_format.md#视野计算)。外部程序通常直接用 `visible_cells`，不必自己算。

### 7.3 global：全局信息（仅 global 等级）

<!-- protocol-schema: global -->
```jsonc
{
  "characters": [   // 全部其他在场角色；fps 规则下 carried 之后多 "health"
    {"id": "character_2", "faction": "blue", "position": [2,2], "facing": "up", "carried": [], "blocked": false}
  ],
  "objects": [{"id": "object", "position": [3,2]}],
  "cameras": [{"id": "camera", "faction": "blue", "position": [9,0], "frame": 0, "blocked": false}],
  "terrain": {"destroyed": [], "open": [{"terrain": "terrain_3", "cell": [5,2]}]}
}
```

`global` 不受视野限制，但不包括自己、已出局角色和已移除的物品 / camera。`global.terrain` 是相对初始场景的变化：被摧毁的格子和当前打开的门。

### 7.4 actions：动作列表与可用性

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
  {"name": "attack",  "cost": 1, "enabled": true}        // 仅 fps 规则
]
```

- 列表是该角色 Action 栏里登记的动作，顺序固定为 up、down、left、right、wait、pick、destroy、jump；fps 规则在末尾追加 attack。角色没登记的动作不出现。
- 只能选 `enabled=true` 的动作。`enabled=false` 时附 `reason`：`no_target`（没有目标）或 `not_on_jump`（不在跳点起点）。
- `cost` 是耗时（机会数）。destroy / jump 没有目标时 `cost=0`。
- 列表里的方向动作和 wait 总是可用。前方被挡住或越界时移动仍可提交，结果在完成时判定为失败。

### 7.5 events：角色自己的事件

<!-- protocol-schema: ownEvents -->
```jsonc
[
  {"time": 360, "kind": "action", "action": "right", "success": true},
  {"time": 360, "kind": "enter", "source": "camera"}
]
```

只有三种，按发生顺序排列：

| kind | 字段 | 含义 |
| --- | --- | --- |
| action | action、success；失败时附 reason，以及 by 或 target | 自己完成了一个动作 |
| enter | source | 自己进入了敌方 camera / detection 的检测范围，source 是检测源 id |
| exit | source | 自己离开了检测范围 |

规则、信号、区域、出局等事件不在这里，只在 `world.events` 里。

## 8. world.events：事件信息

`world.events` 是全局事件流：所有角色的动作、检测、规则、信号、出局都在这里，按实际发生顺序排列。每项先 `time`、`kind`，再按下表的字段顺序。

<!-- protocol-schema: worldEvents -->
```jsonc
[
  {"time": 180, "kind": "action", "actor": "character", "action": "pick", "success": true, "target": "object"},
  {"time": 180, "kind": "rule",   "actor": "character", "source": "rule_1", "cause": "picked_up"},
  {"time": 180, "kind": "open",   "actor": "character", "source": "terrain_3", "rule": "rule_1"}
]
```

| kind | 字段 | 含义 |
| --- | --- | --- |
| action | actor、action、success；失败附 reason、by（如有）；pick / destroy / jump / attack 附 target；摧毁地形另附 cell | 任意角色完成了一个动作，包括行为树角色 |
| enter、exit | actor、source | 角色进入 / 离开敌方 camera 或 detection 的检测范围 |
| area_enter、area_exit | actor、source | 角色进入 / 离开 area |
| rule | actor、source、cause | 规则 source 被触发；cause 是时机类型：picked_up、destroyed、enemy_enter、enemy_exit、area_enter、area_exit、eliminated、every |
| open | actor、source、rule | 规则打开了地形 source（开门） |
| close | actor、source、rule、success；失败附 by | 规则关闭地形；有占位者时失败，by 是挡住的对象 |
| signal | actor、source、rule、name、fields | 规则向对外信号通道发出信号 |
| eliminated | actor、by、cause | actor 出局；by 是致其出局的角色；cause 为 `capture` 或 `health` |
| drop | actor、source | 出局者 actor 掉落了物品 source |

真实例子：

<!-- protocol-schema: worldEvent -->
```jsonc
// 进入监控范围，触发报警规则，规则发出信号
{"time": 360, "kind": "enter",  "actor": "character", "source": "camera"}
{"time": 360, "kind": "rule",   "actor": "character", "source": "rule_2", "cause": "enemy_enter"}
{"time": 360, "kind": "signal", "actor": "character", "source": "signalFormatOut", "rule": "rule_2",
 "name": "警报", "fields": [{"key": "区域", "value": "东侧仓库"}, {"key": "等级", "value": "高"}]}

// fps：互相攻击，随后对方出局
{"time": 180, "kind": "action", "actor": "character",   "action": "attack", "success": true, "target": "character_2"}
{"time": 180, "kind": "action", "actor": "character_2", "action": "attack", "success": true, "target": "character"}
{"time": 180, "kind": "eliminated", "actor": "character_2", "by": "character", "cause": "health"}

// 移动失败
{"time": 360, "kind": "action", "actor": "character", "action": "left", "success": false, "reason": "out_of_grid"}
```

**游标（不重不漏）：**

- `world.events` 覆盖**自上一条 request 以来**的全部世界事件。回合第一条 request 包含 tick 0 初始化产生的事件。
- `observation.events` 覆盖**该角色上一次被请求以来**它自己的事件。
- 多个角色决策时刻不同时，一个角色两次决策之间可能隔着好几条 request。要按角色累计事件（例如算奖励），外部程序需要自己把这几条 request 的 `world.events` 加起来。
- `observe` 不移动任何游标。

**signal 是给外部程序的专用通道：** 场景作者用规则在特定时机（进入区域、拾取物品、每隔 N tick 等）向通道发信号，`fields` 的 key 和顺序与 `hello.scene` 里该通道的声明一致，值都是文本。需要「到达目标」「得分」这类自定义事件时，用它传给外部程序。无角色触发的 every 规则，`actor` 为空字符串。

## 9. world.state：完整世界状态（可选）

`start` 的 `world_state=true` 时，每条 request 的 `world` 里多一个 `state`，是不受视野限制的全局真值：

<!-- protocol-schema: worldState -->
```jsonc
{
  "characters": [   // 全部角色，包括已出局的；fps 规则下 carried 之后多 "health"
    {"id": "character",   "exists": true,  "position": [1,2], "facing": "up", "carried": [], "health": 1},
    {"id": "character_2", "exists": false, "position": [2,2], "facing": "up", "carried": [], "health": 0}
  ],
  "objects": [{"id": "object", "exists": false, "position": [3,2]}],   // exists=false：已被拾取或摧毁
  "cameras": [{"id": "camera", "exists": true, "frame": 0}],
  "terrain": {"destroyed": [], "open": [{"terrain": "terrain_3", "cell": [5,2]}]}
}
```

出局角色保留最后的位置和朝向，`exists=false`，`carried` 因掉落而为空。`world` 里的全局信息用于计算奖励，或作为集中式 critic 的输入；不想要就让 `world_state=false`，消息更小。

## 10. ended、observation 回复与 error

### ended：回合结束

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
    "state": {  // state 仅 world_state=true 时有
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

| reason | 触发 | 之后 |
| --- | --- | --- |
| client | 外部程序发了 end 或 close（或面板上点了「结束 / 关闭」） | end 之后可以 reset 或 close |
| eliminated | 全部 formatInput 角色都出局。附 `world`，其中 events 是自上一条 request 以来的事件，不会漏掉最后一刻 | 可以 reset 或 close |
| editor | 用户在编辑器里点了「结束」、切换地图或关闭项目 | 连接随后被关闭 |

**仿真只在「全部 formatInput 角色出局」时自动结束回合。** 其他结束条件（到达目标、超时、对方全灭等）由外部程序自己判断，然后发 `end` 或 `reset`。仿真不计算奖励和胜负。

### observation：observe 的回复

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

按查询列表的顺序返回，每项的 `observation` 结构与第 7 节相同，不含 `elapsed`。

### error：消息被拒绝

<!-- protocol-schema: error -->
```jsonc
{"type": "error", "code": "invalid_action", "message": "Action is currently unavailable.",
 "character": "character", "action": "attack", "reason": "unavailable"}
```

程序只判断 `code` 和附加字段，不要解析 `message`（给人看的固定英文说明）。

| code | 触发条件 | 附加字段 |
| --- | --- | --- |
| malformed_json | 非法 JSON、重复键或无效 UTF-8 | — |
| unknown_type | type 不是六种客户端消息之一 | — |
| invalid_message | 不是对象、type 缺失、字段缺失 / 类型错 / 多余、observe 的角色重复，或已经 start 后又发 start | — |
| not_started | start 之前发了 actions、observe、end 或 reset | — |
| not_waiting | 当前没有待回复的 request，却发了 actions 或 observe；编辑器暂停时发 actions 也是它 | — |
| missing_actions | actions 的角色集合不等于当前 request 的角色集合 | — |
| unknown_character | actions / observe 里有不存在的角色 | character |
| eliminated | observe 查询了已出局的角色 | character |
| invalid_action | 动作不在该角色的动作列表里（reason=not_listed），或当前不可用（reason=unavailable） | character、action、reason |
| episode_ended | 回合结束后发了 reset、close 以外的消息 | — |
| busy | 面板已有别的外部程序连接；由面板发出，随后连接被关闭 | — |

**出错后的状态：** 被拒绝的消息不消耗时间，不移动事件游标，也不会只执行一部分。原来的 request 仍在等待，重新发一条完整、合法的 actions 即可。

## 11. 外部程序应该发送什么

所有客户端消息都必须恰好包含下表的字段，不能多也不能少。

| type | 必需字段 | 例子 | 效果 |
| --- | --- | --- | --- |
| start | world_state：布尔 | `{"type":"start","world_state":false}` | 开始第 1 回合，随即收到第一条 request。true 表示之后每条 request 附带 `world.state` |
| actions | actions：对象，角色 id → 动作名 | `{"type":"actions","actions":{"character":"right"}}` | 回复当前 request，见下 |
| observe | characters：角色 id 数组，不能重复 | `{"type":"observe","characters":["character_2"]}` | 回复 observation，可查任意在场角色，包括非 formatInput 的 |
| end | 无 | `{"type":"end"}` | 结束当前回合，回复 ended（client） |
| reset | 无 | `{"type":"reset"}` | 从初始场景开始新回合，episode 加 1，随即收到第一条 request；保留 start 时的 world_state 选择 |
| close | 无 | `{"type":"close"}` | 结束会话。回合进行中先回复 ended（client），然后断开 |

**actions 的规则：**

1. 键集合必须**恰好等于**当前 request 的 `agents[].character` 集合：不能漏，不能多。键的顺序无所谓。
2. 每个值必须是该角色 `observation.actions` 里 `enabled=true` 的动作名。
3. 全部角色的动作都合法才会被接受；有一个不合法就整条拒绝，哪个角色都不会动。
4. 接受后不回确认。仿真推进到下一个决策时刻，再发下一条 request 或 ended。

多角色例子：

<!-- protocol-schema: actions -->
```jsonc
// request.agents 里有 red_0 和 red_1
{"type": "actions", "actions": {"red_0": "up", "red_1": "attack"}}
```

## 12. 动作语义速查

提交动作只是登记意图，世界不会立刻变化。动作在 `cost × 60 ÷ quota` 单位后完成，那时才结算成败。执行中的动作不能取消或替换；失败的动作同样消耗全部耗时。

| 动作 | 可用条件 | cost 来源 | 完成时的效果 | 失败 reason |
| --- | --- | --- | --- | --- |
| up / down / left / right | 总是可用 | 角色动作行的 quota | 转向该方向并前进一格；失败时原地转向 | `out_of_grid`（越界）；`blocked`（被挡，附 `by`） |
| wait | 总是可用 | 动作行的 quota | 无变化 | — |
| pick | 脚下有可拾取的物品 | 动作行的 quota | 物品从地图移除，id 加入 `carried` | `target_missing`（物品已被别人拿走或摧毁，附 `target`） |
| destroy | 面前一格有可摧毁的目标，优先 camera、物品、地形格 | 目标的 destroy_quota_cost | 目标被移除；地形只移除那一格 | `target_missing` |
| jump | 站在某个 jump 的 start 上 | 该 jump 的 quota_cost | 移到 end，朝向不变 | `destination_blocked`（终点被占，附 `by`） |
| attack | 仅 fps；视野内有在场敌人 | rule.attack_quota | 决策时锁定的最近敌人扣 attack_damage 点 health | `target_missing`（目标已先出局） |

- **同一时刻的结算顺序：** 按角色的 Priority（`action_priority`，1 最先）逐个结算。两人抢同一格时 Priority 小的先进入。
- **目标在决策时锁定：** pick、destroy、jump、attack 的目标在提交时确定，完成时不重新选择。
- **出局：** capture 规则下被抓即出局；fps 规则下 health 为 0 的角色在该时刻全部动作结算后统一出局。出局角色不再行动、占格或被看见，携带的物品掉在原地。

完整规则见[行动约定](../scene_format.md#行动约定)和[地图交互规则](../interaction_rules.md)。

## 13. 观测等级：策略可以用哪些信息

每个角色有 `observation_level`，决定它的策略**可以使用**哪些信息。仿真按等级裁剪每次的观测，但 hello 总是给出完整场景，所以这条边界要由外部程序自己遵守。

| 等级 | 可以使用 |
| --- | --- |
| local（默认） | 公共信息（`scene.rule`、网格大小）、自己的静态属性、每次自己的 observation |
| map | 以上，再加 `hello.scene` 里的开局地图，但不含其他任何角色 |
| global | 以上，再加每次 observation 里的 `global` 字段 |

`world.events`、`world.state` 和 `hello.scene` 的完整内容不属于任何角色的观测，只用于计算奖励或训练时的集中式 critic。

## 14. 不同仿真进程与面板的行为差异

消息格式在所有情况下都相同，区别只在节奏和生命周期。

| | 命令行运行器 / `pysim connect` | 编辑器宿主 |
| --- | --- | --- |
| 速度 | 不限速，直接跳到下一个决策时刻 | 每秒 4 tick，等待输入时冻结 |
| end 之后 | 连接保留，可以 reset 再来一回合 | 编辑器结束本次运行并断开，再次运行要在编辑器里点「运行」 |
| ended（eliminated）之后 | 连接保留，可以 reset | 编辑器结束运行并断开 |
| close 之后 | 仿真进程退出，面板关闭外部程序的连接 | 同上：运行结束，连接关闭 |
| 暂停 | 没有暂停 | 暂停时 actions 被 `not_waiting` 拒绝，继续后重发；observe、end、reset、close 仍可用 |
| directInput 角色 | 原地 wait | 由用户在编辑器界面输入；全部输入到齐才推进 |
| 用户中止 | 关闭进程即断开 | 发 ended（editor）后断开；还没 start 时 episode=0、time=0 |

**面板带来的行为：**

- **重复的 start 被吸收：** 会话已经开始后（例如有人先在面板上点了「开始」），外部程序再发 start 不会转给仿真，也没有回复，它的 `world_state` 不生效。这时外部程序收不到当前那条 request，需要有人在面板上把「当前待回复」的 request 手动转发过来，之后的消息才自动转发。想避免这种情况，就在会话开始之前连接，由外部程序自己发 start。
- **只转发之后的消息：** 切到「外部程序」模式或刚连上时，面板不补发之前的内核输出，只有 hello 是连上就给的。
- **外部程序断开：** 仿真继续等待，下一个连上的外部程序只收到 hello。
- **仿真断开：** 面板处理完最后的输出后，关闭外部程序的连接。
- **预检标注：** 面板会在确定会被拒绝的消息旁标「预计被拒」，只影响面板显示，消息照常转发。

## 15. 最小客户端

只用 Python 标准库。随机选择可用动作，从事件里统计信号，跑两个回合。适用于命令行运行器或 `pysim connect`（面板以外部程序模式运行）。

```python
import json
import random
import socket

MAX_TIME = 20 * 60          # 每回合最多 20 tick，由外部程序自己限时


def main(port=5578, episodes=2):
    with socket.create_connection(("127.0.0.1", port)) as sock, sock.makefile("rwb") as stream:
        def send(message):
            stream.write((json.dumps(message, ensure_ascii=False) + "\n").encode("utf-8"))
            stream.flush()

        def receive():
            line = stream.readline()
            if not line:
                raise ConnectionError("连接已关闭")
            message = json.loads(line)
            if message["type"] == "error":
                raise RuntimeError(f"{message['code']}: {message['message']}")
            return message

        hello = receive()
        assert hello["type"] == "hello" and hello["protocol"] == "sim-protocol" and hello["version"] == 5
        print("场景", hello["scene"]["name"], "受控角色", hello["controlled"])

        send({"type": "start", "world_state": False})
        message = receive()                                   # 第一条 request
        for episode in range(episodes):
            signals = 0
            while message["type"] == "request" and message["time"] < MAX_TIME:
                actions = {}
                for agent in message["agents"]:               # 恰好覆盖全部待决策角色
                    enabled = [row["name"] for row in agent["observation"]["actions"] if row["enabled"]]
                    actions[agent["character"]] = random.choice(enabled)
                send({"type": "actions", "actions": actions})
                message = receive()                           # 下一条 request，或 ended
                events = message.get("world", {}).get("events", [])
                signals += sum(event["kind"] == "signal" for event in events)
            print("回合", message["episode"], "结束于", message["time"] / 60, "tick，信号", signals, "次")
            if episode + 1 < episodes:
                send({"type": "reset"})                       # 新回合的第一条 request
                message = receive()
        send({"type": "close"})
        while stream.readline():                              # 读到 EOF 再关闭
            pass


if __name__ == "__main__":
    main()
```

仓库里的 [tools/sim_client_example.py](../../tools/sim_client_example.py) 是另一个可运行的例子；启动面板和仿真进程的步骤见[使用说明](usage.zh.md#7-常用流程)。

## 16. 用于强化学习时要知道的事

1. **奖励和终止由外部程序定义。** 仿真不算奖励，只在全部受控角色出局时自动结束。奖励从 `world.events`（动作结果、出局、信号等）或 `world.state` 计算；到达目标、超时等终止条件自己判断后发 `reset`。
2. **仿真是确定的。** 没有随机数：同一个场景加同样的动作序列，得到逐字节相同的消息。每个回合都从同一个初始状态开始，探索只来自策略自己的随机性。
3. **决策间隔不固定。** 角色 quota 不同、动作 cost 不同，所以每个角色两次决策之间的时间不一样，用 `elapsed` 得到间隔。
4. **多角色不同步。** 一条 request 只含此刻到期的角色；按角色累计奖励时注意第 8 节的游标规则。
5. **动作掩码现成。** `observation.actions[].enabled` 就是合法动作掩码；选了不可用的动作会被整条拒绝。
6. **观测大小不固定。** `visible_cells`、`seen` 的长度随视野变化，需要自己编码成固定形状（例如按网格铺成通道）。
7. **速度。** 命令行运行器和 `pysim connect` 不限速，适合训练；编辑器按每秒 4 tick 播放，适合观看。两种内核结果逐字节一致，可以用 pysim 训练、用 Godot 验证。
8. **批量训练的另一条路。** 不经过面板和 TCP，在 Python 进程内直接用 `pysim.rl` 的批量环境，见 [Python 仿真](../python_sim.md#pytorch-适配与批量环境)。

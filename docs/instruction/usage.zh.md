# sim-front 使用说明

[English](usage.en.md) · [formatInput 信息接口规范](formatinput-interface.zh.md) · [文档导航](../README.md)

本文按「从零到跑通」的顺序说明怎么用这套工具：搭场景、运行仿真、用监控面板观察和人工回答、接入外部程序、导出给 Python 使用。每个功能的完整细节在[项目说明](../../README.md)和各技术文档里，本文只讲用法和步骤。

当前版本：节点 / 项目格式 9，场景导出 8，外部协议 5。命令都在仓库根目录执行。

## 1. 组成与数据流

```
 仿真进程（任选其一）                        面板中间件                    外部程序
 编辑器「运行」      每秒 4 tick ─┐
 Godot 命令行运行器  不限速 ──────┼─ 仿真端口 5577 ─►  pysim.gateway  ◄─ 外部程序端口 5578 ─ 你的程序
 pysim connect       不限速 ──────┘                    网页 8765（浏览器查看与操作）

 pysim / pysim.rl 进程内调用：不经过面板，用于脚本分析和批量训练
```

| 组成 | 作用 |
| --- | --- |
| 编辑器 | Godot 应用。建项目、导入底图、摆放地形 / 角色 / 物品 / camera、写规则、导出场景，也能直接运行仿真 |
| 仿真内核 | 有两套，结果逐字节一致：Godot 内核（编辑器和命令行运行器使用），Python 内核 pysim（读取导出文件） |
| 面板中间件 | `pysim.gateway`。仿真进程和外部程序都只连它，彼此不直连。带网页：看状态、人工回答请求、控制会话、记录全部收发 |
| 外部程序 | 你写的程序，用 TCP 上的 JSON 行协议（sim-protocol v5）替 formatInput 角色做决策 |

**三个端口**都只在本机 `127.0.0.1`：

| 端口 | 默认 | 谁连它 | 在哪里改 |
| --- | --- | --- | --- |
| 仿真端口 | 5577 | 仿真进程主动连接面板 | 编辑器设置「运行 → 仿真端口」；面板 `--sim-port` |
| 外部程序端口 | 5578 | 外部程序连接面板 | 面板网页「外部程序」卡片，改后会保存；`--listen` 只管本次 |
| 网页端口 | 8765 | 浏览器 | 面板 `--panel` |

**角色的三种控制方式**（角色 Inspector 的 Controller）：

| Controller | 谁来决策 |
| --- | --- |
| directInput | 人在编辑器「运行」页签里点动作按钮 |
| FormatInput(resp) | 外部程序，或人在面板网页上选动作 |
| 行为树 | 内核按行为树自动决策 |

## 2. 环境准备

1. **Godot 4.7**（验证环境 4.7.2 / macOS）。macOS 上可执行文件是 `/Applications/Godot.app/Contents/MacOS/Godot`，下文命令里的 `godot` 可以换成它。
2. **uv**：管理 Python 3.12 和依赖。安装后同步一次：

   ```sh
   uv sync --project pysim --locked
   # 需要 PyTorch 批量环境和训练示例时
   uv sync --project pysim --extra torch --locked
   ```

3. **在编辑器里填 uv 路径**（只有想让编辑器自动启动面板时需要）：终端运行 `which uv` 得到绝对路径，在编辑器 Project 菜单「设置…」的「运行」分类里填入或点「选择…」。

## 3. 启动编辑器，建项目和地图

```sh
godot --path . res://editor/application.tscn    # 项目管理页（正常入口）
godot --path .                                   # 开发预览：自带示例底图的项目
```

1. **建项目：** 在项目管理页选一个父目录创建项目，或打开已有项目目录。
2. **建地图：** 点地图页签末尾的 ＋（或 Mod+N）→ 选底图（推荐 PNG）→ 在校准窗口量一条线段、填真实长度和格子边长 → 预览网格并确认。一张地图最多 10,000 格。
3. **保存：** Mod+S 保存整个项目。Mod 在 macOS 是 Command，其他系统是 Ctrl。

## 4. 搭建场景

在左侧场景树的分类上右键创建对象，在画布上放置，在右侧 Inspector 改属性。

| 分类            | 对象                      | 用途                            |
| ------------- | ----------------------- | ----------------------------- |
| staticEntity  | terrain                 | 地形：地面、地板、墙、门。墙和门挡路挡视线，门可由规则打开 |
| staticEntity  | object                  | 物品：可被拾取或摧毁，可带自定义属性            |
| dynamicEntity | character               | 角色：阵营、朝向、视野、行动参数、控制方式         |
| dynamicEntity | camera                  | 摄像头：按帧循环的检测范围，检测敌方进出          |
| semantic      | detection / area / jump | 固定检测区（敌方）/ 区域（所有角色）/ 跳点       |
| rule          | 规则                      | 「当…如果…执行」：开门、关门、发送对外信号        |
| signal        | 对外信号                    | 发给外部程序的自定义事件通道，字段是有序的文本键值     |
| behavior      | behaviorTree            | 行为树，供角色引用                     |

**角色的关键设置：**

| 设置         | 含义                                                      |
| ---------- | ------------------------------------------------------- |
| 阵营         | 红方 / 蓝方。不同阵营互为敌人                                        |
| vision     | 初始朝向、视野范围（格）、视野角度、贴身感知；「观测」选择仅自身观测、开局地图 + 自身观测或全局       |
| Priority   | 1–10，同一场景内唯一。同一时刻的动作按它从小到大结算                            |
| Action     | 可选动作与耗时：up、down、left、right、wait、pick、destroy、jump       |
| Quota      | 每 tick 的行动机会数，1–5                                       |
| Controller | directInput / FormatInput(resp) / 行为树。选行为树前先在「行为树」里选一棵树 |

**地图交互规则：** 选中地图根节点，在 Inspector 的「交互规则」选择：无、追逃碰撞抓捕（capture），或 fps（每个角色有 health 和 attack）。

**想让外部程序收到自定义事件**（例如「到达目标」「得分」）：在 signal 下建一个「对外信号」并声明字段，再建规则，在合适的时机（进入区域、拾取物品、每隔 N tick 等）执行「发送信号」。外部程序会在世界事件里收到它。仿真本身不计算奖励和胜负。

**要接入外部程序，场景至少需要：** 一个 Controller 为 FormatInput(resp) 的角色。

## 5. 五种运行方式

| 方式 | 怎么启动 | 速度 | 经过面板 | 适合 |
| --- | --- | --- | --- | --- |
| 编辑器本地运行 | 场景没有 formatInput 角色时点「运行」 | 每秒 4 tick | 否 | 手动操作 directInput 角色，看行为树的表现 |
| 编辑器 + 面板 | 场景有 formatInput 角色时点「运行」 | 每秒 4 tick | 是 | 边看画面边人工回答，或观看外部程序的控制效果 |
| Godot 命令行运行器 | `run_sim.gd`，见第 7 节 C | 不限速 | 是 | 不开窗口，运行已保存项目里的地图 |
| pysim 仿真进程 | `python -m pysim connect` 或在面板网页上启动 | 不限速 | 是 | 不开 Godot，运行导出文件；训练和测试外部程序 |
| pysim 进程内 | Python 里用 `Session` 或 `pysim.rl` | 不限速 | 否 | 脚本分析、批量训练 |

编辑器运行时：右上角「运行 / 暂停 / 结束」，右侧出现「运行」页签。等待输入时时间冻结，其余时间每秒推进 4 tick。运行不会修改场景、撤销历史或磁盘文件。

速度参考（本机空闲 Apple M5、12×8 钥匙开门场景，标准库 JSON 客户端经面板往返一次决策）：pysim 仿真进程约 3,600 次决策 / 秒（2026-11-12），Godot 命令行运行器约 1,900 次 / 秒（2026-11-13，三次中位数）。场景越大或客户端越慢，吞吐越低；[测量方法与完整结果](../python_sim.md#传输性能记录2026-11-12)。

## 6. 监控面板

### 6.1 启动

三种方式，任选其一：

1. **编辑器自动启动：** 有 formatInput 角色的地图点「运行」，面板没在运行时编辑器会用设置里的 uv 启动它，并打开一次浏览器。
2. **编辑器手动启动：** 右上角「监控面板」按钮，或 Run 菜单同名项。Run →「停止监控面板」停止它；关闭项目或退出编辑器也会停止。
3. **命令行启动：**

   ```sh
   uv run --project pysim python -m pysim.gateway [--sim-port 5577] [--listen 5578] [--panel 8765] \
       [--mode manual|external] [--record 文件] [--config 文件]
   ```

| 参数 | 含义 |
| --- | --- |
| `--sim-port` | 仿真端口，默认 5577 |
| `--listen` | 外部程序端口，只覆盖本次运行。不指定时用面板保存的设置，没保存过就是 5578 |
| `--panel` | 网页端口，默认 8765 |
| `--mode` | 启动时的模式：`manual` 人工输入（默认），`external` 外部程序 |
| `--record` | 把全部收发持续追加到一个 JSONL 文件 |
| `--config` | 面板设置文件，默认 `~/.config/sim-front/gateway.json` |

启动成功后终端打印一行就绪信息，用浏览器打开 `http://127.0.0.1:8765/` 即可（由编辑器启动时会自动打开）。面板一次只接一个仿真进程、一个外部程序。

### 6.2 页面

- **状态卡片：** 仿真接入（场景名、仿真端口）、会话（回合、tick、world_state、等待回复的角色）、外部程序（是否连接、端口设置）、模式开关。
- **会话控制：** 「开始」（带「附带世界状态」选项）、「结束」、「重置」、「关闭」，按会话状态自动启用。
- **人工输入：** 有待回复的请求时，列出每个角色的动作，不可用的显示原因；选好后点「提交动作」。
- **启动 pysim 仿真进程：** 选一个导出文件，由面板校验后启动 pysim 并接入，不用开 Godot。
- **数据视图：** 消息时间线（来源、转发状态、类型、摘要，点一行看完整 JSON）、角色观测与动作、世界事件、信号（按通道分表）。
- **记录：** 「保存当前记录」下载 JSONL；「打开记录」离线查看以前的记录，「返回实时」回到当前。

### 6.3 两种模式

| | 人工输入（默认） | 外部程序 |
| --- | --- | --- |
| 内核的请求 | 只记录，生成人工表单 | 转发给外部程序 |
| 外部程序发来的消息 | 只记录，标「未转发」 | 原样转给内核 |
| 谁回答请求 | 人在网页上选动作 | 外部程序 |
| 控制按钮 | 可用 | 可用 |

模式可以随时在网页上切换。切到外部程序模式后，只有**之后**到达的内核消息才自动转发。

### 6.4 手动转发与预检

- **手动转发：** 外部程序模式下，在时间线选中当前这次仿真接入的一条内核消息，点详情里的「转发给外部程序」，把它原样补发过去。正在等待回复的请求标「当前待回复」，更早的标「已过期」；转发已过期的请求需要确认，因为外部程序的回复只会作用于当前待回复的那条。
- **预检：** 外部程序发来的消息如果确定会被内核拒绝，时间线上标「预计被拒」和原因。消息照常转发，由内核裁决。

### 6.5 外部程序端口

在「外部程序」卡片填端口，点「应用端口」。没有外部程序连接时才能改；改后立即生效并保存，下次启动沿用。端口被占用时保留原端口并显示原因。

## 7. 常用流程

### A. 在编辑器里人工测试 formatInput 场景

1. 打开有 formatInput 角色的地图，点「运行」。
2. 编辑器自动启动面板并打开浏览器，「运行」页签显示「已接入面板 · 等待开始」。
3. 在面板点「开始」。面板出现待回复的请求和人工表单。
4. 选动作，点「提交动作」。编辑器按每秒 4 tick 推进到下一个决策时刻，再次请求。
5. 在面板点「结束」或在编辑器点「结束」收尾。

### B. 让外部程序控制编辑器里的运行（边跑边看）

1. 在编辑器点「运行」，等面板打开、显示「已接入 · 等待开始」。不要点「开始」。
2. 在面板把模式切到「外部程序」。
3. 启动外部程序，连接 5578。它收到 hello 后自己发 start。仓库示例：

   ```sh
   python3 tools/sim_client_example.py --editor --port 5578 --steps 10
   ```

4. 外部程序发 end 或 close 后，编辑器结束这次运行。要再跑一次，回到编辑器重新点「运行」。

场景里还有 directInput 角色时，轮到它们要在编辑器的「运行」页签里点动作，双方都提交后时间才继续。

### C. 不开窗口高速运行（训练和批量测试）

开三个终端。面板先启动；仿真进程和外部程序谁先连都可以。

```sh
# 终端 1：面板，外部程序模式
uv run --project pysim python -m pysim.gateway --mode external

# 终端 2：仿真进程，二选一
uv run --project pysim python -m pysim connect /绝对路径/scene.simscene.json
godot --headless --no-header --path . -s res://tools/run_sim.gd -- /绝对路径/项目目录 <地图 uid 或唯一名称>

# 终端 3：外部程序
python3 tools/sim_client_example.py --port 5578 --steps 10 --seed 0
```

- pysim 读取**导出文件**（第 8 节）；Godot 命令行运行器读取磁盘上**已保存的项目**。两者输出逐字节相同，pysim 快得多。
- 外部程序在同一个连接里可以用 reset 连续跑很多回合。发 close 后仿真进程退出，面板继续运行，可以再接下一个仿真进程。
- 仿真进程接入成功会在终端打印一行就绪信息；接入失败（面板没开、面板已有仿真接入）会说明原因并以非零码退出。

### D. 先人工开始，再交给外部程序

1. 人工输入模式下点「开始」，可以先人工回答几步。
2. 把模式切到「外部程序」，启动外部程序。它收到 hello；它发的 start 被面板吸收，不产生任何效果。
3. 在时间线选中标着「当前待回复」的请求，点「转发给外部程序」。
4. 外部程序回复动作后内核推进，之后的请求自动转发。

### E. 不用面板，在 Python 里直接跑

```sh
uv run --project pysim python -m pysim check /绝对路径/scene.simscene.json          # 校验并概括场景
uv run --project pysim python -m pysim run   /绝对路径/scene.simscene.json --steps 10 --seed 0   # 随机动作跑一回合
```

```python
from pysim import Session, load_scene

session = Session(load_scene("scene.simscene.json"))
request = session.start(world_state=True)[0]
while request["type"] == "request" and request["time"] < 600:
    request = session.actions({agent["character"]: "wait" for agent in request["agents"]})[0]
session.close()
```

消息内容与经面板收到的完全相同。批量环境、张量编码和训练示例见 [Python 仿真](../python_sim.md#pytorch-适配与批量环境)。

### F. 示例场景「钥匙开门」

12×8 地图分成左右两间，队员先到 (2,1) 拾取钥匙，打开 (6,4) 的门，再到 (10,1) 触发「到达目标」信号。角色为 FormatInput(resp)，观测等级是「开局地图 + 自身观测」。

在仓库根目录执行以下命令，生成器会打印项目目录、地图 uid 和导出路径。

```sh
godot --headless --no-header --path . -s res://tests/pysim_parity/key_door_example.gd -- "$PWD/.godot/examples/key-door"
godot --path . res://editor/application.tscn
```

在项目管理页打开 `.godot/examples/key-door` 的绝对路径，选择「钥匙开门」地图。地图 uid 为 `ca800000-0000-4000-8000-000000000002`。已提交的导出文件是 [key_door.simscene.json](../../pysim/examples/key_door.simscene.json)，可直接用 pysim 加载。

**按流程 A 人工运行。** 点「运行」，在面板点「开始」，依次提交 right、up×5、pick、down×3、right×8、up×3，共 21 次决策。pick 完成时按 action、rule、open 的顺序开门；第 21 tick 的世界事件里有一条「到达目标」信号，字段为 `目标=目标点`。在面板点「结束」收尾。

**按流程 B 接入外部程序。** 重新点「运行」，面板切到「外部程序」后启动仓库示例客户端。

```sh
python3 tools/sim_client_example.py --editor --port 5578 --steps 60
```

这个客户端用随机动作展示外部控制。通关程序应在 `world.events` 识别「到达目标」通道的 signal 后发送 end，等待 ended。该场景的最短解为 21 次决策，60 tick 回合上限由外部程序自行设置。

### G. 生成红蓝攻防地图

生成器提供入侵（intrusion）、追逃（pursuit）、据点（assault）三个族，各有 easy / medium / hard。十五张规范导出在 `pysim/examples/redblue/`。例如生成两张入侵易档地图，并同时写出可在编辑器打开的项目：

```sh
godot --headless --no-header --path . -s res://tools/redblue/generate.gd -- --family intrusion --tier easy --split train --count 2 --output /absolute/new-redblue --projects
```

请选择新的空目录。输出包含 manifest.json、maps 导出和可选 projects。生成器 v3 的三档红方均用 map 观测，困难档也可以看到目标区。默认 train 从 0 生成 500 张，validation 从 2000000 生成 100 张，test 从 1000000 生成 100 张。validation 种子限于 2000000–2999999，供选择配置，test 用于基线检查和最终评估。同一生成器版本、族、档、种子和变体可重建相同导出。参数、种子范围与静态可达性检查见[技术说明](../redblue_scenarios.md)。

默认 `--variant patrol` 保留原守卫行为和导出。用 `--variant loop` 改为四点循环巡逻，或用 `--variant wander` 改为连通区域内游走。据点守卫围绕据点移动。同一种子的三个变体共用墙、出生点、目标、物品和探测器布局。额外路线与区域独立派生。同一变体可用原参数重建相同字节。loop 和 wander 的地图集路径为 `data/redblue/v3-<变体>/<族>/<档>/<划分>/`。策略观测的 `map_area` 只展示逻辑规则引用的区域。

红方由外部程序控制，蓝方由行为树控制。外部程序按信号和事件结束回合。追逃红方到达出口才算成功，被抓或超时则蓝方成功。同级 sim-rl 的九个红方任务读取 v3 地图集。检查点 v4 绑定三份清单、网络和 gamma，评估同时输出采样和贪心结果。训练、基线和评估命令见[红蓝场景包](../../../sim-rl/scenarios/redblue/README.md)。

在同级 sim-rl 工作区可用 `gymnasium.make("sim_rl_redblue.envs:redblue/intrusion-easy-v0")` 创建入侵易档单智能体环境。也可用 `scene` 传入同族同档的导出文件。地图选择、动作掩码和训练示例见[标准环境包](../../../sim-rl/packages/sim-rl-env/README.md)。

要从 Python 同时控制红蓝双方，可用 `sim_rl_redblue.envs.parallel_env("intrusion_easy")` 创建 PettingZoo 环境。需要蓝方沿用行为树时，传入 `learners=("red",)`。

## 8. 导出与命令行工具

| 目的 | 做法 |
| --- | --- |
| 从编辑器导出当前地图 | Scene → Export Scene，或 Mod+E，得到 `.simscene.json`。包含未保存的修改 |
| 列出磁盘项目里的地图 | `godot --headless --no-header --path . -s res://tools/export_scene.gd -- /绝对路径/项目目录` |
| 从磁盘项目导出一张地图 | 同上，再加 `<地图 uid 或唯一名称> /绝对路径/输出.simscene.json` |
| 校验导出文件 | `uv run --project pysim python -m pysim check 文件` |
| 导出格式的 schema | `godot --headless --no-header --path . -s res://tools/dump_schema.gd > schema.json` |
| 运行全部自动验证 | `./tools/verify.sh`；涉及界面时加 `--native` |

导出文件是给外部读取方的正式格式：包含全部模拟属性和稳定 id，不含底图和显示状态。项目目录和输出路径必须是绝对路径。

## 9. 常见问题

| 现象 | 原因与处理 |
| --- | --- |
| 点「运行」提示「无法运行：监控面板没有启动…」，Output 里有「未设置 uv 路径」 | 场景有 formatInput 角色，需要面板，而编辑器不知道 uv 在哪。在设置的「运行」分类里选择 uv；或先用命令行启动面板再点「运行」 |
| 「无法运行：面板已有仿真接入。」 | 面板一次只接一个仿真进程。在面板点「关闭」，或结束正在接入的那个仿真进程 |
| 「监控面板启动失败：无法监听 127.0.0.1:8765（面板端口）」 | 端口被占，多半是之前留下的面板进程。`pgrep -fl pysim.gateway` 查看并结束它 |
| 面板因外部程序端口被占而启动失败 | 结束占用端口的程序；或用 `--listen 其他端口` 启动，再在网页上改回并保存 |
| 外部程序连上后只收到 hello，没有 request | 面板在人工输入模式：切到「外部程序」。或会话已经开始：按流程 D 手动转发当前请求 |
| 外部程序一连上就收到 busy 并被断开 | 面板已有另一个外部程序连接 |
| 以前直连 5577 的脚本不能用了 | 仿真进程不再监听端口。外部程序改连面板的外部程序端口（默认 5578），消息格式不变 |
| 「无法运行：…请先停止监控面板，再按新的仿真端口…运行」 | 改了仿真端口，但编辑器启动的面板还在旧端口。Run →「停止监控面板」后再运行 |
| 编辑器里跑得很慢 | 编辑器固定每秒 4 tick，用来观看。训练和批量测试用流程 C 或 E |
| 命令行经面板的吞吐预期 | 本机空闲时，小场景约为 pysim 3,500–3,600 次/秒、Godot 1,900–2,000 次/秒；这是含 JSON 往返、没有策略网络的基准，较大场景和客户端计算会降低吞吐 |
| pysim 报 `UPDATE_REQUIRED` | 导出文件的版本和当前 pysim 不一致。用当前编辑器重新导出 |
| 发了 close 却没收到 ended | 外部程序过早关闭或半关闭了连接。发完后保持连接，一直读到 EOF |
| 编辑器崩溃后面板还在 | 手动结束残留的 `pysim.gateway` 进程 |
| `--record` 的文件越来越大 | 它记录全部收发且不清理。长时间训练时不要开 |

## 10. 延伸阅读

| 文档 | 内容 |
| --- | --- |
| [formatInput 信息接口规范](formatinput-interface.zh.md) | 写外部程序需要的全部消息、字段和时序 |
| [项目说明](../../README.md) | 编辑器每个功能的完整说明 |
| [仿真外部协议 v5](../sim_protocol.md) | 协议的正式契约 |
| [场景格式](../scene_format.md) | 节点属性、行动约定、视野算法、导出格式 |
| [地图交互规则](../interaction_rules.md) | capture 与 fps 的结算细节 |
| [行为树](../behavior_tree.md) | 行为树节点、模板与执行规则 |
| [Python 仿真](../python_sim.md) | pysim、面板中间件、记录文件、pysim.rl 批量环境 |

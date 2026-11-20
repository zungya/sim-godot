# wander-faction-perception 阶段 2 执行汇报

- 任务 ID：wander-faction-perception
- 日期：2026-11-20（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待 Claude Code 验收
- 依据：[原计划](004-wander-faction-perception-plan.md)（`bb9aed9`）、[阶段 1 验收单](008-wander-faction-perception-phase-1-review.md)（`b708d54`）和本轮阶段 2 授权
- sim-front 基线：`b708d54efe4acda9eba9e2902af1de81145b63b9`
- sim-front 实现与验证版本：`ed3fb5ec94a2e2044713b5f035a1d647f3906b3b`。汇报与索引另行同提交
- 下一接手者：Claude Code

## 验收结果

| 验收项 | 实现与验证 | 状态 |
| --- | --- | --- |
| AC4（D4、D6） | 角色的 vision 组提供「阵营共享感知」布尔开关。默认 false 的节点文本按登记保存，v8 导出省略该默认值。模型、编解码、存取、导出、Schema 和原生复选框均有测试。两种内核验证共享格并集、实体顺序、队友出局、摄像头换帧与未开启时省略 `faction`。协议沿用 v5，Schema、示例与反例同步 | 已完成 |
| AC5（D4、D6） | 两种内核分别用队友、摄像头、检测区报告守卫自己看不到的敌人，验证开启后发现、追击并记录最后位置，关闭时等待。pysim 同时验证逃离。合并按角色 id 去重，保留常规敌情的顺序，再加入仅共享可见的敌人。行为树按角色原有观测更新地形 | 已完成 |
| AC6（D4、D6） | pysim.rl 将共享格和共享实体合入已有的可见、敌我、物品、摄像头、阻挡和生命值通道。同一角色的生命值只计一次。CPU / MPS 测试验证 36 通道、108 特征、动作掩码和关闭共享时的编码 | 已完成 |
| AC7（D6） | 三条链路逐字节一致，覆盖开启共享的外部控制与行为树角色。165 张关闭共享的旧场景重放 11,874 行，两个内核在基线与实现版本上的消息一致。完整验证和 diff 检查通过 | 已完成 |

正式文档同步了[场景格式](../../scene_format.md)、[协议与共享观测](../../sim_protocol.md#阵营共享感知)、[行为树](../../behavior_tree.md)和 [Python 编码](../../python_sim.md#权限与网格通道)。

## 对拍与覆盖

每个链路均验证对应的完整用例清单。远端敌情次数按 `faction.characters` 中出现且接收者自身 `seen.characters` 未报告的敌人累计。

| 链路 | 随机 / 固定用例 | 服务端消息 | 共享会话 | 共享观测 | 远端敌情 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 内部链路 | 120 / 35 | 14,026 | 30 | 1,703 | 1,241 |
| Godot 经面板 | 20 / 35 | 4,178 | 5 | 288 | 181 |
| pysim 经面板 | 20 / 35 | 4,178 | 5 | 288 | 181 |

协议 Schema 的流量验证覆盖完整。九张红蓝规范图另有独立的三链路对拍。阶段 1 的游走对拍仍覆盖同一批会话，内部链路记录 793 次成功移动，两条面板链路各 96 次，都与阶段 1 的统计相同。

## 关闭共享的基线回归

由基线 `b708d54` 生成 165 张旧场景，包括 120 张随机图、35 张定点图、九张红蓝规范图和钥匙开门图。用同一批项目和输入重放两回合，包括完整世界状态、定点查询、显式游走种子、reset 和 close。两个提交的 Godot 从同一批项目导出场景，两个提交的 pysim 读取基线导出。按场景比较覆盖完整消息流的 SHA-256，11,874 行全部一致，含嵌入导出的 hello 行。另对比 301 组初始策略张量的形状、类型和逐字节摘要，网格、特征和动作掩码全部一致。

关闭共享的同输入重放中，基线与实现的吞吐分别为 Godot 851.0 与 850.7 消息/秒，pysim 2,651.9 与 2,674.8 消息/秒。另在实现版本中对 120 张随机图的同一角色交替测三轮 Python 观测投影，关闭时中位数约 49,713 次/秒，开启时约 26,266 次/秒。后者单独测量内核观测构建。

## 验证与交接

- `./tools/verify.sh` 通过，含 66 项 PASS 和 765 项 pysim 测试（188.53 秒）。Node.js 由 `SIM_FRONT_NODE` 指定。
- `./tools/verify.sh --native sim_observation behavior_simulation scene_model node_codec project_storage scene_export character_vision_ui` 定向通过，角色视野 UI 有 60 项 headless 检查、68 项 native 检查。
- `uv run --project pysim --extra torch --locked pytest pysim/torch_tests` 有 40 项通过，仍有一条 PyTorch 缺少 NumPy 的提示。
- `git diff --check` 通过。验证日志、三链路摘要、旧场景重放与吞吐探针均保存在 `.godot/wander-faction-perception/phase2/`。
- 交付范围是 `b708d54..ed3fb5e` 的阶段 2 实现及本汇报。请 Claude Code 验收 AC4–AC7。

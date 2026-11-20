# wander-faction-perception 阶段 1 执行汇报

- 任务 ID：wander-faction-perception
- 日期：2026-11-20（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：待 Claude Code 验收
- 依据：[执行计划](004-wander-faction-perception-plan.md)（`bb9aed9`）及本轮阶段 1 授权
- sim-front 基线：`bb9aed97e44788354bc7c195c10a093f0b3eba54`
- sim-front 实现与验证版本：`56e5965704d345b22fcfe88937efdd97fad91324`。本汇报和索引同提交
- 下一接手者：Claude Code

| 验收项 | 结果与证据 | 状态 |
| --- | --- | --- |
| AC1（D1、D3） | Godot 与 pysim 共用 4 组、20 个完整 64 位输出向量，按回合 seed 与行动优先级初始化角色流。两端 start / reset 拒绝非法 seed 并指出 field，面板原样中转并显示显式值。Session 和 BatchEnv 接受 seed，协议仍为 v5 | 已完成 |
| AC2（D2） | wander 节点与两个模板可从编辑器选用，Inspector 显示区域引用与惯性。两端验证回区寻路、阻挡与区域筛选、惯性、无候选和空引用。新属性覆盖模型、编解码、存取、导出与 Schema，导出仍为 v8 | 已完成 |
| AC3（D6） | 内部和两条面板链路获得逐字节一致的游走、合法种子和拒绝记录。两个内核均测试同 seed 重置复现、不同 seed 行为变化和省略 seed 的回合号语义。135 个未使用游走的场景通过基线回归。完整验证和 diff 检查通过 | 已完成 |

## 规则与兼容

游走在回区时走最近可达区域格，BFS 的扩展顺序为 up、down、left、right。区域内沿用该顺序列举候选。无候选和回区时取 0 个随机数。上一个已结算动作的方向仍可选时，先取一项做惯性判定。未沿原方向时，再取一项选择候选。取样用每个 SplitMix64 字的高 32 位取模。明确指定 0% 或 100% 不跳过有资格的惯性抽取。

面板自己的按钮继续发无种子消息。编辑器收到带 seed 的首次外部 start 时，从初始场景建立指定种子的回合，使第一个行为树决策使用正确的流。BatchEnv 构造和 reset 接受整数或按副本给出的列表 / 元组，重置前校验整个种子批次。自动 reset 用对应的新回合号。

两个角色属性的默认值在节点文件中保留，在 v8 导出中各自省略。旧导出因此保留原字段和顺序。类型登记的区域引用只接受 area，惯性为 0–100 的整数。规则、属性、可选字段和 Python 入口已同步行为树、场景格式、协议和 Python 仿真文档。

## 逐字节对拍

固定现有随机生成流程，120 个内部随机用例中有 30 个增加游走角色和显式 start / reset seed。面板沿用前 20 个随机用例，各覆盖其中 5 个。两条面板链路还从真实日志检查种子摘要。

| 链路 | 随机 / 固定用例 | 含游走用例 | 游走角色成功移动 | 拒绝的非法 seed |
| --- | ---: | ---: | ---: | ---: |
| 内部链路 | 120 / 35 | 30 | 801 | 60 |
| Godot 经面板 | 20 / 35 | 5 | 84 | 10 |
| pysim 经面板 | 20 / 35 | 5 | 84 | 10 |

三个覆盖汇总均完整且逐字节比较全匹配。红蓝九张规范图沿用独立的三链路对拍。协议 Schema 的全量用例覆盖检查也通过。

另用基线与实现提交各自的 Godot 生成夹具，并用各自的 pysim 重放无游走场景。126 份导出直接逐字节相同。9 个逻辑夹具每次生成都会分配新 UUID，在重放前只把两侧 UUID 固定成同值。以同样的输入重放 135 张图（含 key_door）后，135 份导出与 9,564 条 v5 服务端消息都通过按场景计算的逐字节 SHA-256 比较。初次生成的 UUID 差异单独留在日志中。

## 验证与交接

- `SIM_FRONT_NODE=<本机 Node.js 路径> ./tools/verify.sh` 通过，0 个失败套件，pysim 749 项通过（185.32 秒）。三个覆盖汇总位于 `.godot/pysim-parity/summary.json`、`.godot/pysim-gateway-parity/summary.json`、`.godot/protocol-schema/coverage.json`。
- `./tools/verify.sh --native behavior_tree_ui` 通过，headless 与 native 各 63 项检查。
- `uv run --project pysim --extra torch --locked pytest pysim/torch_tests` 通过 38 项。PyTorch 提示当前可选测试环境未安装 NumPy。
- 上述验证及回归均针对已提交实现 `56e5965`。验证与旧场景回归的脚本、版本、原始摘要和日志位于 `.godot/wander-faction-perception/`。基线至交接的 `git diff --check` 通过。
- sim-front 红蓝生成器与规范示例保持基线，sim-rl 未写入。共享感知和 sim-rl 接入分别留待阶段 2、3。

请 Claude Code 复核 AC1–AC3。提交均保留在本地。

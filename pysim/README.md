# pysim

Python 3.12+、标准库内核，读取 sim-front 导出的 sim-scene 8，提供 sim-protocol 5 的进程内接口。

```sh
uv sync --locked
uv run python -m pysim check /absolute/scene.simscene.json
uv run python -m pysim run /absolute/scene.simscene.json --steps 10 --seed 0
uv run pytest
```

已支持 none / capture / fps 全部规则：formatInput 由外部决策，directInput 原地 wait，behaviorTree 自动执行四个模板或自定义树。包括 attack、health、出局 / 掉落及自动结束；reset 重建全部运行状态。可选 pysim.rl 提供按权限编码的张量、固定角色槽位的批量环境、时限 / 自动 reset、奖励回调与训练示例。

```sh
uv sync --extra torch --locked
uv run --extra torch --locked pytest torch_tests
uv run --extra torch --locked python examples/train_fps.py --device cpu
```

核心 tests 与可选 torch_tests 分开运行；设备、接口、通道表和性能记录见[完整说明](../docs/python_sim.md#pytorch-适配与批量环境)。

安装、加载校验、字典 / 行消息、严格 JSON、对拍和模块对应见[完整说明](../docs/python_sim.md)。本包通过 pysim.gateway 提供本地 TCP 入口；只读导出、不读编辑器项目、不计算奖励。仿真运行不需要 Godot；pytest 的逐字节对拍需要 Godot，verify.sh 禁止跳过。

Grisu2 编码算法的来源与许可证见 [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES)。

本地中间件与监控：`uv run --project pysim python -m pysim.gateway --godot 5577`，或使用 `--scene /absolute/scene.simscene.json` 承载 Python TCP 会话。外部默认连 5578，面板在 8765，可用 `--record` 持续追加原始 JSONL；详细用法见[中间件与监控面板](../docs/python_sim.md#中间件与监控面板)。

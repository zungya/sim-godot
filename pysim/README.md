# pysim

pysim 是 sim-front 仿真内核的 Python 实现。它读取编辑器导出的场景文件（sim-scene 8），在 Python 进程里提供与 Godot 内核相同的消息接口（sim-protocol 5）。运行时不需要 Godot，只依赖 Python 3.12 标准库。

两套内核的输出完全相同，JSON 的每个字节都一致。测试会让两边运行同一批场景和动作并比较输出，下文称为「对拍」。

- 支持全部交互规则（none / capture / fps）、行为树和 attack、health、出局与掉落、自动结束。
- formatInput 角色由外部决策，directInput 角色原地等待，行为树角色自动行动。
- 只读导出文件，不读编辑器项目，不计算奖励。

## 常用命令

在本目录下运行：

```sh
uv sync --locked
uv run python -m pysim check /absolute/scene.simscene.json             # 校验并概括场景
uv run python -m pysim run /absolute/scene.simscene.json --steps 10 --seed 0   # 用随机动作跑一回合
uv run pytest                                                           # 核心测试，含与 Godot 的对拍
```

对拍测试会调用 Godot，所以 `pytest` 需要本机装有 Godot；`../tools/verify.sh` 也会运行它，不允许跳过。

## 监控面板

在仓库根目录运行：

```sh
uv run --project pysim python -m pysim.gateway
uv run --project pysim python -m pysim connect /absolute/scene.simscene.json
```

第一条启动本机监控面板。仿真进程连它的仿真端口 5577：编辑器、`run_sim.gd --connect`，或用第二条命令把导出场景作为仿真进程接入。外部程序连 5578，网页在 8765。`--mode external` 让面板一开始就转发给外部程序，`--record` 把全部收发追加写入 JSONL 记录文件（记录格式版本 2）。详见[面板中间件](../docs/python_sim.md#面板中间件)。

批量训练直接在进程内使用 `Session` 或 `pysim.rl`，不经过面板。

## 可选：PyTorch 批量环境

`pysim.rl` 提供按观测权限编码的张量、固定角色槽位的批量环境、时限与自动 reset、奖励回调和训练示例：

```sh
uv sync --extra torch --locked
uv run --extra torch --locked pytest torch_tests
uv run --extra torch --locked python examples/train_fps.py --device cpu
```

`torch_tests` 与核心测试分开运行。设备支持、接口、通道表和性能数据见[PyTorch 适配与批量环境](../docs/python_sim.md#pytorch-适配与批量环境)。

## 更多

- 加载校验、字典与 JSON 行接口、严格 JSON、对拍方法和模块对应：见 [Python 仿真](../docs/python_sim.md)。
- 浮点数编码所用 Grisu2 算法的来源与许可证：见 [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES)。

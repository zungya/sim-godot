# pysim

Python 3.12+、标准库内核，读取 sim-front 导出的 sim-scene 6，提供 sim-protocol 3 的进程内接口。

```sh
uv sync --locked
uv run python -m pysim check /absolute/scene.simscene.json
uv run python -m pysim run /absolute/scene.simscene.json --steps 10 --seed 0
uv run pytest
```

已支持 none / capture / fps 全部规则：formatInput 由外部决策，directInput 原地 wait，behaviorTree 自动执行四个模板或自定义树。包括 attack、health、出局 / 掉落及自动结束；reset 重建全部运行状态。PyTorch 适配在阶段 3。

安装、加载校验、字典 / 行消息、严格 JSON、对拍和模块对应见[完整说明](../docs/python_sim.md)。本包不提供 TCP 服务端、不读编辑器项目、不计算奖励。仿真运行不需要 Godot；pytest 的逐字节对拍需要 Godot，verify.sh 禁止跳过。

Grisu2 编码算法的来源与许可证见 [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES)。

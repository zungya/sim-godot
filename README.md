# sim-front

sim-front 是用 Godot 4.7 写的兵棋场景编辑器。你可以在底图上画地形、摆放角色、物品和摄像头、编写规则，然后：

- **在编辑器里直接运行仿真：** 人工操作角色，或观察行为树角色自动行动；
- **分析入侵路线：** 在 Analyse 模式下比较最快、最隐蔽、最脆弱等几类路线；
- **接入外部程序：** 外部程序通过 TCP 上的 JSON 行协议（sim-protocol v5）替角色做决策，所有消息都经过本机的监控面板中转；
- **导出给 Python 使用：** 导出的场景文件可以由 `pysim`（仿真内核的 Python 实现）直接运行，用于批量测试和强化学习训练。

## 快速开始

需要 Godot 4.7。用 Godot 打开 [project.godot](project.godot) 按 F5，或在仓库根目录运行：

```sh
godot --path .
```

程序从项目管理页开始，在这里新建或打开项目。macOS 上 `godot` 可换成 `/Applications/Godot.app/Contents/MacOS/Godot`。

要用 Python 仿真、监控面板或外部程序，再安装 [uv](https://docs.astral.sh/uv/) 并同步依赖：

```sh
uv sync --project pysim --locked
```

完整的使用步骤见 **[使用说明](docs/instruction/usage.zh.md)**（[English](docs/instruction/usage.en.md)）。

## 文档

| 想做什么 | 看哪里 |
| --- | --- |
| 学会使用编辑器、运行仿真、接入外部程序 | [使用说明](docs/instruction/usage.zh.md)（[English](docs/instruction/usage.en.md)） |
| 编写外部程序 | [formatInput 信息接口规范](docs/instruction/formatinput-interface.zh.md)（[English](docs/instruction/formatinput-interface.en.md)） |
| 查场景文件、导出格式和协议的精确定义 | [场景格式](docs/scene_format.md)、[仿真外部协议](docs/sim_protocol.md) |
| 用 Python 运行仿真或训练 | [Python 仿真](docs/python_sim.md) |
| 修改或扩展编辑器 | [开发与验证](docs/development.md)、[架构](docs/architecture.md) |
| 生成 Windows / macOS 包、迁移到 Windows | [打包与平台说明](docs/packaging.md) |
| 查看全部文档 | [文档导航](docs/README.md) |

## 开发

- **开发约定：** 见 [AGENTS.md](AGENTS.md)。
- **开发预览：** 在 Godot 编辑器里打开 [tests/scenes/workspace_preview.tscn](tests/scenes/workspace_preview.tscn) 按 F6，或运行 `godot --path . res://tests/scenes/workspace_preview.tscn`。它会打开一个带示例底图的项目，保存在 `user://workspace_preview_v10`。
- **自动验证：** 运行 `./tools/verify.sh`；改动界面时加 `--native`。需要 Godot、uv 和 Node.js，详见[开发与验证](docs/development.md#验证)。
- **开发记录：** 各任务的计划和结论按日期存放，入口是[代理交接索引](docs/agent/README.md)。

## 当前格式版本

| 格式 | 版本 |
| --- | --- |
| 节点文本 sim-node | 9 |
| 项目清单 sim-project | 10 |
| 场景导出 sim-scene | 8 |
| 外部协议 sim-protocol | 5 |

当前处于开发阶段，格式不向后兼容：旧版本的项目会被拒绝打开，需要重建。验证环境为 Godot 4.7.2、macOS。

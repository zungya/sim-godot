# 后续规划

[返回 README](../README.md) · [当前架构](architecture.md) · [开发与验证](development.md) · [场景格式](scene_format.md)

当前已实现项目管理、底图校准、地图切换、场景树与显隐、地形编辑、通用 Inspector、节点文本草稿、事务、撤销 / 重做、保存 / 重开、损坏文本修复、外部修改检查、结构化诊断、场景导出与 schema。下文先注明相关已完成能力，再列出尚未实现的方向。

## 对象放置与专用属性

camera / object / character 的放置与移动、camera 检测帧、jump 两端点、detection / area 选区及通用占位已实现。规则阶段 1 已实现 when / conditions / actions 登记格式、区域进出、开关门、出局时机、终端与自定义信号，Godot 与 pysim 同步。signal-gateway 阶段 1 已统一为 signalFormatOut 的实例字段声明、固定发送字段、跨节点原子同步及协议 v5；Godot / pysim 同步。阶段 2 的监控中间件与网页面板也已完成。规则阶段 2 提供 Inspector 的登记行编辑、实体反向引用组、预填模板、引用转到及通道快速新建；Script 仍可编辑完整规则。

character 的属性、阵营、Action 栏、唯一 Priority 交换、数量上限、单格放置 / 移动、含地形遮挡的视野计算与画布高亮已实现；camera 和 detection 同样保存阵营。拾取、定时、触发、信号及 camera 检测帧的运行语义已接入仿真。剩余对象工作：area 的其他专用细节、物品种类 / 图标区分、可视化事件图和更多信号输出目标；开关门语义已实现。

新增对象类型在 NodeTypes 登记 parent 与完整 PropertySpec；给已有类型加属性也修改登记项，并决定 sim / requires、默认值和范围。树、通用 Inspector、文本、项目存储、导出及 schema 自动读取登记；额外关系进入 SceneRules，只有专用交互才添加 CanvasTool 或 Inspector 分组。扩展同时补往返、失败不修改、引用和导出测试，按[开发流程](development.md#扩展节点类型与属性)更新格式文档。新增属性补默认值，改变含义或收紧范围按[版本规则](scene_format.md#格式演进)实施。

## 编辑器内仿真与外部控制

编辑器内运行、独立命令行运行器、TCP 外部控制和 Python 示例客户端已实现。仿真状态与编辑文档隔离，控制与观测规则见[协议 v5](sim_protocol.md)。训练、评估、策略决策在外部。

- 开始运行时用 SceneExport.encode 获得初始场景，仿真状态是独立数据，不修改冻结的 SceneDocument；停止后丢弃运行状态。
- 编辑器内仿真与外部读取方使用同一导出结构，新增模拟属性登记 sim=true，同时进入双方输入。
- 初始场景先发送，之后按步发送运行状态并请求动作；消息使用稳定对象 id，不用名称或数组位置。每角色可选 local、map、global 三档观测等级。
- 仿真规则放在不依赖 UI 的 core 模块，便于 headless 批量运行。
- 场景时间按每 tick 60 份的整数单位计，角色耗时按 Quota 计。占位、单格地形摧毁、事件触发和现有对象行为由内核统一处理。

行为树阶段 1–3 已实现固定 behavior 分类、共享 behaviorTree、角色路线与观测属性、严格格式校验、四个模板、协议 v5，以及确定性评估、寻路和记忆。behaviorTree 在所有宿主由内核自动执行；Inspector 支持中文树形编辑、四种模板与路线点列表，画布支持路线添加 / 拖动和编号连线，运行页签查看节点路径与记忆；Script 可编辑完整数据，详见[行为树格式](behavior_tree.md)。交互规则阶段 1–2 已实现地图规则登记、追逃抓捕、fps 攻击 / health、出局 / 掉落、协议 v5 与自动结束，见[交互规则](interaction_rules.md)。角色 Action 栏同步显示共享只读 attack，运行页签可查看所选 / 待输入角色的 health 和出局原因；捕获和攻击不再列为未实现内核。

Python 原生仿真阶段 1–3 已提供 uv 工程、严格导出加载、完整内核、行为树、none / capture / fps 规则与协议接口，默认验证含 120 份随机场景与 35 份定点场景的真实 Godot 对拍；可选 PyTorch 张量 / 批量环境、奖励回调与示例训练已实现，附 CPU / MPS 验证和性能记录，见 [Python 仿真](python_sim.md)。影响导出或仿真的功能必须在同一任务同步 pysim。

signal-gateway 阶段 1–2 已实现对外通道固定字段与本地面板的原始记录、离线浏览。gateway-hub 阶段 1–2 把面板改为唯一枢纽：编辑器宿主、Godot 命令行运行器与 `pysim connect` 都主动接入面板的仿真端口，外部程序只连面板（默认 5578）；面板有人工输入 / 外部程序两种模式、开始 / 结束 / 重置 / 关闭、人工表单、重复 start 吸收、网页启动 pysim 与记录 v2。编辑器的「运行」在面板未运行时自动启动它并接入。内部链路与经面板两类对拍都逐字节一致，见 [面板中间件](python_sim.md#面板中间件)。记录中的手动转发、外部消息预检标注及面板修改 / 保存外部程序端口均已完成。语言等其他偏好可按登记加入设置分类。

钥匙开门示例与外部训练程序 [sim-rl](../../sim-rl/README.md) 已完成：示例经 Godot 事务生成，PPO 支持进程内 BatchEnv 和经面板训练、评估与编辑器演示。rl-monitor 阶段 1 将 sim-rl 分为 uv 工作区的基础工具与 [key_door 场景包](../../sim-rl/scenarios/key_door/README.md)，以 entry points 登记、显式场景命令使用，当时的检查点版本 2 绑定场景 id；训练算法与结果保持不变。阶段 2 提供 [rl-status / rl-control v1](../../sim-rl/packages/rl-monitor/src/rl_monitor/FORMAT.md) 与标准库本机训练监控：PPO 两种后端写状态、支持暂停，独立示例不依赖仿真；evaluate / play 不接入。transport-perf 已完成运行器等待、Python 编码、面板按需格式化与外部客户端解析优化，协议提供 [JSON Schema 2020-12](sim_protocol.schema.json)、编码规则和兼容策略。使用步骤与接口说明已有[中文](instruction/usage.zh.md)和[英文](instruction/usage.en.md)；性能数据见 [Python 仿真](python_sim.md#传输性能记录2026-11-12)。后续若需提高训练吞吐，应独立研究训练循环。

## 文件工作流

- 另存为、项目 / 地图导入、页签关闭与重排 UI。
- 自动保存、崩溃后的草稿恢复与更丰富的损坏清单修复。
- 历史版本浏览 / 回退，以及节点版本和资产的保留 / 清理策略。未经策略确认不删除未被当前清单引用的文件。
- 开发阶段不兼容变更只升版本并拒绝旧版本，旧项目重建，不建立迁移或兼容框架。

## 网格、底图与地形

- 已建地图再次校准、底图替换和变更处理。
- 对齐辅助、测量单位与输入辅助、按需求扩展图片格式。
- 自定义地形种类及更多编辑属性，保持预设、登记规则、文本与导出一致。
- 更丰富的占位和跨对象关系，保持事务整体成功或整体拒绝。

正常产品入口保持空项目；开发预览和临时测试项目分别管理。

redblue-scenarios 阶段 2 的[红蓝场景包](../../sim-rl/scenarios/redblue/README.md)增加九个红方任务、独立种子流抽图、正式基线与逐图评估，检查点版本 3 绑定单图或图集清单。蓝方任务已实现，训练暂不登记；不改 key_door 的任务、网络或结果。固定预算可学习性实验的实际结果与待决策项见[阶段 2 执行汇报](agent/2026-11-18/006-redblue-scenarios-phase-2-execution.md)。

redblue-learnability 将红蓝场景包接入 v3 地图集，以 validation 选择配置，逐图报告采样与贪心结果。追逃红方到达出口才算成功，抓捕或超时算蓝方成功。检查点 v4 保存网络、gamma 和三个划分的清单摘要。实施、实验结果与待决策事项见[阶段 2 执行汇报](agent/2026-11-18/011-redblue-learnability-phase-2-execution.md)。

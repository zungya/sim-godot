# 阶段 5：损坏场景修复与诊断视图

## 完成内容

### 首个提交：阶段 4 验收修复 X1–X4

- X1：浮点 / vec2 的 SpinBox 步长为 0，箭头增量另设。向量每个分量独立提交，另一个分量直接取冻结节点中的值。真实输入覆盖多位小数、未编辑字段保存不变和一次撤销。
- X2：显示名、数值后缀与枚举项显示名放入 PropertySpec / NodeTypes；通用行读取注册表，不再按属性名分支。测试使用新属性名检查显示元数据，保留既有单位。
- X3：本阶段触及的汇总断言记录失败项，Inspector 布局失败消息列出窗口尺寸；后续新增汇总检查沿用此方式。
- X4：EditorContext 在 document_edited / document_replaced 前恢复选择，在信号之后再发 selection_changed。状态层回归在撤销新建节点的 document_edited 回调中读取 map，并核对信号顺序；删除 ScriptController 的临时选择缺失判断。
- 用户要求测试报错即停：VerifySuite 的断言失败直接 abort，日志钩子捕获运行 / 脚本错误后结束；保留 20 秒无进展检测与 runner 的最终时限。错误探针验证非零退出、报告失败项 / 文件行号，并清理临时目录，不等待 finish。

首个提交验证：editor_state 633 项、terrain_inspector headless / native 各 35 项，全部通过。故意触发断言失败 / 脚本错误的探针分别在 0.16 / 0.17 秒内以退出码 1 结束，临时目录清理。日志在 `.godot/phase5/x1-x4.log`（editor_state 最终通过）、`x1-native.log` 与 `abort-{assertion,script}.log`。开发中一次测试局部变量重名导致解析失败，进程立即退出，改名后回归通过。

## 阶段 5 主体

正在实施损坏文本编辑、outline 树、Validation 分组定位与无底图提示。阶段结束后补充完整验证、偏差与验收自查。

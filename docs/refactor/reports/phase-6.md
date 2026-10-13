# 阶段 6：画布工具插件化

## 首个提交：阶段 5 验收修复 Y1–Y6

此提交先于所有画布工具改动，单独供验收。阶段 5 验收文档及设计修订已在 `7b366e6` 提交。

- Y1：属性行只提交当前有焦点的输入框，vec2 只提交有焦点的分量。真实输入回归覆盖专注模式、Node 页签隐藏 Inspector 后撤销 / 保存，以及可见 Inspector 同帧撤销 / 保存；核对模型对象、历史序号、redo 与磁盘数值不变。
- Y2：float / vec2 步长 0.0001，编辑分量取 `round(v * 10000) / 10000`；percent 步长 1，提交 `round(v) / 100`。保留 X1 的兄弟分量精度检查，新增 2.3 文本、三次箭头后的 1.3 模型 / 编码、未编辑全精度浮点及百分比、7% 提交检查。
- Y3：`EditorContext.reveal` 检查正常文档节点 / 损坏文档原文是否存在，再激活与选择。真实 FileSystem 点击保存后撤销新建的节点文件，选择保持不变；不存在的诊断目标也不激活其他文档。
- Y4：Validation Tree 开启 allow_reselect；真实输入在选择别的树节点后再次点击同一诊断，仍定位节点与行号。
- Y5：保存先检查清单，应用全部草稿，再检查剩余损坏文档。测试覆盖防抖通过但尚未 Apply 的损坏场景，直接点击 Save 整体修复并引用新 revision；原有修复前 / 部分修复失败检查保留。
- Y6：删除 set_document 未使用的 editable 参数；Output / Validation 汇总统计各自范围的全部诊断，列表仍按 severity 过滤；VerifySuite._abort 交给 _finalize 清理临时项目，防止同帧后续写入重新创建目录。

## 首个提交验证

`./tools/verify.sh --native terrain_inspector document_edgecases editor_state` 的受影响套件全部通过；数值用例修正后单独重跑 `terrain_inspector --native`，最终 40 / 40 checks。document_edgecases 48 / 48、editor_state 633 / 633，均 0 failures；`git diff --check` 通过。开发中的失败套件均自行立即退出，未等待 runner 超时。

## 本阶段主体

待实施工具注册、绘制工具、测量 / 偏移工具及 MapView 路由拆分。阶段结束时补充完整验证与验收自查。

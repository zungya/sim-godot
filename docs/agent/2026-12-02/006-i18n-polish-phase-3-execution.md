# i18n-polish：阶段 3 执行汇报

- 任务 ID：i18n-polish
- 日期：2026-12-02（Asia/Singapore）
- 内容作者：Codex
- 当前角色：执行者
- 状态：已完成，待 Claude Code 验收
- 依据：[原计划](../2026-12-01/007-i18n-polish-plan.md)（ac47f92，阶段 3）及用户本轮指令；[阶段 2 验收单](005-i18n-polish-phase-2-review.md)（6b45219，纳入 N7、N8 a–b，酌情处理 N4–N6）。
- Git 基线：6b4521980a514424447a526c8150a469d0235e4f（master）
- 实际提交范围：基线之后、本报告同一提交中的代码、测试、正式文档与索引；提交号由报告的引入提交解析，不预填自身 SHA。
- 下一接手者：Claude Code（阶段 3 验收）

## 完成与证据

| AC / ID | 改动与实际结果 | 证据 | 状态 |
| --- | --- | --- | --- |
| AC-U1 | 静态 MapTabs / MapTab 模板，以 session uid 保留实例；200–96 等宽缩放，达到下限才滚动；独立 + 跟随末页或固定在右侧；状态位固定为信息按钮 / 修改圆点，名称省略且 tooltip 保留全名、网格和格长；切换已可见地图不滚动 | map_tabs 的真实点击、十张长短名称地图、1440×900 / 960×600 下的位置、宽度、实例与滚动量对照；保存和重开 | 已完成 |
| AC-U2 | 37 处场景字号覆盖全部移除，使用主题类型变体；动态分析表和掩码按钮也不再覆盖字号。新地图两个并列选项使用相同区块标题层级，删除重复的大标题 | i18n 源码扫描、i18n_ui 双语布局检查及人工截图核对 | 已完成 |
| AC-U3 | 纯黑表单先拒绝非法列 / 行 / 总数 / 格长；创建 RGB8 黑色 PNG、每格 32 px，超长时统一降低整数像素，最长边不超过 16384；完整上边作测量线，真实长度为列数 × 格长，偏移 0。沿用资产哈希导入和建图；无论建图结果如何都清理自己生成的临时源 | 新增 new_map 套件，已登记 headless / native；覆盖表单输入、原生黑色像素、校准、资产去重、临时源、保存重开、改行列、第二次保存字节稳定及 10000×1 缩放；既有 project_storage 回归 | 已完成 |
| AC-U4 | 删除正文 StrengthHint，强度选择框右侧 ? 打开静态 PopupPanel；三档说明包含方法、修正轮数与相对耗时，另有启发式最优性说明；风险换算例子保留 | i18n_ui 在两种语言下真实点击 ?、Esc 和框外关闭；原生检查四行完整可见 | 已完成 |
| N7 a | 英文短标签改为 Bal / Fast / Stl / Weak / Cust；中文恢复折 / 快 / 隐 / 脆 / 自，不与 Hide 操作共用条目 | i18n_ui 中文检查；中英说明同步 | 已完成 |
| N7 b | 强度选项与完成状态用 analysis_strength 上下文，中文统一低 / 中 / 高；核心走廊警告仍用默认 Low → 低档 | i18n_ui 同时核对上下文和默认译文 | 已完成 |
| N7 c | 合并句用 analysis_summary 上下文的分隔符，中文恢复「：、；。」，移除「相同」前多余空格；英文句子保持原样 | i18n_ui 中文合并 / 不合并句检查 | 已完成 |
| N8 a–b | 删除无引用的旧线程错误前缀 PO 条目及本阶段替换掉的旧文案；英文说明中的地图新建按钮改为 ASCII +，中文对应位置也同步 | PO 与两份说明核对 | 已完成 |
| N4 | 分析 Route 按钮 / 列名、Timeline / Analysis / Simulation 页签用专属上下文翻译；固定登记名称不变。保留 DockTabs 初始 authored title，禁用后重新启用不再回退为 InspectorPanel / NodePage | i18n_ui 的中英文页签及来回切换检查；project 的增删页 / 重新挂载回归 | 已完成 |
| AC-G1 | 全量 native 验证、额外 display 检查与 diff 检查 | 见下文最终结果 | 已完成 |

## 字号逐项归入

主题集中定义 Small 11、Secondary 12、Body 13（默认）、Section 15、Title 18；项目管理页展示标题保留 Display 32。派生的 DimLabel 变体保留原来的次要文字颜色。分析结果表体与表头统一 12。

| 原场景 | 原字号 / 处数 | 归入 |
| --- | --- | --- |
| map_view | 22、14、12×2 | Title 18、Body 13、Secondary 12 |
| collision_mask_editor | 11 | SmallButton 11 |
| inspector_property_row | 12 | SecondaryDimLabel 12 |
| analysis_timeline_panel | 12 | SecondaryTree 12 |
| output_panel | 12 | SecondaryRichTextLabel 12 |
| statusbar_panel | 12×11 | SecondaryLabel 12 |
| toolbar_panel | 12、11 | SecondaryButton 12、SmallButton 11 |
| project_manager | 18、12、32、15、20×2 | Title 18、Secondary 12、Display 32、Section 15、Title 18 |
| node_script_panel | 13 | BodyCodeEdit 13 |
| settings_window | 18 | TitleLabel 18 |
| terrain_preset_card | 12 | SecondaryDimLabel 12 |
| grid_init_window | 20、14×3 | Title 18、Body 13 |
| new_map_dialog | 17 | 删除重复大标题；两个选项统一 Section 15 |
| viewport_workspace | 13、11 | 地图页签继承默认 Body 13；路径 SmallLabel 11 |

画布按比例绘制的坐标、角色和标记不属于控件字号，本阶段不改。

## 验证与偏差

最终完整命令：

```sh
SIM_FRONT_NODE=/Users/zungya/.nvm/versions/node/v25.9.0/bin/node ./tools/verify.sh --native --display
git diff --check
git diff 6b45219 -- pysim editor/core/sim editor/core/scene docs/scene_format.md
```

最终运行退出码 0：**130 个 PASS（含资源导入、pysim、原生与 display），0 个失败套件**。日志为 `.godot/i18n-polish-phase3/verify-native.log`，对应 130 份原始日志另存于 `.godot/i18n-polish-phase3/verification-final/`。

- pysim：737 passed，174.68 秒，包含真实内核、面板与 gateway 对拍。
- new_map：headless 20 / native 21 checks；map_tabs：26 / 26 checks。
- i18n：45 checks；i18n_ui：headless 100 / native 104 checks；project_storage：505 checks。
- native_display：12 checks；其余既有 headless / native 套件全部通过。
- `git diff --check` 通过；上述受保护路径的 diff 为空。
- 真实 settings.cfg、gateway.json 的存在性、SHA256 与 mtime 均与运行前相同，见 `settings-before.json` / `settings-after.json`。

- 运行前通过 IOConsoleUsers 确认屏幕未锁定，记录在 `.godot/i18n-polish-phase3/screen-before.json`。
- 最终运行开始时记录 41 份非文档文件的 SHA256，清单为 `.godot/i18n-polish-phase3/verified-source-hashes.json`。最终验证期间未修改这些文件。
- 人工截图与临时探针：`.godot/i18n-polish-phase3/`，`en / zh_CN` 的 `1440 / 960` 画布、新建地图和说明弹窗；不入库，自动套件不输出截图。
- 局部检查曾发现并修复：首次打开时自动换行引起窗口高度膨胀；同词上下文目录校验；DockTabs 动态增加页的标题回退。最终全量重新运行，不用失败轮次作为交付证据。
- headless 的 PopupPanel 被虚拟显示器限制为 1×1，四行几何与紧凑高度只在 native 检查；两种运行方式都检查内容与真实关闭操作。
- 格长和测量长度继续受项目已有的绝对值不超过 1e15 的登记数值约束，直接复用属性校验；没有夹取、迁移或新增格式。
- N5 未做全局分隔符改写：本阶段地图尺寸沿用 ×，其他固定英文消息和已有文案的 ` - ` / ` · ` 保持原样，避免扩大成文字清理任务。N6 没有触发大批量诊断场景，未增加基准或修改反向模板匹配。
- 没有修改计划、仿真、pysim、观测、导出、协议或 schema，没有执行阶段 4；不启动真实浏览器，不写真实设置，不关闭用户 Godot 编辑器。

## 文档同步

- `docs/instruction/usage.en.md` / `usage.zh.md`：两条建图路径、黑底像素与资产规则、浏览器页签和状态位、? 说明、修正后的短标签 / 强度 / 合并句；中文 Route 操作改为当前的「路线」。
- `docs/i18n.md`：msgctxt 使用方式、同词分类、默认 Low 与强度上下文的区别、统一字号层级。
- `docs/architecture.md`：MapTabs / MapTab 的身份与滚动边界；表单 → Workspace → ProjectController / GridInitWindow 的组装；黑底沿用资产导入；说明弹窗常驻。
- `docs/development.md`：主题字号规范、新增 new_map 套件、页签与双语 UI 回归范围，以及 headless / native 验证约定。

## 测试断言调整

- map_tabs 与 workspace_preview：+ 从最后一个 TabBar 条目变为独立按钮，改为点击 add_button，计数只包含地图；保留原来的相机、选择、重名、校准取消、关闭和重开验证。
- workspace_slice：修改标记改查固定状态位的数据，不再要求名称里有 (*)；Save 按钮的修改状态断言保留。
- analysis_polish_ui：原强度介绍断言改查弹窗中的 High 行，保留对 Fastest / Balanced、相对耗时和旧「3–5」措辞的检查。
- i18n：目录消息列表含上下文分隔符，校验占位符时按 context + source 查译文；增加 .tscn 字号覆盖扫描。分析核心已有断言未修改。

## 交接

本报告、正式文档、实现和测试同一提交，标题为 `[Codex][execute] i18n-polish: 阶段 3 完成地图页签与界面细节`。请 Claude Code 验收 AC-U1–AC-U4、AC-G1，以及 N7、N8 a–b 和 N4。未推送；阶段 4 未开始。

# 阶段 2 验收

审查范围：`refactor-p1..refactor-p2`（784e681）。验收方本地重跑 `verify.sh`：25 组全部 PASS，`project_storage` 475 项，其余各组与报告一致。

## 结论：通过，附 3 项小修复

存储层符合 design.md 第 7 节：

- 清单是唯一提交点；指纹在保存前、清单提交前各核对一次。
- 节点文件复用，混合 revision 可以读取。
- 损坏场景只保留文本，不构造替代模型。
- 资产按内容寻址，不覆盖用户文件。
- 写入路径只解析一次，没有回读比对。

测试覆盖扎实，包括符号链接（含悬空链接）、中间段为文件、暂存中途失败等边界。

### 已接受的偏差

- `AssetImportResult` 的字段为 `ok` / `relative_path` / `image` / `diagnostics`。
- 读取快照的指纹使用本次实际读到的字节计算；保存结果的指纹使用写入的字节计算，算法与 `fingerprint()` 相同。
- 清单不能通过校验时，指纹只覆盖清单字节。
- 非空项目的 `current_scene` 必须指向已有场景；空项目必须为空字符串。

### 需要修复

以下修复放在阶段 3 的第一个提交中完成（提交信息 `refactor: phase 2 follow-up`），不需要单独复核，验收方在阶段 3 验收时一并检查。

**S1　项目级诊断与场景诊断不能重复（契约）**

- `load_project` 第 69 行把每个场景的诊断又追加到 `ProjectSnapshot.diagnostics`。阶段 4 的 controller 会把项目级诊断写入 `project` 通道，把场景诊断写入 `scene:<uid>` 通道，同一条诊断在 Output 中会出现两次。
- 修复：删除这次追加。`ProjectSnapshot.diagnostics` 只含目录与清单级诊断，design.md 7.3 已注明。
- 测试：损坏一个场景的节点后，`loaded.diagnostics` 为空，`loaded.scenes[i].diagnostics` 非空。

**S2　清单提交失败时删除临时清单**

- `rename_absolute` 失败（`COMMIT_MANIFEST`）时，临时清单留在项目根目录。外部修改分支已经会删除它，这里保持一致。

**S3　节点 id 规则只实现一次**

- 正则 `^[A-Za-z0-9_.-]{1,128}$` 加上 `.` / `..` 排除，现在有三份：`PropertySpec`、`SceneRules`（每次调用都重新编译）、`ProjectStorage`。这是核心的身份规则，多份实现容易走样。
- 修复：新增 `NodeTypes.is_valid_id(id)`（design.md 4.4 已登记），三处都改为调用它。

### 可选

**S4**　节点文件读取失败（`READ_NODE` / `UNSAFE_PATH`）时，该节点的空文本还会被 `decode_scene` 解析，额外产生一条 `JSON_SYNTAX`（「缺少 JSON 值」）。信息冗余但不算错误。如果能用很少的代码让读取失败的节点只保留读取诊断，可以顺手处理；否则保持现状。

## 下一步

开始阶段 3（编辑器状态层）。第一个提交完成 S1–S3。

# sim-front

Godot 4.7 的兵棋场景编辑器，支持项目文件夹、底图校准、多地图、场景树、地形 / 检测 / 区域选区、角色 / 物品 / camera / jump 放置、节点 JSON 与 Inspector 同步、撤销 / 重做、本地保存和场景导出。支持编辑器内仿真：精确时间调度、移动、转向、视野、directInput、检测事件、定时规则、开门、拾取、摧毁和 jump。

## 启动

用 Godot 打开 [project.godot](project.godot)，按 F5，或在仓库根目录运行：

```sh
godot --path .
```

默认进入 [开发预览](tests/scenes/workspace_preview.tscn)，使用 example 底图与预设网格，项目保存在 `user://workspace_preview_v9`。首次创建示例地图，已有清单时读取已保存项目；点击保存写入该用户目录，仓库 fixture 只提供底图。[底图与比例说明](tests/fixtures/workspace/README.md)。

正常项目管理入口：

```sh
godot --path . res://editor/application.tscn
```

macOS 可用 `/Applications/Godot.app/Contents/MacOS/Godot` 替代 godot。当前验证环境为 Godot 4.7.2 / macOS / Forward+。

## 项目与地图

在项目管理页选择父目录创建项目，或打开已有目录。没有 `project.sim.json` 的目录是空项目；保存后可恢复地图、节点、底图、显隐及当前地图。顶部 Save project、保存菜单或 Mod+S 保存整个项目，Mod 在 macOS 是 Command，其他系统是 Ctrl。

地图页签末尾 ＋、空画布创建按钮或 Mod+N 打开新建地图流程：

1. 选择底图，推荐 PNG。按内容识别 PNG、JPEG、WebP、BMP；macOS 可用系统解码 AVIF / HEIF。
2. 在独立校准窗口测量图片上的线段，填写真实长度与单元格边长（米）。
3. 预览网格，按需拖移底图对齐；最多 10,000 个格子。确认后导入底图副本并创建地图，取消保留原地图。

各地图分别保留视角、选择与坐标显示。场景树右键可删除地图、修改 Grid 行列、在分类下创建对象：

| 分类 | 对象类型 |
| --- | --- |
| staticEntity | terrain（含门）、object |
| dynamicEntity | character、camera |
| semantic | area、jump、detection |
| rule | 规则（rule） |
| signal | 对外信号（signalFormatOut） |

terrain、detection 和 area 支持画布选区；object 支持单格放置与移动；camera 支持单格放置、移动与检测帧选区；jump 支持两点放置、端点移动和画布点选。character 支持单格放置、移动与行动参数；规则在 Inspector 或 Script 编辑当 / 如果 / 执行。树的眼睛修改本地显隐，父层隐藏不改写子节点的开关。修改 Grid 行列保留校准与格长，缩小时在同一可撤销操作中删除 terrain / detection / area 及 camera 各帧的范围外格子；character / object / camera 位置或 jump 端点会越界时拒绝整个缩小操作并提示字段。删除地图需要确认，底图和旧版本文件保留。

## 地形编辑

选中 terrain 后，底部显示 Terrain 种类库，工具栏提供涂选、直线、实心矩形、矩形边缘、擦除与矩形擦除。未加载种类也可编辑选区；拖动只预览，松开一次提交，Esc 取消。画布提示栏显示选区格数。

ground_preset、floor_preset、wall_preset、entrance_preset 提供预设属性。加载 / 切换种类写入该预设，之前的修改可用撤销找回；卸载只清空 kind，保留坐标与当前属性。Inspector 按登记属性显示名称、坐标、显隐、不透明度、RGB、32 位 Layer / Mask、摧毁开关、Quota 耗时。未加载时种类属性禁用；运行时按规则开关门与触发摧毁事件。

两个已加载 terrain 都勾选 IndependentOccupy，且在同一格子有共同 Layer 位时，整个操作被拒绝并提示占用者。四种预设默认勾选；任意一方未勾选或 Layer 为 0 时不占位；隐藏、不透明度、Mask 不改变占位判断。添加格子、加载种类、修改 Layer、文本应用都遵守同一规则。

## 角色与行动参数

在 dynamicEntity 的右键菜单选择 character，点击格子后创建；可以与物品、camera 和地面同格，墙、未打开的门和其他角色会拒绝放置并提示占用者。选择工具点击人形图标可选中，移动工具单击或拖动提交一个可撤销移动；Esc、切节点 / 地图、进入 Script 等会取消待创建。角色图标显示自身颜色、不透明度与初始朝向；隐藏角色或父层时不显示且不能移动。

角色默认红方，camera 和 detection 默认蓝方，Inspector 可选红方 / 蓝方；阵营用于区分敌我，独立于显示颜色。角色的 vision 组可设置初始朝向、视野范围（1–30 格）、角度（1–360°）和贴身感知（0–5 圈）；选中且可见时，画布用角色颜色的半透明填充与轮廓显示视野，不受角色不透明度影响。只有同 Layer、已加载且占位的地形遮挡；墙格本身可见，后面的格子不可见，两面墙斜角相接时不能从缝隙看穿。贴身感知也遵守遮挡规则。高亮不可编辑、不参与点选，移动、参数、地形或网格变化以及撤销 / 重做会更新显示。[完整视野规则](docs/scene_format.md#视野计算)。

朝向三角带深色描边，画在选中高亮之上；默认预览缩放下约 4 像素长、5 像素宽，同格时随人形等比缩小，编辑、放置预览与运行中都可辨认。

controller 组的 Priority 为 1–10，同场景唯一，1 最先行动；新角色取最小空闲值，每场景最多 10 个。下拉列表显示各数字的使用者；选择已用数字会交换两个角色的 Priority，一个撤销步骤同时恢复两者。文本编辑造成重复时拒绝，不自动交换。

Action 按 up、down、left、right、wait、pick、destroy、jump 固定顺序显示。默认前五项，每项 1 quota；可以删除方向或加 pick / destroy / jump，wait 不能删除。耗时严格接受 1–100 的整数；destroy 显示「由目标决定」，jump 显示「由 jump 决定」。Quota 为每 tick 的行动机会数（1–5），Controller 可选 directInput、FormatInput(resp)、行为树；directInput 由界面输入，formatInput 由外部程序输入，行为树角色由内核自动评估和行动。

terrain、camera、object 的 destory / QuotaCost 与 jump 的 QuotaCost 都是 1–100 quota，默认分别为 5 和 1；Collision 组不再有 Priority。camera 帧和 every 规则间隔按 tick。完整行动时间轴和阵营约定见[场景格式](docs/scene_format.md#角色与行动模型)。新增 / 改名的整数输入拒绝小数、非数字和越界值并恢复原值。

## 地图交互规则

选中地图根节点，在「交互规则」选择无（默认）、追逃碰撞抓捕或 fps。只显示所选规则设置，切换时保留其他规则的值；追逃设置捕方红 / 蓝，移动或 jump 撞到对方时抓捕逃方，包括被挡住的移动。fps 可设置公共 health、attack 耗时和伤害（均为 1–100 的整数），角色运行时自动拥有 attack，视野里有敌人才可用；决策时锁定最近敌人，同刻攻击全部生效后再出局。

fps 场景中，每个角色 Inspector 的 Action 栏末尾显示只读 attack 行，列出耗时（quota）和伤害（health）；在地图的 fps 设置中修改，两处立即同步，切换规则和撤销也同步。attack 是共享动作，不保存在角色 actions 中。

「运行」页签优先显示所选角色，未选中角色时显示当前待输入角色；fps 场景显示实时 health。出局角色显示「已出局」、抓捕或击倒原因、对方名称与出局时间。选择其他角色查看时，它的动作按钮禁用；选回当前输入角色即可点击 attack 等动作。Output 记录攻击、抓捕与出局；出局角色从画布消失，不再行动或占格，携带物品掉落在最后所在格。所有 formatInput 角色出局后发送带终局世界事件的 ended，再自动结束编辑器运行；没有 formatInput 时由用户结束。运行不会修改模型、撤销历史或磁盘。完整约定见[地图交互规则](docs/interaction_rules.md)。

## 行为树与观测等级

右键 Behavior 分类创建 behaviorTree，默认采用巡逻守卫。Inspector 用中文树形列表显示节点和参数，可按组合 / 装饰 / 条件 / 动作分组添加子节点、套父节点、删除子树、调整顺序、更换类型及编辑参数；根不能删除，更换类型不能丢弃子节点。顶部模板菜单可整棵替换为巡逻、巡逻守卫、定点守卫或逃跑者。每次操作可单步撤销；整数和目标格非法时拒绝并恢复显示。Script 仍可编辑完整树。

先在角色的「行为树」选择树，再将 Controller 切到行为树；树可共用，被引用时不能删除。选中角色后，用工具栏「路线」点击格子添加点、拖动已有编号点移动，Esc 取消拖动；Inspector 可修改坐标、停留 tick、删除、上移 / 下移或清空。路线模式选择循环 / 往返，画布绘制带编号的点和连线，循环模式连回起点；隐藏角色同时隐藏路线并禁用工具。

行为树角色运行时自动巡逻、追击、记忆最后敌人位置并按树选择动作；空路线且没有可执行分支时 wait。运行中选中角色，「运行」页签显示引用的树名、当前进行中的中文节点路径与记忆，画布保留路线；树和路线编辑均只读，结束后恢复。格式、确定性执行规则与四个模板见[行为树](docs/behavior_tree.md)。

角色 vision 组的「观测」选择仅自身观测（默认）、开局地图 + 自身观测、全局（上帝视角）。formatInput 与行为树使用同一规则：前两者每次只收到自身视野，map 等级还可使用初始地图但排除其他所有角色；global 额外收到全图其他角色、现存物品 / camera 和地形变化。协议为 v5，详细边界见[协议文档](docs/sim_protocol.md)。

## 运行仿真

点击窗口右上角「运行」或 Run 菜单开始，先提交输入并只应用当前地图的草稿；当前地图损坏、草稿错误或场景错误会在状态栏和 Output 说明原因。其他地图的草稿不应用、不丢弃，即使有错误或冲突也不阻止当前地图运行。运行使用当前内存数据，允许未保存修改。

右侧新增「运行」页签，轮到 directInput 角色时自动选中该角色并显示动作按钮、耗时、阵营、Quota、携带物品名称和上个动作结果；点击一个动作提交。移动在耗时结束时生效，被挡住或越界仍会转向并消耗时间；同时到期的动作按 Priority 结算。等待输入时冻结时间，其余时间每秒推进 4 tick。

场景有 formatInput 角色时，开始运行就监听本机 `127.0.0.1`。Run 菜单的「外部端口设置…」设置端口，默认 `5577`，只保存在本机；端口占用时拒绝运行并提示。「运行」页签显示端口、等待连接 / 已连接 / 等待外部决策的状态。一个外部连接控制所有 formatInput 角色，同刻到期时合成一条请求；它与 directInput 的界面输入同时等待，全部提交后才推进。Python 示例加 `--editor` 可连接编辑器并结束一回合：`python3 tools/sim_client_example.py --editor --port 5577 --steps 10`；有人机混合时，还需在界面提交本地动作。

外部程序发 `reset` 会从初始场景重新运行；`end` 或 `close` 结束运行并断开，编辑器继续使用。编辑器点「结束」、切地图或关闭项目前发送 `ended` 通知客户端。连接断开时暂停并在状态栏与 Output 提示；重新连接、收到 hello 后发送 start，可继续当前请求或尚未完成的动作。手动暂停会同时禁用本地与外部动作输入，点「运行」后可重发外部动作。

pick 拾取脚下第一个可拾取物品；destroy 按当前朝向，依次优先选择面前一格的可摧毁 camera、物品、已加载地形格；地形每次只摧毁一个格子，角色不能被摧毁。站在 jump 的 S 上可选择 jump，到 E 后朝向不变。按钮显示实际耗时，无目标时禁用并说明原因。动作提交时锁定目标，完成时才生效；目标先被移除或 jump 终点被占，仍消耗全部耗时并显示失败原因。

运行时所有 camera 循环显示当前检测帧；camera / detection 检测敌方进入、离开，area 检测所有角色进出。规则按文档顺序执行条件与动作，可开关门，或向对外信号通道发送固定字段的信号。打开时地形较淡且不挡路或视线，关门成功后恢复；有占位者时关闭失败。Output 与运行页签记录实际顺序及失败原因，显隐只影响画布。

「暂停」冻结时间并禁用输入，「运行」继续，「结束」返回编辑场景与原来的右侧页签。运行期间可选择、平移和缩放，可切回 Inspector / Script 查看初始只读数据；编辑、撤销 / 重做、增删对象、调整网格和增删地图被锁定。保存和导出仍写入编辑时的场景。切地图或关闭项目先停止；动作不会写回文档、历史或文件。运行没有快捷键、单步或调速。

命令行可通过 TCP 外部策略控制 formatInput 角色：从项目目录选地图，只监听本机 127.0.0.1，默认端口 5577；不限速推进到下一次决策。一条 request 合并同时到期的角色，包含各自观测与全局事件，可选择附带完整世界状态。详细消息、错误重发和观测字段见[仿真外部协议 v5](docs/sim_protocol.md)。

Python 工程可用 `pysim/` 直接加载导出文件并在进程内运行相同消息接口，无需启动 Godot；已支持行为树及 none / capture / fps 全部规则，可选 pysim.rl 提供策略张量、批量环境和 PyTorch 训练示例，详见 [Python 仿真](docs/python_sim.md)。以后影响导出或仿真的功能必须同步 pysim 并通过默认对拍验证。

```sh
godot --headless --no-header --path /absolute/editor -s res://tools/run_sim.gd -- /absolute/project <scene-uid-or-unique-name> --port 5577
python3 /absolute/editor/tools/sim_client_example.py --port 5577 --steps 10 --seed 0
```

运行器就绪后打印一行 JSON；连接后先接收 hello，再发送 start。命令行的 end 结束当前回合并保留连接，reset 从初始场景开始新回合，close 或断开连接退出运行器。Python 示例只用标准库，默认演示随机可用动作、结束与重置；加 `--editor` 只运行一回合，后续回合需重新点「运行」并连接。命令行中的 directInput 原地等待并向 stderr 提示；behaviorTree 由内核自动执行，动作进入世界事件。

外部程序也可统一连接中间件的 `127.0.0.1:5578`，在 `http://127.0.0.1:8765/` 查看双向消息、角色观测 / 回复动作、世界事件和按通道分表的信号，并保存 / 打开 JSONL 记录。来源可选已运行的 Godot 或直接读取导出的 Python，会话空闲时可在面板切换：

```sh
uv run --project pysim python -m pysim.gateway --godot 5577
# 或：uv run --project pysim python -m pysim.gateway --scene /absolute/scene.simscene.json
python3 tools/sim_client_example.py --port 5578 --steps 10
```

Godot 来源需先启动宿主；连接编辑器时示例加 `--editor`。Python 来源每次连接重读导出，中间件可持续使用。面板不发送仿真消息，来源切换不改变当前会话。端口、启动就绪信息、持续记录与生命周期见 [中间件与监控面板](docs/python_sim.md#中间件与监控面板)。

## 物品、区域、camera、detection、jump 与删除对象

在 staticEntity 的右键菜单选择 object，点击单元格后建立物品，一个撤销步骤。选中后工具栏提供选择和移动，操作方式与 camera 相同。物品显示金色图标，使用自己的颜色和不透明度；没有 IndependentOccupy，可以与墙、camera 或其他物品同格。Inspector 含 Visibility、Collision、destory、pickup、property；canBePicked 默认勾选。

property 的自定义属性是有序文本键值列表，可添加、修改、删除、上移和下移，每次操作独立撤销。最多 100 行，属性名 1–64 码位、单行、首尾无空白且区分大小写不重复；值为 0–256 码位单行文本，保留空值和空格。非法输入恢复原值；Enter、失焦、切节点 / 地图、应用或保存会提交当前输入。

在 semantic 下创建 area，用六种选区工具编辑；默认绿色、不透明度 50%，有 Mask，没有检测事件，也不参与占位。

在 dynamicEntity 的右键菜单选择 camera 后，点击网格内单元格完成放置；一个撤销步骤创建并选中。冲突会提示占用者，保留待创建状态。camera 默认在 Layer 3，勾选 IndependentOccupy，可与四种地形预设同格。其他 Layer / IndependentOccupy 规则与 terrain 相同。选中 camera 后工具栏显示选择和移动，移动工具可点击任意目标格或拖到目标格，松开一次提交；检测帧使用绝对格子，移动 camera 保持帧选区位置。

Inspector 的 detectionAction 列表显示每帧序号、tick 与格数，可新增、删除、上移、下移；至少 1 帧、最多 100 帧，持续 1–2147483647 tick。新帧追加到末尾，1 tick、空选区；tick 文本严格校验，旁边的加减按钮可按住连续调整，一个手势一个撤销步骤。点击帧行后工具栏切成选择与六种选区工具，默认涂选；再次点击同一行取消帧选择。排序时选择跟随帧，删除选中帧、切节点 / 地图或撤销移除该帧时清除选择。

camera 用自身颜色和不透明度显示摄像头图标，选中时高亮；编辑时只有当前选中帧显示检测选区，开始仿真后播放所有未被摧毁 camera 的当前帧。隐藏 camera 或父层时标记与选区隐藏，移动和选区工具禁用，仿真检测仍执行。选择工具点击可见 camera 标记可选中对象。碰撞参与角色的移动判断；摧毁与敌人进出可作为规则时机。

在 semantic 的右键菜单创建 detection 后，用同样六个选区工具编辑。它有显隐、不透明度、颜色、Mask；敌人进出在规则中配置；没有 Layer 或 IndependentOccupy，不参与占位。默认橙色、不透明度 50%，选中时显示高亮轮廓。

在 semantic 的右键菜单选择 jump，进入待创建状态，选择与 Inspector 保持不变。依次点击网格单元格确定 S、E，两次点击完成后才创建节点，一个撤销步骤；从 Script 发起会先回到 2D。画布提示当前要放置的端点，S 与 E 可同格。character、object、camera 与 jump 的待创建状态都会在 Esc、点击工具按钮、切换节点或地图、进入 Script、编辑或撤销 / 重做、关闭项目时取消，不留下节点或历史。

选中 jump 后工具栏显示选择和移动。移动工具拖动 S 或 E，松开一次提交；同格的 S / E 分别显示，可精确拖动对应端点，Esc 取消。隐藏对象或父层时不画标记且禁止移动。选择工具点击可见的 S / E 标记可选中 jump，地形、area 与 detection 选区不参与点选。Inspector 可输入两个整数坐标；越界拒绝且不夹取，QuotaCost 是 1–100 quota，默认 1。

角色、camera、物品与 jump 的图标同格时缩小，依次放在左上、右下、右上、左下，按上述类型顺序、再按同类型的文档顺序排列；角色在最上层。超过四个时，前三个保留图标，第四角显示剩余数量，如五个显示 `+2`。单个图标仍居中、保持原尺寸。点击小图标选中对应对象，高亮围绕该图标；数量标记不能选中对象，未显示的对象从树中选择。编辑、运行、放置及移动预览共用这些规则。

对象节点右键「删除」，或在非文本焦点下按 Delete / Backspace，以一个撤销步骤删除；固定节点不能删除，有未应用草稿或仍被引用时拒绝并说明原因。旧版本项目无法打开，需要重建；当前节点版本为 9，项目版本为 9，导出版本为 8。

## 规则与通道

在 Rule 分类右键创建「规则」，首个 id 是 rule_1。在 Inspector 编辑名称与「最多执行次数」（0 不限、1 只一次），在「当 / 如果 / 执行」的「+ 添加」菜单选择时机、条件或动作。每行按登记参数显示引用、阵营、tick 或通道格式字段，可上移、下移、删除；点击行标题收起为一句话摘要。每个列表允许 0–100 行，没有时机时规则不会运行但允许保存。Script 仍可编辑完整列表，格式见[规则与通道](docs/scene_format.md#规则与通道)。

1. **拾取钥匙开门：** 选中物品 → Inspector 末尾「规则」→ 新建规则「被拾取时」；在新规则的「执行」中添加「打开地形」，选择已加载的门。
2. **监控报警：** 选中 camera → 新建规则「敌人进入时」→ 添加「发送信号」；在通道下拉直接「新建 对外信号」，转到通道用「+ 添加字段」声明 text 字段，再回到发送行填写文字。尚无通道时，先选择或新建通道，再一次性添加完整动作。
3. **只对红方、只一次：** 在「如果」添加「触发者阵营为」，选择「红方」，把「最多执行次数」设为 1。
4. **定时：** 在 Rule 分类新建规则，在「当」添加「每隔 N tick」，输入间隔。数字旁的加减按钮支持长按，整次连续调整可一步撤销；非法输入拒绝并恢复原值。
5. **对外信号：** 在 Signal 新建「对外信号」并命名「目标」，声明 team（默认 red）与 points（默认 0）；规则发送时只填 blue、10。把 points 改名为 score、再加 note，引用动作在同一事务中同步，一次撤销全部恢复。字段是有序的文本 key / value 列表，外部程序从 world.events 的 signal 事件取得数据；仿真不计算奖励。
6. **查看与清理：** 选中地形、物品或通道，末尾「规则」组列出引用它的规则及其用途，点击即可选中规则。引用控件的「转到」可返回目标（角色的行为树引用同样支持）。删除仍被规则引用的目标会指出具体规则并拒绝。

新建规则模板还覆盖物品 / camera / 已加载地形被摧毁、敌人离开检测、角色进入 / 离开区域、角色出局、打开 / 关闭地形及发送到通道。模板会预填当前对象、生成不重名的规则名称并选中新规则；创建模板或快速新建通道与引用都只占一个撤销步骤。切换发送通道时，同名字段保留值，其他取新默认值并按新声明排序；撤销恢复原内容。Signal 下只有「对外信号」，数量不限。通道字段支持增删、改名与排序，所有引用动作同时更新；只改默认值不改已有动作。发送行的字段名固定，不能自行增删或改名。Script 中改声明时需同步相关规则，否则整体拒绝并定位到规则的具体字段。运行日志形如「规则「得分」→「目标」：team=blue, score=10, note=」，没有字段时只显示到通道名。规则行的必填目标会预选首个符合类型的节点；缺少目标时添加菜单置灰并提示先创建对象，已加载地形才会列入开关门选项。

## Inspector、Script 与诊断

场景树的文本图标、Inspector 的文本按钮或顶部 Script 打开所选节点文档。2D / Script 使用常驻实例，切换保留地图、纹理、相机和草稿；进入 Script 取消画布手势，隐藏画布继续适配窗口且不接收画布输入。

BottomDock 独立保留 Output、Validation、Map overview 及条件 Terrain 页；Script 与 Output 可同时显示，切中心模式不改变底部布局。

| 操作 | 结果 |
| --- | --- |
| Inspector / 画布修改 | 事务更新有效模型，生成规范文本，可撤销 |
| Script 输入 | 保存草稿并校验，有效模型保持上次应用结果 |
| 应用文本 / Mod+Enter | 一次校验当前场景全部草稿，通过后作为一个撤销步骤应用 |
| 放弃文本修改 | 删除当前节点草稿，回到有效文本；损坏场景回到原始磁盘文本 |
| 保存项目 / Mod+S | 提交正在编辑的字段，应用全部场景草稿，再保存项目 |
| Revert Project to Saved | 确认放弃未保存内容后重新读取整个磁盘项目 |

节点格式为 sim-node / 9。身份与父节点不可由文本修改；Basemap 的 path、size 为只读。未知属性、缺失草稿属性、语法、类型、范围、引用和占位错误会拒绝应用。同节点草稿与之后的 Inspector 修改冲突时保留 SOURCE_CONFLICT；先放弃旧草稿或回退模型修改，再决定保留哪份内容。带草稿节点不能被移除。

Output / Validation 保存结构化诊断，可定位到场景、节点、文件和行；错误节点标红，warning 不标红也不阻止保存。清空活动日志保留当前诊断。损坏场景以纯文本打开，保留整场景原文，用草稿叠加原文联合修复；不构造替代模型。

## 保存与导出

项目使用 sim-project / 9 清单、`scenes/<uid>/<revision>/<id>.simnode.json` 和按内容 SHA-256 命名的 `assets/`。底图在创建地图时复制，源文件不变。保存复用未变节点，为变化节点写新版本，最后原子替换清单；失败保留旧磁盘版本与未保存内容。

返回 Projects、关闭或退出时，有修改会询问保存、放弃或取消；保存失败不会继续关闭。外部文件变化时，干净项目自动重新读取，有修改则保留内容并报告 EXTERNAL_CHANGE。旧修订文件和未使用资产目前不自动清理。当前开发阶段不兼容旧格式，不迁移旧数据，旧项目需要重建。

Scene → Export Scene 或 Mod+E 写出当前场景 `.simscene.json`。导出包含模拟属性、稳定身份和格子坐标，省略底图与编辑器显示状态；隐藏对象照常导出，未加载 terrain 只导出名称、kind 和 cells。导出前应用当前场景草稿，失败不写文件。导出不保存项目；字段提交 / 草稿应用仍是普通可撤销编辑。

命令行读取磁盘已保存项目，项目目录和输出文件必须使用绝对路径：

```sh
godot --headless --no-header --path /absolute/editor -s res://tools/export_scene.gd -- /absolute/project
godot --headless --no-header --path /absolute/editor -s res://tools/export_scene.gd -- /absolute/project scene-uid /absolute/output.simscene.json
godot --headless --no-header --path /absolute/editor -s res://tools/dump_schema.gd > schema.json
```

列表给出 uid、名称与 exportable / broken；可按 uid 或唯一名称导出。重名、缺失、损坏或写入失败返回非零；读取 warning 打印到标准错误。外部读取方使用[导出格式与 schema](docs/scene_format.md#场景导出对外契约)，不直接依赖项目目录。

## 输入与验证

| 操作 | 输入 |
| --- | --- |
| 平移 / 缩放 | Mod + 左键拖动 / 滚轮或触控板滚动 |
| 适配 / 网格 / 坐标 | 2D 中 Home / G / C |
| 撤销 / 重做 | Mod+Z / Mod+Shift+Z；文本框保留自身文本撤销 |
| 应用草稿 / 保存 / 导出 | Mod+Enter（Script）/ Mod+S / Mod+E |
| 新建地图 / 退出 | Mod+N / Mod+Q |
| 删除对象 | 非文本焦点下 Delete / Backspace（macOS 键盘的 delete） |
| 专注模式 | 非文本焦点下 Tab |
| 最大化 / 全屏 | F10 / F11 |

模态窗口打开时快捷键不执行。自动验证使用临时项目，报错的套件立即退出：

```sh
./tools/verify.sh
./tools/verify.sh --native
```

完整资料见[文档导航](docs/README.md)。当前开发资料：[约定](AGENTS.md)、[架构](docs/architecture.md)、[格式](docs/scene_format.md)、[开发与验证](docs/development.md)、[后续规划](docs/roadmap.md)；计划、汇报与验收见[代理交接索引](docs/agent/README.md)。

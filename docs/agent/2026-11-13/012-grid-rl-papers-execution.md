# grid-rl-papers：网格强化学习的架构与网络创新论文整理

- 任务 ID：grid-rl-papers
- 日期：2026-11-13（Asia/Singapore）
- 内容作者：Claude Code（本对话中同时担任 PM，这次按用户直接交办执行）
- 当前角色：执行者
- 状态：已完成，待用户审阅
- 依据：用户 2026-11-13 直接交办：「你能到谷歌学术上找一下近几年的，这种网格类的强化学习，不论是多智能体还是单智能体，不论对称不对称，存在一些架构或者网络创新的论文嘛，整理好成一篇md继续放在日期文件夹下面就行，附上链接和简要概述创新点。大概4，5篇吧，质量好点」。没有另写计划。
- Git 基线：sim-front 40a19bfb8a80f85e670ad761f3c82f13245c9da8（rl-monitor 阶段 1 验收之后）
- 下一接手者：用户

## 检索说明

- **Google 学术无法直接访问：** 自动访问会被转到人机验证页，拿不到检索结果和引用数。所以改用以下一手来源核对标题、作者、会议、年份和方法细节：
  - arXiv 摘要与正文；
  - 会议论文集或会议页面：NeurIPS、ICML / PMLR、ICLR、DBLP 收录的 IROS 条目；
  - 官方代码库。

  引用数没有核实，因此不列。检索日期为 2026-11-13。
- **选取标准：**
  - 2021 年以后发表；
  - 环境是网格：迷宫、推箱子、网格仓库 / 觅食 / 连线、网格多智能体寻路；
  - 贡献在网络结构或决策架构上，不只是调参或新环境；
  - 发表在顶会或领域主要会议。
- **结构：** 正文 5 篇，外加 3 篇延伸阅读，每篇一句。每篇最后一行「可借鉴」说明它与 sim-front / sim-rl 的关系。

## 总览

| # | 论文 | 会议 | 设定 | 网格环境 | 创新类型 |
| --- | --- | --- | --- | --- | --- |
| 1 | Highway VIN，及后续 DT-VIN | ICML 2024 / ICML 2025 | 单智能体 | 2D 迷宫（最大 100×100）、3D ViZDoom 迷宫 | 可训练到数百 / 数千层的价值迭代规划网络 |
| 2 | VI²N | ICLR 2026 | 单智能体，部分可观测 | 可观测程度不同的网格导航 | 在价值迭代中加入信息价值，先消除不确定性 |
| 3 | Thinker | NeurIPS 2023 | 单智能体 | Sokoban（推箱子） | 把学到的世界模型包进环境，让智能体自己学会规划 |
| 4 | Sable | ICML 2025 | 多智能体合作 | RWARE、LBF、Connector 等 | 用保留机制（retention）构建序列模型，可扩展到上千智能体 |
| 5 | SCRIMP | IROS 2023 | 多智能体寻路，部分可观测 | 网格 MAPF（仅 3×3 视野） | 基于 Transformer 的可扩展通信与平局打破 |

## 1. Highway Value Iteration Networks（ICML 2024），及后续 DT-VIN（ICML 2025）

- **作者：** Yuhui Wang、Weida Li、Francesco Faccio、Qingyuan Wu、Jürgen Schmidhuber
- **链接：** [arXiv:2406.03485](https://arxiv.org/abs/2406.03485) · [ICML 2024（ML Anthology）](https://mlanthology.org/icml/2024/wang2024icml-highway)
- **问题：** 价值迭代网络（VIN）把「在地图上做价值迭代」写成卷积层，规划一步就是一层。路径一长就需要很深的网络，而普通 VIN 加深到约 150 层后就训练不动了，长路径的成功率接近 0。
- **创新点：** 把 highway value iteration 的思路放进 VIN 的规划模块，加了三个部件：
  - **聚合门：** 用学到的权重合并并行和堆叠模块的输出，形成跨层的跳连，让信息能穿过很多层；
  - **探索模块：** 把对动作取 max 改成按内嵌策略求期望，用采样策略增加信息流和梯度流的多样性；
  - **过滤门：** 丢弃对收敛没有帮助的探索值。

  这样用普通反向传播就能训练到 300 层。
- **结果：**
  - **25×25 迷宫：** 最短路径约 200 步时成功率约 90%；GPPN 在最长一档（130–230 步）低于 3%；
  - **15×15 迷宫：** 最短路径 100 步时约 98%；
  - **3D ViZDoom（60–100 步）：** 约 97%，VIN 约 69%，GPPN 约 44%。
- **后续 DT-VIN：** 「Scaling Value Iteration Networks to 5000 Layers for Extreme Long-Term Planning」（[arXiv:2406.08404](https://arxiv.org/abs/2406.08404) · [PMLR v267](https://proceedings.mlr.press/v267/wang25do.html)）。
  - **改动：** 原来的转移核对所有状态都一样；DT-VIN 改为由 CNN 根据地图生成、随潜在状态变化的「动态转移核」，再配合自适应 highway 损失。
  - **结果：** 网络有 5000 层，在 100×100 迷宫中，最短路径 1200–1800 步的一档成功率为 88.65%；VIN 在 600 步以上为 0。
- **可借鉴：** sim-rl 现在的网络是卷积展平后接全连接层，参数量与地图尺寸绑定。VIN 类模块全部由卷积构成，与地图尺寸无关，天然适合迷宫类的长程导航。钥匙开门最优解只有 21 步，目前用不上；但 sim-front 的网格最多 10,000 格（例如 100×100），地图一大就会用到。

## 2. Information-Based Value Iteration Networks for Decision Making Under Uncertainty（VI²N，ICLR 2026）

- **作者：** Cynthia Chen、Samantha Johnson、Cindy Poo、Michael A. Buice、Koosha Khalvati
- **链接：** [OpenReview](https://openreview.net/forum?id=if1Ndb6RWD) · [ICLR 2026（ML Anthology）](https://mlanthology.org/iclr/2026/chen2026iclr-informationbased/)
- **问题：** 普通 VIN 假设看得见地图，遇到感知有歧义或部分可观测的新环境就会失效。
- **创新点：**
  - **加入信息价值：** 在价值迭代规划模块中加入信息价值（value of information），让智能体先去减少不确定性，再去追求奖励；
  - **因子分解：** 在「部分变量可观测、部分不可观测」的环境中做因子分解，降低计算策略的开销，也更容易学；
  - **可解释的认知地图：** 网络会生成一张地图，标出有奖励和有信息量的位置，也就是到达目标必须经过的关键状态。
- **结果：** 在多种可观测程度不同的网格导航任务上优于其他深度架构。ML Anthology 还收录了它此前的 NeurIPS 2022 / 2023 workshop 版本，正式版发表于 ICLR 2026。

  本文只核对到摘要层面：OpenReview 正文同样有人机验证，无法读取，因此不引用具体数字。
- **可借鉴：** sim-front 的角色有 local / map / global 三档观测等级和视野范围。local 档等同于部分可观测，而带出局规则的场景里，侦察本身就有价值。「先去有信息的地方」这种规划偏好，适合迷雾地图或需要侦察的场景。

## 3. Thinker: Learning to Plan and Act（NeurIPS 2023）

- **作者：** Stephen Chung、Ivan Anokhin、David Krueger
- **链接：** [arXiv:2307.14993](https://arxiv.org/abs/2307.14993) · [NeurIPS 2023 论文集](https://proceedings.neurips.cc/paper_files/paper/2023/hash/4761fab863f0900d90cf601fce6d5155-Abstract-Conference.html)
- **问题：** 基于模型的规划通常依赖人工设计的搜索，例如 MCTS。能不能让智能体自己学会怎么用模型做规划？
- **创新点：**
  - **增强 MDP：** 把环境包装成增强 MDP，每个真实步之前插入 K−1 个想象步（论文取 K=20）。
    - **想象步的动作：** 包括选择一个动作，即让模型往前推一步，以及一个「回到根节点」位；最大深度 5。
    - **智能体看到的信息：** 根节点和当前节点的紧凑树表示，包括预测的奖励、价值、基础策略概率，以及平均 / 最大回报、访问次数等提示。
    - **奖励：** 想象步奖励为 0，所以增强后的目标与原任务一致。
  - **双网络世界模型：** 状态-奖励网络与价值-策略网络分开训练，状态预测用特征损失而不是像素误差。
  - **与算法无关：** 不绑定特定 RL 算法，实验使用 IMPALA。
- **结果：**
  - **Sokoban：** 在 5e7 帧内求解率 94.5%，同一算法在原始 MDP 上为 56.7%；
  - **Atari：** 人类归一化得分中位数 261%，原始 MDP 为 102%；
  - **可解释性：** 学到的规划可以可视化。
- **可借鉴：** 推箱子和钥匙开门一样，都是动作有先后顺序、走错可能无法挽回的网格任务。pysim 的会话可以直接复制（sim-front 的钥匙开门最短解测试就用 deepcopy 做宽度搜索），所以如果要做会规划的智能体，可以先用真实仿真代替学到的模型，验证「增强 MDP」这条路线。

## 4. Sable: a Performant, Efficient and Scalable Sequence Model for MARL（ICML 2025）

- **作者：** Omayma Mahjoub、Sasha Abramowitz、Ruan de Kock 等 11 人（InstaDeep）
- **链接：** [arXiv:2410.01706](https://arxiv.org/abs/2410.01706) · [ICML 2025](https://icml.cc/virtual/2025/poster/46076) · [代码（Mava）](https://github.com/instadeepai/Mava)
- **问题：** 此前合作多智能体的最强方法 Multi-Agent Transformer（MAT）基于注意力：既难保留长期历史，智能体一多计算量又急剧上升。
- **创新点：** 用改造过的 RetNet 保留机制（retention）替换 MAT 的注意力：
  - **编码器：** 对同一时刻所有智能体的观测做完整的自保留；训练时用按智能体分块的衰减矩阵，保证同一时刻内仍是完整保留。
  - **解码器：** 先对动作做循环保留，再与观测编码做交叉保留，按智能体逐个自回归地选动作。
  - **跨时间：** 衰减按时间步施加，回合结束时把隐藏状态清零，信息不跨回合流动。
  - **训练：** 整条轨迹分块并行训练，上一轮采样的隐藏状态作为记忆，因此能利用长时上下文，内存随序列线性增长。
- **结果：**
  - **总体：** 在 6 个环境的 45 个任务中有 34 个超过此前最好方法；
  - **网格环境：** 机器人仓库 RWARE、等级觅食 LBF、网格连线 Connector；其余三个为 SMAX、MaBrax、MPE；
  - **规模：** 能处理 1,024 个智能体，内存线性增长；有收敛性保证。
- **可借鉴：** sim-front 的协议会把同一时刻到期的 formatInput 角色合成一条请求，hello 中的受控角色也按 Priority 排序。这与「按固定顺序逐个解码智能体动作」的结构正好对应。sim-rl 的 PPO 目前只训练单角色，以后扩展到多角色时可以参考这种结构。

## 5. SCRIMP: Scalable Communication for Reinforcement- and Imitation-Learning-Based Multi-Agent Pathfinding（IROS 2023）

- **作者：** Yutong Wang、Bairan Xiang、Shinan Huang、Guillaume Sartoretti
- **链接：** [arXiv:2303.00605](https://arxiv.org/abs/2303.00605) · [DBLP（IROS 2023，第 9301–9308 页）](https://dblp.uni-trier.de/rec/conf/iros/WangXHS23.html)；同期另有 AAMAS 2023 扩展摘要
- **问题：** 基于学习的分布式多智能体寻路要靠较大的视野才能协调；而队伍一大，智能体之间互相冲突的消息又会淹没有用信息。
- **创新点：**
  - **极小视野：** 每个智能体只看 3×3，学习各自的分布式策略；
  - **通信：** 基于改进 Transformer 的全局 / 局部通信机制，可扩展，并能应对消息泛滥；
  - **平局打破：** 用状态价值打破对称局面，例如两个智能体相向而行时谁让路；
  - **内在奖励：** 鼓励探索，缓解长期信用分配问题；
  - **训练：** 结合强化学习与模仿学习，示范来自在线规划器 ODrM*。
- **结果：**
  - 优于视野更大的其他学习型 MAPF 方法，规模扩展性也更好；
  - 很多情况下接近经典的集中式规划器；
  - 在 Gazebo 中用真实机器人模型测试过。
- **可借鉴：** sim-front 的角色视野有限，同一格的争抢按 Priority 决出先后。SCRIMP 的「小视野加通信」和「按价值打破对称局面」，适合以后的多角色合作场景，例如追逃中的多名追捕者。

## 延伸阅读

- **Gym-μRTS（IEEE CoG 2021，[arXiv:2105.13807](https://arxiv.org/abs/2105.13807) · [代码](https://github.com/vwxyzjn/gym-microrts)）：** 在网格即时战略游戏中，用 Gridnet 一次前向就为地图上每一格输出动作类型和参数，适合单位很多的场景；并系统验证了把无效动作的 logits 置为极小值的「无效动作掩码」，sim-rl 现在的动作掩码就是这种做法。
- **Grid-to-Graph（AAMAS 2021，[arXiv:2102.04220](https://arxiv.org/abs/2102.04220) · [代码](https://github.com/ucl-dark/GTG)）：** 把网格观测转成带空间关系边的图，再用 R-GCN 处理；在程序生成的环境和 MinAtar 上，分布内和分布外的泛化都优于 CNN。
- **Learn to Follow（AAAI 2024，[论文](https://ojs.aaai.org/index.php/AAAI/article/view/29704) · [代码](https://github.com/AIRI-Institute/learn-to-follow)）：** 用于终身多智能体寻路，先用启发式搜索规划个体路径，再用强化学习策略负责沿路径避碰；在智能体多、或地图与训练时不同的情况下优于其他可学习的分布式方法。

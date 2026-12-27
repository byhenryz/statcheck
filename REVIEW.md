# statcheck 验收审查记录（REVIEW）

> 本文件仅由**策划/方向/验收对话**维护，作为与实现对话之间的唯一验收放行与返工清单。

## Gate 0｜立项前审查（PROPOSAL + PRD）

**状态：通过（2026-11-30，America/Phoenix）。放行 M0–M3。** 模块名定为 `z2823253773-p/statcheck`。拟用的 GitHub 公开地址在核查时返回 HTTP 404，由 M0 创建独立公开仓库。M3 完成后交 Gate 1，Gate 1 放行后启动 M4。[拟用仓库地址](https://github.com/z2823253773-p/statcheck)

### Mooncakes 全量索引与生态基线

- 2026-11-30 03:25（America/Phoenix）核对官方公开接口，共 **4,146 个不同模块**，其中 122 个标记为撤回。总数与统计接口一致。全量响应 SHA-256 为 `a53943707b87dec2cb16d6b4c3387f77b86948531579b2023e54b3ada6468fa8`。[全量接口](https://mooncakes.io/api/v0/modules/all) · [统计接口](https://mooncakes.io/api/v0/modules/statistics)
- 官方工具链索引快照为 `54ee41bb4220e044ebe31568a8cbb16f7a4fd7a9`，提交时间 2026-11-30 10:20:23 UTC。用 `git ls-tree -rz` 枚举该提交树，再用 `git cat-file --batch` 按对象 ID 读取每个 `user/**/*.index`。读到 **4,159 个模块路径、27,630 条版本记录**，覆盖公开接口全部路径及 13 个仅见于 Git 的模块。直接读取对象也保留了本地大小写不敏感文件系统无法同时检出的两对路径。[官方 Git 索引](https://mooncakes.io/git/index) · [Moon 工具链文档](https://github.com/moonbitlang/moon/blob/main/docs/dev/reference/arch.md)
- 用 Unicode NFKC、大小写折叠和去分隔符核对完整限定名、末段 `statcheck` 与 `moonstatcheck`、`statcheckmbt`、`statchecker`、`pvaluecheck`、`pvaluechecker` 等变体，命中 **0**。遍历各版本的模块名、描述、关键词、仓库地址，定向搜索 NHST、APA、p-value、显著性/假设检验、统计报告和报告一致性等词，命中 DoWhy 与 MoonStats。宽筛统计、分布、特殊函数和审稿等词得到 **51 个相关模块**（含上述两项），逐条分辨用途，并用公开文档补查重叠候选。
- 直接同类指以已发表或待发表的检验陈述为输入，重算 p 值并检测报告矛盾的工具。在该快照的公开元数据和所查候选公开能力中，**未发现撞名或直接同类**。R 生态存在同名的外部行为基线，申报说明明确归属及来源。[R statcheck 1.6.1](https://cran.r-project.org/package=statcheck)

| 相近候选 | 复查所得用途 |
| --- | --- |
| [MoonStats 0.3.0](https://mooncakes.io/docs/structuraBlock/MoonStats) · [moon-experiment 0.2.3](https://mooncakes.io/docs/pla678889/moon-experiment%400.2.3) | MoonStats 发布包提供均值、方差等描述统计。moon-experiment 从实验样本做比例检验和分析。 |
| [moonbit_dowhy](https://mooncakes.io/docs/riantr/moonbit_dowhy) · [moonbit_doubleML](https://mooncakes.io/docs/riantr/moonbit_doubleML) · [moonsynthesis](https://assets.mooncakes.io/assets/2200732518gjy/moonsynthesis%400.2.0/probability.mbt.html) | 因果发现与估计、模型推断及荟萃分析场景的 p 值或分布计算。 |
| [moonmath 0.2.1](https://mooncakes.io/skills/moonbitstack/moonmath%400.2.1) · [special-mathematical-functions](https://assets.mooncakes.io/assets/enanandesu/special-mathematical-functions%400.1.2/gamma.mbt.html) · [Kaida-Amethyst/math](https://mooncakes.io/docs/Kaida-Amethyst/math%400.1.20) · [moonrand](https://mooncakes.io/docs/moonbitstack/moonrand) | 特殊函数与概率采样等数值组件。 |
| [moon-csv-lite](https://mooncakes.io/docs/clhhhhh/moon-csv-lite) · [moonbitSPC](https://mooncakes.io/docs/mwqcodex/moonbitSPC) | CSV 结构、缺失值、列画像与制造过程质量分析。 |

### 申报与冻结核验

- [PROPOSAL.md](PROPOSAL.md) 覆盖官方四项各 25 分的季度评审标准，列明目标用户、可演示的工作流、MoonBit 实现、已存在的生态基线、验证计划和开源交付。项目拟采用 Apache-2.0，独立实现并标注 R 黄金用例出处。临时排版经检查为一页 A4。正式报名按官方表单与通知执行。[官方赛事章程](https://moonbitlang.github.io/Hackathon2026/)
- [PRD.md](PRD.md) 的 R1–R6 已冻结。R1 区分数值矛盾与可确认的决策反转。R2 固定字面不等式、开闭端点、跨 α 区间和统计量舍入。R3 固定较小尾约定、布尔优先级、APA 绑定范围及 CSV 结构/语义错误的处理。R4 规定三端性质测试和失败行为。R5 固定 R 1.6.1 的可比语义及明确差异。R6 对同一批参考结果分别检查绝对误差、极端尾部相对误差和精确端点，另核对独立分类与 CLI。
- Gate 0 使用 SciPy 1.18.1 独立复算 9 条 R1–R3 样例，验证 α 边界、0/1 开闭端点、跨零、Pearson ±1 和 Beta 参考映射。核对 R 1.6.1 源码与测试中点值、同段多条、单侧和 `p = .05` 的用例来源。Gate 1/2 负责复跑项目测试、R 黄金比较与 CLI 对拍。[SciPy 分布参考](https://docs.scipy.org/doc/scipy/reference/stats.html) · [R 1.6.1 固定快照](https://github.com/cran/statcheck/tree/c4b90b10b79e27707e9568a2a5ba5fb47d554af2)

### M0–M3 交接

- **M0** 初始化独立公开仓库与四个纯 MoonBit 核心包、薄 Native CLI 骨架。由实现方同步 README 的索引数字、单侧开关与路线图状态，并处理技术设计中旧的固定 `1e-12` 区间扩边和 CSV 非法行一律报错的描述。冻结 PRD 为行为准绳。
- **M1** 落实分布定义、舍入可用范围及 R4。关注大自由度与低尾区域的收敛和相对误差。**M2** 按 R1/R2 实现五档状态和字面不等式，以比较器直接测试开闭边界。**M3** 打通 APA/CSV 与核心检查，完成 R3、R5 并提交三端证据。
- 实现方按 `ROADMAP.md` 更新每个里程碑的验证证据。M3 将提交快照、三端命令和至少 12 条黄金记录交 Gate 1。报告器、正式 CLI 与 R6 在 Gate 1 放行后进入 M4。

## Gate 1：核心算法闭环审查（M3 结束后）

**当前状态：Gate 1 通过，放行 M4（2026-11-30，America/Phoenix）。** 复验提交为 `149b289fe32f1eb09ce5d9b7b9a3cedf703c55e8`。R1–R5 的复验依据如下。M4 可开始报告器、正式 Native CLI、样例和 R6 对拍，完成后交 Gate 2。[复验快照](https://github.com/z2823253773-p/statcheck/tree/149b289fe32f1eb09ce5d9b7b9a3cedf703c55e8)

### 复验记录

- 独立查询公开 `main`，确认其指向复验提交，再用 `git archive` 导出干净快照。与 `2b730f3` 比对，`PRD.md`、`PROPOSAL.md` 和提交内的 `REVIEW.md` 均逐字节一致，提交只涉及 parser、special、对应测试与两份实施文档。
- 使用 Moon `0.1.20260713` 和 moonc `v0.10.4+2cc641edf`。分别对 `native`、`js`、`wasm-gc` 执行 `moon check`、`moon test`、`moon build`，均带 `--target <backend> --deny-warn`。三端各 **10/10** 测试通过，检查和构建均零警告，Native 骨架构建通过。另以快照为依赖复跑独立驱动，通过 R1、R2 的 APA 入口样例以及每端 200 条 CSV 的区间有序性检查。

| 首轮返工项 | 结论 | 三端独立复验 |
| --- | --- | --- |
| R4 低自由度与可表示尾部 | 通过 | `t_pvalue(1e11, 1, false)` 与 `f_pvalue(1e22, 1, 1)` 均为 `6.366197723675789e-12`，与解析值的相对误差约 `3.81e-15`。`t_pvalue(1e-10, 28, false)` 为 `0.9999999999209206`。`chi2_pvalue(0.5, 1e-11)` 与对应的 Gamma 右尾均为 `5.22141317222025e-12`，与 SciPy 1.18.1 一致。独立核验 77 个特殊函数和分布数值点，每端最大绝对误差约 `1.35e-14`，对参考量绝对值至少为 `1e-12` 的点，最大相对误差约 `2.71e-13`。[尾部回归测试](src/special/special_test.mbt#L68) |
| R3 APA 数字、提示和错误恢复 | 通过 | `p = 1,000` 保留完整原值并判 `Incomplete`，有后续条目时仍能继续。无空格的 `.018(one-tailed)` 正确识别单侧，`.05!` 与 `.05?` 均判 `Consistent`。缺失 p 后紧跟下一检验时，保留首条 `Incomplete` 并提取下一条，包括带单侧前缀的版本。[APA 回归测试](src/parser/parser_test.mbt#L247) |
| R3 CSV 首个结构错误 | 通过 | 第 2 行少列、第 3 行有引号时，返回第 2 行列数错误。第 1 行表头错误、后行有引号时，返回第 1 行表头错误。逐条核对了行号与错误原因，语义错误后仍能读入有效行。[CSV 回归测试](src/parser/parser_test.mbt#L308) |
| R5 黄金用例与标志映射 | 通过 | 用 R 4.5.3 的 `statcheck` 1.6.1 实跑同一批输入。统一 df 列后，每端 **24/24** 可比记录的条目、检验类型、自由度、统计量和两项标志匹配，包含补入的带前导文本 Z 样例与临界 t 样例。行首 z/Z 的抽取差异、`t(28) = 2.20, p = .05` 的决策差异均符合记录。仓内回归已验证 `Incomplete` 映射为 `None`。[黄金回归测试](src/parser/parser_test.mbt#L224) · [R 1.6.1 固定快照](https://github.com/cran/statcheck/tree/c4b90b10b79e27707e9568a2a5fb47d554af2) |

### 首轮记录（`2b730f3`）

**状态：未通过，M4 暂缓（2026-11-30，America/Phoenix）。** R1、R2 通过。R3 的 APA 边界和 CSV 首错行、R4 的低自由度尾部计算需返工。R5 的 22 条可比记录逐项匹配，仓内有一条基线注释需更正。

#### 快照与构建证据

- 公开仓库 `main` 独立查询对应 `2b730f3412229d9f373311b04c95419b46e953d6`。以 `git archive` 导出干净快照。M0 的 `1385f83` 到该提交之间，`PRD.md`、`PROPOSAL.md` 和 `REVIEW.md` 字节一致。[交卷快照](https://github.com/z2823253773-p/statcheck/tree/2b730f3412229d9f373311b04c95419b46e953d6)
- Moon `0.1.20260713`、moonc `v0.10.4+2cc641edf`。对 `native`、`js`、`wasm-gc` 各执行 `moon check --target <backend> --deny-warn` 与 `moon test --target <backend> --deny-warn`，三端各 **10/10**、零警告。另执行 `moon build --target native --deny-warn`，骨架构建通过。APA 采用手写扫描，特殊函数包含对数域前因子、Beta 对称变换及修正 Lentz 连分数。[APA 扫描器](src/parser/apa.mbt) · [特殊函数](src/special/special.mbt)

#### R1–R5 验收

| 验收项 | 结论 | 独立实测与复核 |
| --- | --- | --- |
| R1 | 通过 | 经 APA 核心入口，`t(28) = 2.20, p = .40` 为 `DecisionError`（点值约 0.0362254848），`F(2,45) = 3.45, p = .01` 为 `Inconsistent`（约 0.0403660272）。验证双向反转、可行区间跨 α、报告区间跨 α 的比较器测试均通过。[区间测试](src/interval/interval_test.mbt#L31) |
| R2 | 通过 | `t(28) = 2.15, p = .04` 为 `Consistent`。`t(28) = 2.10, p = .05` 的点值约 0.0448632241，上界约 0.0453396763，判为 `ConsistentByRounding`。`p = α` 的开闭端点、0/1 空集与单点、跨零、Pearson ±1 的测试通过。[舍入测试](src/interval/interval_test.mbt#L82) |
| R3 | 未通过 | PRD 的 8 条基础样例、两段效应量跳过、单侧优先级、CSV 语义错误续读等通过。三端均复现 APA 误截断、相邻条目漏检和 CSV 首错行错误，见下方返工项。[解析测试](src/parser/parser_test.mbt#L18) |
| R4 | 未通过 | 内置 200 组单调性、单双侧与对称性测试三端通过。另用固定种子 20261130 生成每类 40 条 CSV，经公开解析和判定入口验证，三端均 200/200 满足 `0 ≤ p_lo ≤ p_point ≤ p_hi ≤ 1`。SciPy 1.18.1 抽查大自由度样本和特殊函数，常规点和交卷所列大自由度尾部通过。低自由度反例三端一致，见下方返工项。[性质与尾部测试](src/special/special_test.mbt) |
| R5 | 共同语义通过，修正仓内证据 | 用 R 4.5.3 实装固定源码的 `statcheck` 1.6.1，以 `alpha=.05`、`pEqualAlphaSig=FALSE`、`pZeroError=FALSE` 运行，局部单侧样例启用 `OneTailedTxt=TRUE`。按各分布统一 df 列位置后，三端与 R 对照各 **22/22**，包括仓内列出的 15 条单记录，以及同段多条、单侧提示和上游 `qt(.05/2, 28, lower.tail=FALSE)` 的临界用例。覆盖条目数、类型、自由度、统计量以及 `error`、`decision_error` 两标志。[仓内黄金测试](src/parser/parser_test.mbt#L152) · [R v1.6.1 固定快照](https://github.com/cran/statcheck/tree/c4b90b10b79e27707e9568a2a5ba5fb47d554af2) |

#### 返工与复验

1. **R4｜保留可表示的尾部。** 用独立驱动直接调用 `t_pvalue(1e11, 1, false)` 和 `f_pvalue(1e22, 1, 1)`。三端均返回 `PrecisionExhausted`。两者的解析参考均为 `2×atan(1e-11)/π ≈ 6.3661977237e-12`，在目标精度区间内。向 Beta 同时传入非零小参数与舍入为 1 的补数时，端点分支提前返回 0。反方向的 `t_pvalue(1e-10, 28, false)` 也提前报错，参考约 0.999999999920921。另测 `chi2_pvalue(0.5, 1e-11)`，三端得到 `5.2224891078e-12`，SciPy 为 `5.2214131722e-12`，相对误差约 `2.06e-4`。小形状参数的 Gamma 分支存在 `1−P` 消减。返工后用上述样例覆盖补数两端、低自由度和直接右尾计算。[Beta 端点](src/special/special.mbt#L231) · [Gamma 消减](src/special/special.mbt#L338)
2. **R3｜保留完整 APA 数字与后续条目。** `z = 0, p = 1,000` 把禁用的千位分隔数截成 `1`，误判 `Consistent`，应为 `Incomplete`。`t(28) = 2.20, p = .018(one-tailed)` 把紧随的括号提示吞进 p 值，误判 `Incomplete`，应识别为单侧并判 `Consistent`。`z = 1.96, p = .05!` 同样把句末标点当作数字一部分。`z = 1.96, p = t(28) = 2.20, p = .036` 应保留前条 `Incomplete` 和后条有效记录，实测仅留下前条。复验应覆盖完整数值、句界、紧邻提示和错误恢复。[值扫描](src/parser/apa.mbt#L194) · [p 子句](src/parser/apa.mbt#L517)
3. **R3｜返回首个 CSV 结构错误。** 固定表头后第 2 行为 `z,,,1.96,=`（少一列），第 3 行为 `z,,,"1.96",=,.05`（非法引号），三端均报第 **3** 行，应先报第 **2** 行。输入第 1 行为错误表头、后面有引号时，亦先报了后行。复验时断言错误行号及原因。[CSV 预扫描](src/parser/csv.mbt#L92) · [列数校验](src/parser/csv.mbt#L146)
4. **R5｜更新黄金用例出处与基线。** 仓内把行首 `z = 1.96, p = .05` 注释为 R/MoonBit 共同一致。实际 R 的 z 检验匹配需要前导字符，行首 `z`、`Z` 均未抽取，`Result: Z = 1.96, p = .05` 可抽取且两标志均为 `false`。可用带前导文本的版本或已实测的上游 t 临界用例作为共同黄金记录。另将 `Incomplete` 从通用的 R 双假映射中排除，避免把缺项当作已核实一致。`t(28) = 2.20, p = .05` 维持记录的语义差异。R 为 `true/true`，冻结 PRD 下 MoonBit 为 `Inconsistent`，对应 `true/false`。[仓内基线注释](src/parser/parser_test.mbt#L221) · [上游 z 抽取](https://github.com/cran/statcheck/blob/c4b90b10b79e27707e9568a2a5ba5fb47d554af2/R/regex.R#L9)

实现方修复 R3/R4 和黄金证据后提交新快照，复跑上述回归用例及三端 `--deny-warn`，再交 Gate 1。报告器、正式 Native CLI 和 R6 对拍保留在 M4。

## Gate 2：最终交付模拟评审（M4 结束后）

**当前状态：Gate 2 通过，放行 v0.1 交付（2026-11-30，America/Phoenix）。** 复验提交 `b9b243af4184fb5c92634fbe33d5ebc307eeccbe`。首轮两个阻塞项均通过独立复验，README 演示与 R6 对拍全部通过，终验模拟评分 **88/100**。[复验快照](https://github.com/z2823253773-p/statcheck/tree/b9b243af4184fb5c92634fbe33d5ebc307eeccbe)

### 复验记录

- 独立查询公开 `main`，核对引用指向复验提交，再用 `git archive` 导出干净快照。与 `99d849b` 比对，`PRD.md`、`PROPOSAL.md` 与提交内 `REVIEW.md` 均逐字节一致。
- 在 macOS arm64 上使用 Moon `0.1.20260713` 和 moonc `v0.10.4+2cc641edf`，对 Native、JS、Wasm-GC 分别执行带 `--target <backend> --deny-warn` 的 `moon check`、`moon test`、`moon build`。三端检查和构建均通过，零警告。测试分别 **14/14、12/12、12/12**。
- 逐条复跑 README 构建、测试和四个 `moon run` 演示。演示退出码依次为 **0、1、0、1**，结果条数依次为 **9、5、7、7**，JSON 可解析，APA 混合样例的汇总覆盖全部五档。[复现命令](README.md#native-cli-用法与样例)
- 用 Python **3.12.13** / SciPy **1.18.0** 执行 README 的 `python3 scripts/oracle_scipy.py`，种子 **20261130**。三组结果为 **300/300 数值、30/30 一致性、44/44 CLI 场景**。36 个 `[1e-12,1e-11]` 尾部结果均为正，10 个解析端点严格相等。最大绝对误差 `4.998e-14`，参考 p ≥ `1e-12` 的最大相对误差 `5.551e-11`。一致性样本含 APA、CSV 各 15 条，两类均覆盖五档，可计算端点误差均 `< 1e-10`，与修订后的 README 一致。[R6 对拍](scripts/oracle_scipy.py)

| 首轮阻塞项 | 复验结论 | 独立实测 |
| --- | --- | --- |
| R6 stdout 断管 | 通过 | 先关闭 `os.pipe()` 的读端，再以 `restore_signals=True` 启动 Native 二进制。 `check` 和 `table` 都正常退出 `2`，stderr 都包含 `failed to write report to stdout`。[原生写入](src/cmd/main/file_io.c#L94) · [仓内子进程回归](scripts/oracle_scipy.py#L820) |
| R3 APA 畸形 `ns.5` | 通过 | 分别测试 `p = ns.5`、独立 `ns.5`，每种都覆盖行尾和分号接续。畸形条目均为 `Incomplete`，保留原片段与原因，三项 p 字段为 `null`。默认模式退出 `0`，strict 退出 `1`。分号后的检验仍为 `Consistent`。CRLF 文本中合法的 `p = ns.` 和 `ns.` 均为 `Consistent`，物理行号正确，strict 退出 `0`。[解析回归](src/parser/parser_test.mbt#L268) |

### 终验模拟评分（88/100）

沿用首轮四项各 25 分的官方评分口径。本轮根据两项修复与回归证据，工程深度加 2 分，开发与验证加 1 分。[MoonBit Hackathon 2026 官方评分准则](https://moonbitlang.github.io/Hackathon2026/)

| 官方维度 | 终验模拟分 | 评分依据 |
| --- | ---: | --- |
| 工程深度与实现强度 | 23/25 | APA/CSV 输入、五档诊断、文本/JSON 报告和退出码覆盖完整主流程。两条错误路径均有独立复验，四个演示在干净快照上可直接运行。 |
| 技术贡献与攻关 | 23/25 | 五类分布的 MoonBit 原生计算、低自由度直接尾部和十进制舍入区间经三端构建、解析端点及 SciPy 对拍验证。 |
| 生态增量 | 19/25 | 提供三端可嵌入核心和 Native 批量复核。已有 R 1.6.1 行为对照，交卷材料中的使用证据仍以测试夹具和自带示例为主。 |
| 开发与验证能力 | 23/25 | 固定种子对拍、三端零警告和两轮返工均可复现。本轮新增五个 CLI 场景，覆盖两个先前失败的路径。交卷快照中的验证证据以本地命令与回归脚本为主。 |

### 首轮记录（`99d849b`）

**状态：未通过，暂缓最终交付（2026-11-30，America/Phoenix）。** 交卷提交 `99d849b0dbd69314fa0655db7f9685a90a515e49` 的三端、README 和仓内对拍全部复现。独立补测发现两个冻结 PRD 的边界问题，分别涉及 stdout 写失败和 APA `ns` 词法。模拟评分 **85/100**。[交卷快照](https://github.com/z2823253773-p/statcheck/tree/99d849b0dbd69314fa0655db7f9685a90a515e49)

#### 快照与独立实测

- 独立查询公开 `main` 的引用并用 `git archive` 导出该提交。与 `149b289` 对比，`PRD.md`、`PROPOSAL.md` 与提交内 `REVIEW.md` 均逐字节一致。本地 Gate 1 复验记录已保留。
- 在 macOS arm64，使用 Moon `0.1.20260713` / moonc `v0.10.4+2cc641edf`，逐端执行 `moon check`、`moon test`、`moon build`，均带 `--target <backend> --deny-warn`。Native **14/14**、JS **12/12**、Wasm-GC **12/12**，三端检查与构建零警告，Native CLI 可运行。
- 逐条复跑 README 的构建、测试与 4 个 `moon run` 样例。样例退出码依次为 **0、1、0、1**，结果条数为 **9、5、7、7**。APA 混合样例覆盖五档。CSV 批量样例覆盖逐行单双侧覆盖、F/χ² 右尾和缺项续读。文本与 JSON 的汇总及 JSON 解析均验证通过。[复现命令](README.md#快速构建与三端验证)
- 用临时 Python **3.12.13** / SciPy **1.18.0** 环境运行 README 的 `python3 scripts/oracle_scipy.py`，种子 **20261130**。数值 **300/300**，五类共 **36** 个 `[1e-12,1e-11]` 尾部结果均为正，**10** 个解析端点严格相等。最大绝对误差 `4.998e-14`，参考 p ≥ `1e-12` 的最大相对误差 `5.551e-11`，均出现在 Pearson r。一致性 **30/30**，APA/CSV 各 15 条，两类均覆盖五档，端点在 `1e-10` 容差内匹配。仓内 CLI 场景 **39/39**。README 的“端点完全一致”宜写明该容差。[SciPy 对拍](scripts/oracle_scipy.py)
- 独立补测通过了含空格的 Unicode 路径、BOM/CRLF、空行后的物理行号、Unicode 比较符、两种命令的非法 UTF-8 和非法 α。两种命令写入只读 stdout 描述符时，均按约定退出 `2` 且有 stderr 诊断。关闭管道读端是另一条写失败路径，见下方复验项。

#### 阻塞放行的边界

1. **R6｜已关闭的 stdout 管道。** 使用 Native 二进制运行 `check examples/apa_clean.txt` 或 `table examples/table_clean.csv`。父进程用 `r,w = os.pipe()` 并先执行 `os.close(r)`，再用 `subprocess.run(..., stdout=w, stderr=subprocess.PIPE, restore_signals=True)` 启动。两个命令均因 `SIGPIPE` 结束，Python 返回码为 `-13`，stderr 为空。冻结 PRD 要求写失败退出 `2` 并写出诊断。对照中，子进程继承忽略 `SIGPIPE` 的信号处置时，同一管道故障能走到预期的退出码 `2` 和 stdout 写失败诊断。复验需要为 `check`、`table` 各增加一个读端已关闭的真实子进程回归。[出错路径](src/cmd/main/file_io.c#L93) · [退出码契约](PRD.md#3-输入与输出契约)
2. **R3｜APA 的 `ns` 后紧跟小数。** 将 `z = 1.96, p = ns.5` 或 `z = 1.96, ns.5` 写入文本，执行 `check <file> --strict --json`。实测将 `ns.5` 截成 `ns`，返回 `ConsistentByRounding` 且退出 `0`。合规结果是 `Incomplete`、给出原因，strict 模式退出 `1`。应同时保住 `p = ns.` 的合法句末用法，并复验分号后另一条有效陈述仍能提取。此扫描逻辑在 M4 提交前已存在。[APA p 子句](src/parser/apa.mbt#L555) · [输入契约](PRD.md#3-输入与输出契约)

#### 官方四维模拟评分（85/100）

按官网季度赛的四个维度各 25 分估算，分数依据本次提交和可核实的验收证据。[MoonBit Hackathon 2026 官方评分准则](https://moonbitlang.github.io/Hackathon2026/)

| 官方维度 | 模拟分 | 评分依据 |
| --- | ---: | --- |
| 工程深度与实现强度 | 21/25 | APA/CSV、重算与舍入诊断、文本/JSON 和 CI 退出码组成完整主流程，4 组样例可复现。写失败路径和畸形输入仍有明确的契约偏差。 |
| 技术贡献与攻关 | 23/25 | 纯 MoonBit 实现五类分布、低自由度直接尾部、字面十进制舍入区间，带三端实证。经解析端点、SciPy 和 Gate 1 独立反例验证，精度证据覆盖交卷样本。 |
| 生态增量 | 19/25 | 为 MoonBit 增加论文统计报告复核流程，提供三端可嵌入核心、CSV 批处理与 Native CLI。R 1.6.1 是可比行为基线，当前交卷材料中的实证以测试夹具和自带示例为主。 |
| 开发与验证能力 | 22/25 | 有公开分里程碑提交、冻结契约、三端零警告、固定种子对拍与实际返工复验。仓内验证尚未覆盖断管，交卷快照未提供仓库自动化工作流或性能基准结果。 |

实现方修复两个阻塞项并提交新快照后，复跑两项回归、README 演示、三端 `--deny-warn` 和三组 R6 对拍，再交 Gate 2。本次评分为项目模拟评审，终验修复与官方评审状态待后续确认。

## 12 月验收准备复核（2026-12-27，`moonc >= 1.0.0-rc3`）

- **工具链迁移**：完成从 `v0.10.4` / `moon.mod.json` 到 `moon 0.1.20261218` / `moonc v1.0.0-rc3+59b6157b9` 与 `moon.mod` 的迁移，适配 `pkgtype(kind: "executable")`、`Default` 方法导出、`StringBuilder()` 与黑盒测试显式包前缀，使用 `z2823253773-p/statcheck` 模块命名空间（对齐绑定至 `byhenryz` 的 Mooncakes 账号），生成全包 `pkg.generated.mbti`。
- **许可证隔离复核**：`.moonignore` 将 GPL-3.0-only 改编测试 `src/parser/r_statcheck_golden_test.mbt` 排除出 `mooncakes.io` 发布归档；经 `moon package --list` 核实，发布 zip 不含该测试文件且完整保留 `LICENSE`、`THIRD_PARTY_NOTICES.md`、`LICENSES/GPL-3.0-only.txt` 与 `LICENSES/R-statcheck-COPYRIGHT.txt`，同时 `moon test` 在仓库内完整执行 24 条 R 1.6.1 黄金用例。
- **四端与 R6 复验**：`moon fmt && moon info` 干净，`moon check --target all --deny-warn`、`moon test --target all --deny-warn` 与 `moon test --target all --release --deny-warn` 全绿（`wasm`/`wasm-gc`/`js` 15/15、`native` 17/17）；`scripts/oracle_scipy.py`（Native `--release`）通过 300/300 数值 + 30/30 一致性 + 44/44 CLI 端到端；CI 升级为 `ubuntu-24.04` + `macos-latest` 双平台工作流。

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
- **状态**：待审
- **检查项**：从提交干净快照独立复跑 `moon check && moon test`（Native / JS / Wasm-GC）；核验 R1–R5（特殊函数收敛与零 `NaN`、舍入区间判定、≥12 组 R `statcheck` 黄金用例、200 组性质测试）；无黑箱脆正则和屎山代码。
- **结论与返工项**：待填写。

## Gate 2：最终交付模拟评审（M4 结束后）
- **状态**：待审
- **检查项**：R6（300 组 `scipy.stats` 高精度尾部对拍误差 `< 1e-10` + 30 组一致性对拍 + CLI 端到端与退出码 `0/1/2`）；`README.md` 一键复现有效；按官方 4×25 分维度模拟评审放行。
- **结论与放行决定**：待填写。

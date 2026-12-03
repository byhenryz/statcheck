# statcheck 项目申报书

**基本信息**

- 项目名称：statcheck：论文统计报告 p 值一致性复核器
- 参赛者：张恒瑞；GitHub ID：byhenryz
- 联系方式：2823253773@qq.com
- GitHub 仓库：https://github.com/byhenryz/statcheck
- 项目方向：数据处理基础库 / 科研复核 CLI 工具；许可证：核心库与 CLI 为 Apache-2.0，R5 改编测试为 GPL-3.0-only
- 项目性质：MoonBit 独立实现，R5 测试改编自 R statcheck 1.6.1

**项目简介与输出**

我希望解决的问题是：实证论文和实验报告中常出现统计量、自由度与报告 p 值矛盾的笔误，严重时会跨过显著性阈值 alpha 导致结论反转；但原文数字多保留两到三位小数，不能只靠点估计直接报错。因此，我将 statcheck 定位为可复用的 MoonBit 统计复核库和原生命令行工具。

项目输入为 UTF-8 APA 正文文本或固定表头的无引号 CSV 结果表，覆盖 `t`、`F`、`χ²`、`z`、`r` 五类未校正 p 值。`check` 与 `table` 提取条目并按原文小数位重算 `p_point` 与可行区间 `[p_lo, p_hi]`，输出文本或单文档 JSON 报告，给出 `Consistent`、`ConsistentByRounding`、`Inconsistent`、`DecisionError`、`Incomplete` 五档判定与汇总计数；退出码区分通过（0）、不一致或 `--strict` 下缺项（1）和参数、UTF-8、断管或 CSV 结构错误（2）。

**核心功能与通用性**

- 我用纯 MoonBit 实现 `ln_gamma`、Stirling 余项、不完全 Beta、上尾不完全 Gamma 与 `erfc`，处理 `df=10000`、低自由度、补数贴近 1 和极端尾部无相消计算；再以精确十进制舍入区间与严格开闭端点比较做五档判定，不加固定扩边。
- 我提供仅依赖标准库的四个纯 MoonBit 核心包（`special`、`interval`、`parser`、`report`）和薄 Native CLI，含手写有界 APA 扫描器、按物理行号升序报首错的 CSV 解析器及断管诊断。核心全用 MoonBit，R 与 SciPy 仅用于外部对照。
- 我以“五类检验条目与舍入区间判定”为公共模型，可用于稿件自查、审稿批量核对及网页 Wasm 嵌入。项目不直读 PDF/Word，不处理多重比较校正、非参数检验或贝叶斯因子。

**三个完整的预期使用场景**

1. **论文结果段投稿前自查。** 我提供五档混合 APA 样例，作者把结果段导为文本运行 `check`。工具按行号检出 `t(28)=2.10, p=.05` 属舍入一致、`F(2,45)=3.45, p=.01` 属同侧矛盾、`t(28)=2.20, p=.40` 属跨 0.05 决策反转，以及 `r(20)=1.25` 越界缺项。
2. **审稿与科研复现批量核查。** 复核人员将多篇研究结果整理为 CSV，运行 `table --one-tailed --json` 批量复算。样例中行级 `one_tailed` 优先于全局开关，`F`/`χ²` 恒取右尾，缺项行附原因后继续处理，稳定 JSON 便于下游汇总。
3. **写作仓库与课程报告 CI 检查。** 团队在自动化流程中运行 `check report.txt --alpha 0.05 --strict`，发现矛盾或畸形缺项（如 `ns.5`）即退出 1 拦截，参数错误、非法 UTF-8 或断管写失败退出 2 并报 stderr；文档编排由外部流程完成。

**参考范围与完成情况**

我参考 GPL-3 许可的 [R statcheck 1.6.1](https://cran.r-project.org/package=statcheck) 对齐 APA 抽取与判定行为，并用 BSD-3-Clause 许可的 [SciPy 1.18.0](https://github.com/scipy/scipy) 做分布尾部对拍。上述分布与复核规则为公开基线，我不将其作为超过上游的新算法。

我的实现重点是纯 MoonBit 尾部计算、有界手写扫描器、严格开闭区间语义、CSV 批处理与三端嵌入，运行实现独立编写。R5 改编测试随公开仓库提供 [GPL-3 全文与改编说明](https://github.com/byhenryz/statcheck/blob/main/THIRD_PARTY_NOTICES.md)。我也记录了判定差异：如 `t(28)=2.20, p=.05` 因报告区间跨 alpha 判为 `Inconsistent` 而非 `DecisionError`，且行首 `z` 亦可抽取。

目前核心库、Native CLI、四组样例、200 组性质测试、实跑 R `statcheck` 1.6.1 的 24 条黄金对照、SciPy 300 组尾部（最大绝对误差 `4.998e-14`、p ≥ `1e-12` 最大相对误差 `5.551e-11`）、30 组一致性与 44 组 CLI 场景均通过；macOS arm64（Native 14/14，JS/Wasm-GC 各 12/12，5,000 条中位耗时 18.84 至 32.83 ms）与 GitHub Actions Linux CI 均通过。公开仓库保留分阶段提交与重跑命令；夹具与合成验证不作为真实用户采用证明。

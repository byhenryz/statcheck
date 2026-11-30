# statcheck｜论文统计报告 p 值复核器

**MoonBit Hackathon 2026 · 月度新项目 · 数据处理 / 开发者工具**  
**计划发布**　Mooncakes 模块 `z2823253773-p/statcheck`，采用 Apache-2.0。GitHub 公开仓库由 M0 创建。[拟用仓库地址](https://github.com/z2823253773-p/statcheck)

### 工程深度与实现强度（25 分）

研究者和审稿人可复核 APA 正文与 CSV 结果表中相互矛盾的统计量、自由度和 p 值。例如 `t(28) = 2.20, p = .40` 的双侧 p 值约为 0.036，舍入后的所有可行值均小于 0.05。Native CLI 定位原句或表格行，输出重算值、舍入区间和五档诊断，提供文本、JSON 和 CI 退出码。v0.1 覆盖 t、F、χ²、z、r 的未校正 p 值，输入为纯文本或无引号 CSV。

### 技术贡献与攻关（25 分）

用纯 MoonBit 实现正则化不完全 Beta / Gamma 和 erfc 的尾部计算，使用对数域前因子、对称变换与修正 Lentz 连分数。将统计量原始小数位转换为可行区间，再按分布尾部单调性求 p 值范围，保留报告不等式的开闭端点。APA 解析使用有界词法扫描，防止相邻陈述误绑。核心仅用标准库，支持 Native、JS、Wasm-GC。

### 生态增量（25 分）

以 R statcheck 作为 APA 抽取与诊断的行为基线，以 SciPy 作为分布尾部的独立数值基线。Mooncakes 已有特殊函数库和实验分析工具，本项目提供从论文正文或结果表到逐条可解释诊断的工作流，支持离线嵌入及 Native CLI 批量复核。代码独立实现，公开标注参考来源与黄金用例出处。[R statcheck](https://cran.r-project.org/package=statcheck) · [SciPy](https://docs.scipy.org/doc/scipy/reference/stats.html) · [Mooncakes 特殊函数库](https://mooncakes.io/skills/moonbitstack/moonmath%400.2.1) · [A/B 分析模块](https://mooncakes.io/docs/pla678889/moon-experiment)

### 开发与验证能力（25 分）

按 PRD 分阶段提交，保留公开 commits、Issues 与 PR，交付 README、可运行样例和复现命令。Gate 1 复跑三端检查、200 组固定种子性质测试及至少 12 条 R 黄金记录。Gate 2 核对 300 组 SciPy 尾部、30 组独立一致性对拍及 CLI 的退出码 0/1/2。逐阶段记录 AI 辅助的关键取舍、人工核验和回归证据。[官方赛事章程](https://moonbitlang.github.io/Hackathon2026/)

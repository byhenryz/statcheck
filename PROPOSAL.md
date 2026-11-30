# statcheck 项目申报书

## 基本信息

- 项目名称：statcheck，论文统计报告 p 值一致性复核器
- 参赛者：[你的昵称或GitHub ID]
- 联系方式：[你的手机号或邮箱]
- GitHub 仓库：[z2823253773-p/statcheck](https://github.com/z2823253773-p/statcheck)

## 项目简介与通用性说明

本项目面向数据处理和科研开发工具。它读取 APA 正文或 CSV 结果表，检查统计量、自由度和报告 p 值能否相容。原文数字有舍入时，按保留的小数位重算可行区间。核心库可在 Native、JS、Wasm-GC 运行，可用于离线稿件自查、批量复核和写作工具集成。

## 预期使用场景

1. 投稿自查。作者把论文结果段落导成文本，运行 `statcheck check paper.txt`，按报告行号定位疑点，检查是舍入差异还是可能影响显著性结论的错误。
2. 批量复核。审稿人将多篇研究的检验结果整理为 CSV，运行 `statcheck table results.csv --json`，用返回的点值、区间和判定汇总需要人工复查的条目。
3. 写作仓库验收。团队在 CI 中运行 `statcheck check report.txt --strict`，自动拦截不一致与缺项，通过退出码和诊断定位待修正内容。

## 拟实现的核心功能

- 提取 t、F、χ²、z、r 五类检验，支持 Unicode、效应量插句与局部单侧提示。
- 用 Beta、Gamma 和 erfc 重算分布尾部，按十进制字面构造舍入区间，输出五档判定与文本、JSON 报告。
- GitHub Actions 检查三端及四组示例，并运行 300 组数值、30 组一致性和 44 个 CLI 场景。本机 Apple M5 基准中，5,000 条 APA 或 CSV 的端到端中位耗时约 19 至 33 毫秒。

## 原创性与参考说明

核心为 MoonBit 原创实现，未移植参考项目源码。项目采用 Apache-2.0，运行期只需 MoonBit 标准库，无第三方依赖。

- [R statcheck 1.6.1](https://cran.r-project.org/package=statcheck)（GPL-3）用于参考 APA 抽取与判定行为。
- [Python SciPy 1.18.0](https://github.com/scipy/scipy/blob/v1.18.0/LICENSE.txt)（BSD-3-Clause）用于分布尾部对拍。

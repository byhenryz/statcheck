# 第三方材料与改编声明

项目的核心库、Native CLI 和原创测试采用 [Apache-2.0](LICENSE)。公开源码中另附一组采用 [GPL-3.0-only](LICENSES/GPL-3.0-only.txt) 的 R5 改编测试，见 [src/parser/r_statcheck_golden_test.mbt](src/parser/r_statcheck_golden_test.mbt)。该文件带有 SPDX 标记和改编日期。它随 GitHub 源码分发，由 `moon test` 使用。`moon package` 的模块归档排除该测试文件，归档保留本说明和两份许可证文本。

## R statcheck 1.6.1 的测试材料

上游为 [R statcheck 1.6.1](https://cran.r-project.org/package=statcheck)，许可证为 GPL-3。上游作者和贡献者见固定提交 `c4b90b10b79e27707e9568a2a5ba5fb47d554af2` 的 [DESCRIPTION](https://github.com/cran/statcheck/blob/c4b90b10b79e27707e9568a2a5ba5fb47d554af2/DESCRIPTION)。成组 APA 输入、显著性判定场景和多条同句抽取用例来自以下文件：

- [test-error.R](https://github.com/cran/statcheck/blob/c4b90b10b79e27707e9568a2a5ba5fb47d554af2/tests/testthat/test-error.R)
- [test-decisionerror.R](https://github.com/cran/statcheck/blob/c4b90b10b79e27707e9568a2a5ba5fb47d554af2/tests/testthat/test-decisionerror.R)
- [test-extract-t-tests.R](https://github.com/cran/statcheck/blob/c4b90b10b79e27707e9568a2a5ba5fb47d554af2/tests/testthat/test-extract-t-tests.R)

2026-11-30，MoonBit statcheck 项目选取并调整了部分 APA 输入，将预期结果改写为 MoonBit 断言，将上游 `error` 和 `decision_error` 标志映射到本项目的判定，并补充了本项目的边界用例。2026-12-03 将这组改编测试从 `src/parser/parser_test.mbt` 移至带许可标记的独立测试文件，随附 [GNU GPL 第 3 版完整文本](LICENSES/GPL-3.0-only.txt)。研发时用 R 核对行为，运行产品时只依赖 MoonBit 标准库。SciPy 是独立数值对拍工具，其许可证见 [SciPy 1.18.0](https://github.com/scipy/scipy/blob/v1.18.0/LICENSE.txt)。

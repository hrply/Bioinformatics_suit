# update.md — rbio 运行容器内新增软件登记台账

> **用途**：登记在 **rbio** 运行容器内**新安装**的软件包 / 工具（不属于 Rbio 镜像原始内容）。
>
> **规则（2026-11-29 用户裁定，绑定执行）**：
> 在 rbio 内添加任何新软件，**必须**在此登记软件名称，否则：
> ① 镜像重建后该软件会静默丢失；② 无法追溯其来源与版本。
>
> **适用范围**：所有在 rbio 容器内 `install.packages()` / `pip install` / 手动放包等一切新增行为，
> 无论是否由本项目触发。
>
> **维护**：`/home/bio/software/Rbio/R46/update.md`（宿主路径）。
> 容器内安装位置：`/usr/local/lib/R/site-library`（R 包）、`/opt/venv`（Python）。

---

## 登记记录

| 日期 | 软件 | 版本 | 来源 | 用途 | 备注 |
|---|---|---|---|---|---|
| 2026-11-29 | `metafor` | 5.2-1 | CRAN `https://cloud.r-project.org` | R 元分析（`rma()` / `escalc()` / DL-REML） | STK17B/DRAK2 项目 `bulk_meta/Drug_Response/scripts/wave2/02_PANTS_analysis.R` 需要；装于 `/usr/local/lib/R/site-library/metafor` |
| 2026-11-29 | `metadat` | 1.6.0 | CRAN | `metafor` 依赖（自动带入） | 随 metafor 一并安装 |
| 2026-11-29 | `mathjaxr` | 2.0.0 | CRAN | `metafor` 依赖（自动带入） | 随 metafor 一并安装 |
| 2026-11-29 | `ieugwasr` | 1.2.1 | CRAN | OpenGWAS API 客户端（gwasinfo / associations / LD clumping）；PheWAS 必需 | STK17B/DRAK2 PheWAS；JWT 由 ~/.opengwas_jwt 提供 |
| 2026-11-29 | `coloc` | 5.2.3 | CRAN | 共定位分析（coloc.abf）；PheWAS 与 Discovery 阶段必需 | STK17B/DRAK2 PheWAS |
| 2026-11-29 | `TwoSampleMR` | GitHub master | GitHub `mrcieu/TwoSampleMR` | MR 工具箱（`format_data` / `harmonise_data` / `clump_data` / `mr`）；**已从 CRAN 撤下**，经 `pak::pkg_install()` 从 GitHub 安装 | STK17B/DRAK2 PheWAS；CRAN 当前查无此包 |
| 2026-11-29 | `MRMix` | 0.1.0 | CRAN | 混合效应 MR（TwoSampleMR 依赖） | 随 TwoSampleMR 装入 |
| 2026-11-29 | `MRPRESSO` | 1.0 | CRAN | MR-PRESSO 敏感性检验（TwoSampleMR 依赖） | 随 TwoSampleMR 装入 |
| 2026-11-29 | `mixsqp` | 0.3-54 | CRAN | 混合效应 MR 优化求解（TwoSampleMR 依赖） | 随 TwoSampleMR 装入 |
| 2026-11-29 | `susieR` | 0.14.2 | CRAN | sum-of-single-effects（TwoSampleMR 依赖） | 随 TwoSampleMR 装入 |
| 2026-11-29 | `reshape` | CRAN | CRAN | 数据重塑（TwoSampleMR 依赖） | 随 TwoSampleMR 装入 |
| 2026-11-29 | `RadialMR` | CRAN | CRAN | 径向 MR（TwoSampleMR 依赖） | 随 TwoSampleMR 装入 |
| 2026-11-29 | `GPArotation` | CRAN | CRAN | 多组学投影（TwoSampleMR 依赖） | 随 TwoSampleMR 装入 |
| 2026-11-29 | `psych` | CRAN | CRAN | 基础统计（TwoSampleMR 依赖） | 随 TwoSampleMR 装入 |

### 复现命令

```bash
docker exec rbio Rscript -e "install.packages('metafor', repos='https://cloud.r-project.org', Ncpus=4)"
```

### ⚠ TwoSampleMR 的特殊情况
`TwoSampleMR` **已从 CRAN 撤下**（`available.packages()` 中查无此包），本项目经
`pak::pkg_install("mrcieu/TwoSampleMR")`（GitHub `mrcieu/TwoSampleMR`，默认分支 `master`）安装。
镜像重建时若 CRAN 仍无此包，需同样走 GitHub 源。其依赖（MRMix / MRPRESSO / mixsqp / susieR /
reshape / RadialMR / GPArotation / psych）由 pak 一并解析安装。

### 已确认镜像内**原本就有**（非本次新增，无需登记）
`data.table`、`lme4`、`pROC`、`ggplot2`、`openxlsx`、`readxl`、`cluster`、`fastcluster`、
`checkmate`、`numDeriv`、`nlme`、`sandwich`、`Matrix`、`hdf5r`。

### 2026-11-30 补登记：STK17B/DRAK2 项目新依赖（虚拟敲除 + 空间转录组）

> 依据：`dss/gwas/AGENTS.md` §rbio 软件登记规则第 3 条 ——「任何在 rbio 内跑的脚本所依赖的包，
> 其版本必须能由此查到」。下列包由 `dss/scRNAseq` 项目装入、原本未登记；本项目
> `T-PSEQ-06`（虚拟敲除）与 `T-SPAT-02`（空间转录组）将依赖它们，故补登记。

| 日期 | 软件名 | 版本 | 来源 | 用途 | 备注 |
|---|---|---|---|---|---|
| 2026-11-30 | `scTenifoldKnk` | 2.0.0 | GitHub `cailab-tamu/scTenifoldKnk` tag `v.2.0.0`（codeload tarball，sha `e003c72`） | 网络扰动**虚拟敲除**（in-silico KO），STK17B/DRAK2 下游效应预测 | ✅ 已固化于 `Rbio_update.dockerfile`（脚本 `patches/tfko/scripts/install_r_knk.sh`），镜像 `rbio:latest` 内置；CRAN 依赖 scTenifoldNet 1.4.3 / enrichR 3.4 / locfdr 1.1-8 |
| 2026-11-30 | `scanpy` | 1.12.6 | PyPI | 单细胞分析主框架 | 已固化于 `Rbio_gpu.dockerfile` L173；运行容器 `rbio` 由该文件构建 |
| 2026-11-30 | `anndata` | 0.13.4 | PyPI | AnnData 读写（Xenium h5ad 等） | 随 scanpy 一并 |
| 2026-11-30 | `squidpy` | 1.8.3 | PyPI | 空间转录组邻域 / 共定位 | 已固化于 `Rbio_gpu.dockerfile` L185；本项目 `T-SPAT-02` 依赖 |
| 2026-11-30 | `decoupler` | 2.3.1 | PyPI | TF / 配体活性推断（OmniPath） | 已固化于 `Rbio_gpu.dockerfile` L185 |
| 2026-11-30 | `omnipath` | 1.0.12 | PyPI | 调控网络底库（decoupler 依赖） | 随 decoupler 一并 |
| 2026-11-30 | `pertpy` | 1.4.0 | PyPI | 扰动分析框架（`T-PSEQ-01`） | 已固化于 `Rbio_gpu.dockerfile` L183 |

> 未安装、本项目若要用须先装再登记：`CellOracle`、`scGen`、`scGPT`、`GEARS`、`scFates`、`dynamo`、
> `decoupleR`（R 侧）。

### 2026-11-28 登记：TF 虚拟敲除 / 方向性预测工具栈（✅ 全部已固化）

> 固化入口：`Rbio_update.dockerfile`（委托 `patches/tfko/scripts/` 幂等脚本，构建期全量自检）；
> 当时以 `rbio_r46:latest`(367902a) 为 base 构建产物即现 `rbio:latest`(f57dea4386c1)。

| 日期 | 软件名 | 版本 | 来源 | 用途 | 备注 |
|---|---|---|---|---|---|
| 2026-11-28 | `scTenifoldKnk` | 2.0.0 | GitHub codeload（见上表 11-30 行） | in-silico 虚拟敲除 + up/down 方向 | R 4.6.2 site-library；✅ 已固化 |
| 2026-11-28 | `pySCENIC` | 0.12.1 | 镜像原有（坏）→ 源码补丁修复 | 上游 TF 活性筛选（GRN/aucell） | pixi `default` env；numpy2(`np.object`/`np.float`/`np.msort`) + arboreto/dask≥2024 补丁；✅ 已固化（`install_py_tools.sh`） |
| 2026-11-28 | `GenKI` | 0.2.3 | PyPI | 虚拟敲除推断（VGAE） | pixi `default` env，复用 conda torch 2.14.1；✅ 已固化 |
| 2026-11-28 | `DrugReflector` | 1.0.1 | GitHub codeload（Cellarity/drugreflector） | 表达 signature → 化合物排序 | pixi `default` env；checkpoints 3×87MB 在 `/opt/drugreflector/checkpoints/`（zenodo 17437512）；✅ 已固化 |
| 2026-11-28 | `scGPA`（dosedirko） | main | GitHub codeload（tangaode/gene-perturb-agent） | 方向性虚拟扰动（剂量方向传播） | **独立 pixi workspace `/opt/scGPA`**（anndata 0.12/numpy 2.4 与 default env 冲突）；✅ 已固化（`install_scgpa.sh`） |

### ⚠ 待办（镜像固化）

- **2026-11-29 批次（14 个 R 包仍未固化）**：metafor / metadat / mathjaxr / ieugwasr / coloc /
  TwoSampleMR 及其依赖 MRMix / MRPRESSO / mixsqp / susieR / reshape / RadialMR / GPArotation / psych。
  它们装在**运行容器可写层** `/usr/local/lib/R/site-library`，**容器重建（compose down/up）即丢**，
  尚未写入任何 dockerfile。注意 TwoSampleMR 已下 CRAN，固化时需走 codeload tarball（构建期 github.com 被挡）。
- TF 工具栈（上表 5 个）：✅ 2026-11-28 已固化于 `Rbio_update.dockerfile`，无待办。

---

## 记录格式约定

新增条目时按上表追加一行，至少写明：**日期 / 软件名 / 版本 / 来源 / 用途 / 备注**。
若为依赖自动带入，备注注明「随 X 一并安装」即可。

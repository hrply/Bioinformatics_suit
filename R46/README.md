# R46 — R 4.6.2 + Bioconductor 3.23 版本

由 R45 全量重建实践整理而来的正式构建文件（2026-11-24）。
构建方式与 R45 一致，差异如下。

## 与 R45 的差异

| 项 | R45 | R46 |
|---|---|---|
| R | 4.5.2（rocker 自带） | **4.6.2（源码编译，在装任何 R 包之前）** |
| Bioconductor | 3.22 | **3.23**（Bioc 镜像用西湖大学，tuna 缺新版元数据） |
| ABI | — | R4.6 移除 SETLENGTH 等 API；**清空 rocker 预置 site-library 后干净重建**（rocker 原提供的 tidyverse/空间栈已入批次自装） |
| GitHub 包 | remotes::install_github (HTTPS API) | **remotes::install_git + SSH**（见下） |
| grr | Archive 直接装 | Archive 下载后**补 STRING_PTR 兼容 shim** 再装 |
| cuvs / cuda-bindings | — | cuvs-cu13 入 4j 批；cuda-python/cuda-bindings == 13.5.0 |
| pixi | 单独 Rbio_gpu_final.dockerfile | **合并进 Rbio_gpu.dockerfile**，单次构建 |
| CPU 版 | 有 | **无**（仅 GPU） |

## 构建阶段（四个 dockerfile）

1. `Rbio_base.dockerfile` → `r46-bio:base`（系统依赖 + R 4.6.2 + pak + CRAN/Bioc 基础 + 统计 ML 批次）
2. `Rbio_R.dockerfile` → `r46-bio:R`（注释数据库、Seurat/Signac、CellChat、monocle3、Giotto 等 14 个子阶段）
3. `Rbio_gpu.dockerfile` → `r46-bio:gpu`（CUDA 13 工具链 + PyTorch/JAX/RAPIDS(cu13, 26.x) + pixi 多环境）
4. `Rbio_final.dockerfile` → `r46-bio:gpu-final`（Jupyter Lab + RStudio Server，仅 GPU target）

## 使用方法

```bash
# 需先有 ssh-agent 并加载 GitHub key(构建文件内不落任何密钥)
eval "$(ssh-agent -s)" && ssh-add ~/.ssh/github_rsa

bash build.sh --mirror china \
  --github-proxy http://10.20.13.163:7890 \
  --http-proxy http://10.20.13.163:7890 \
  --https-proxy http://10.20.13.163:7890 \
  --final --gpu --stage 1 -y
# GITHUB_TOKEN 从环境变量或 .github_token 文件读取(与 build.sh 现有逻辑一致)
```

GitHub 包安装方式：`remotes::install_git('git@github.com:owner/repo.git', git='external')`，
对应 RUN 标注 `--mount=type=ssh`，构建统一带 `--ssh default`（build.sh 已内置 setup_ssh_agent）。

## 验证

```bash
docker run --rm --gpus all -v $PWD/Rbio_verify.py:/tmp/v.py:ro r46-bio:gpu-final /opt/venv/bin/python /tmp/v.py
docker run --rm --gpus all -v $PWD/Rbio_verify.R:/tmp/v.R:ro r46-bio:gpu-final Rscript /tmp/v.R
```

## 注意

- `.env` 与 `.github_token` 未随文件夹分发（密钥不入库），从 R45 或私人备份恢复
- survMisc 走 CRAN Archive（0.5.6）；MAST 优先本地 `external_files/MAST.tar.gz`（默认分支 devel）
- Bioc 镜像默认西湖大学（`BIOC_URL` 可覆盖）

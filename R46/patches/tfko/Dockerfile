# =============================================================================
# Rbio R46 TF-perturbation tools patch  (层数压缩版：rbio_r46:latest 已 120/128 层)
# =============================================================================
# FROM rbio_r46:latest (R 4.6.2)，部署 5 个 TF 虚拟敲除/方向性预测工具：
#   pySCENIC (numpy2 补丁) / scTenifoldKnk v2.0.0 (R) / GenKI / scGPA(独立pixi env)
#   / DrugReflector(+checkpoints)
#
# 注意: 正式固化入口为 ../Rbio_update.dockerfile（update 惯例, ARG BASE_IMAGE）;
#       本文件是当时构建 rbio:latest(f57dea4386c1) 的历史记录, 二者保持同步。
#
# 构建（context 只含 scripts/，极小）：
#   cd R46/patches/tfko && docker build -t rbio_r46:tfko .
#   # 验证 OK 后: docker tag rbio_r46:pre-tfko rbio_r46:latest(备份) 后 retag
#
# 网络（rbio 环境实测）：github.com/raw.githubusercontent.com 可能被挡 → 走
# codeload.github.com / api.github.com；pypi/tuna/zenodo/codeload 通；
# zenodo 限速 → install 脚本用并行 HTTP range 下载 3×87MB checkpoints。
#
# 层预算：base 120 层，本补丁 6 层（COPY scripts + pixi-bin + install R +
# install py + install scGPA + verify/cleanup）→ 126 ≤ 128。
# =============================================================================
# syntax=docker/dockerfile:1
FROM ghcr.io/prefix-dev/pixi:latest AS pixi-bin
FROM rbio_r46:latest

USER root
ARG http_proxy
ARG https_proxy
ENV http_proxy=${http_proxy:-} https_proxy=${https_proxy:-}

# R46 镜像不含 pixi 二进制 → 注入（scGPA 独立 env 需要）
COPY --from=pixi-bin /usr/local/bin/pixi /usr/local/bin/pixi

# ---- 全部脚本一次拷入（1 层）。脚本幂等 + 自检，失败 exit 非零 ------------------
COPY scripts/ /tmp/deploy_tfko/

# ---- 1. R: scTenifoldNet + enrichR + locfdr + scTenifoldKnk v2.0.0 ------------
RUN bash /tmp/deploy_tfko/install_r_knk.sh

# ---- 2. Python default env: pySCENIC 补丁 + GenKI + DrugReflector(+ckpt) -------
RUN bash /tmp/deploy_tfko/install_py_tools.sh

# ---- 3. scGPA: 独立 pixi workspace /opt/scGPA（不碰 /opt/scverse） -------------
RUN mkdir -p /tmp/deploy/scgpa \
 && cp /tmp/deploy_tfko/scgpa_pixi.toml /tmp/deploy/scgpa/pixi.toml \
 && bash /tmp/deploy_tfko/install_scgpa.sh

# ---- 4. 构建期验证（任一失败则 build 失败）+ 清理（1 层） ------------------------
RUN set -e \
 && echo "===== [1/5] verify scTenifoldKnk (R) =====" \
 && Rscript /tmp/deploy_tfko/verify_r_knk.R \
 && echo "===== [2/5] verify pySCENIC patch =====" \
 && /opt/scverse/.pixi/envs/default/bin/python /tmp/deploy_tfko/verify_pyscenic_patch.py \
 && echo "===== [3/5] verify GenKI =====" \
 && /opt/scverse/.pixi/envs/default/bin/python /tmp/deploy_tfko/verify_genki.py \
 && echo "===== [4/5] verify DrugReflector =====" \
 && /opt/scverse/.pixi/envs/default/bin/python /tmp/deploy_tfko/verify_drugreflector.py \
 && echo "===== [5/5] verify scGPA =====" \
 && /opt/scGPA/.pixi/envs/default/bin/python /tmp/deploy_tfko/verify_scgpa.py \
 && echo "ALL TF-TOOLS VERIFIED" \
 && rm -rf /tmp/deploy_tfko /tmp/deploy /opt/drugreflector/.parts \
           /root/.cache/pip /root/.cache/uv /root/.cache/rattler || true

# =============================================================================
# Rbio_update.dockerfile - 已构建镜像的增量更新固化（R46 生产线）
# =============================================================================
# 用法（构建 context 为 R46/ 根目录）:
#   nohup docker build -f Rbio_update.dockerfile --build-arg BASE_IMAGE=rbio \
#        -t rbio:v2 . > update.log 2>&1 &
#
# 当前固化内容（2026-11-28 TF 虚拟敲除/方向性预测工具栈，已在镜像 rbio:latest
# = f57dea4386c1 中验证通过，幂等可复现）:
#   pySCENIC 0.12.1 numpy2 补丁 | scTenifoldKnk v2.0.0 (R) | GenKI 0.2.3
#   | DrugReflector 1.0.1 (+3 checkpoints) | scGPA (独立 pixi env /opt/scGPA)
#
# 实现委托给 patches/tfko/scripts/ 下的幂等安装+验证脚本（该目录即当时构建
# rbio:latest 所用的补丁包；本文件是其按 update 惯例的正式入口，二者保持同步）。
#
# 层预算: base(rbio 系) ~126 层 + 本文件 6 层 = 132 > 128 ⚠
#   注意: 当前 rbio:latest(f57dea, 126 层) 已包含以下内容 → 不要以它为 BASE_IMAGE
#   重复叠加本补丁(会超 128 层上限)。正确用法是以主链重建产物为 BASE_IMAGE,
#   即「主链构建 → 本 update 固化」两步构成完整重建。
# =============================================================================
ARG BASE_IMAGE=rbio
FROM ghcr.io/prefix-dev/pixi:latest AS pixi-bin
FROM ${BASE_IMAGE}

USER root
ARG http_proxy
ARG https_proxy
ENV http_proxy=${http_proxy:-} https_proxy=${https_proxy:-}

# 主链 final 镜像 historically 不含 pixi CLI(已在 Rbio_gpu.dockerfile 修复,
# 此处保留注入以对旧 base 幂等兼容) —— scGPA 独立 env 需要
COPY --from=pixi-bin /usr/local/bin/pixi /usr/local/bin/pixi

# ---- 全部脚本一次拷入（1 层）。脚本幂等 + 自检，失败 exit 非零 ------------------
COPY patches/tfko/scripts/ /tmp/deploy_tfko/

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

# =============================================================================
# 新增小更新的写法（追加在上方清理层之前，按需取消注释）:
#
#   R 包 (CRAN/Bioconductor):
#     RUN Rscript -e 'options(repos=c(CRAN="https://mirrors.tuna.tsinghua.edu.cn/CRAN")); \
#         install.packages(c("xxx"), Ncpus=4)'
#   R 包 (GitHub; github.com 被挡, 用 codeload tarball):
#     RUN curl -sSL -C - -o /tmp/pkg.tar.gz \
#         https://codeload.github.com/<owner>/<repo>/tar.gz/<sha> && \
#         R CMD INSTALL /tmp/pkg.tar.gz && rm -f /tmp/pkg.tar.gz
#   Python (default pixi env; 注意 pip 缓存目录不可写):
#     RUN PIP_CACHE_DIR=/tmp/pipcache /opt/scverse/.pixi/envs/default/bin/pip install xxx
#
# 别忘了同步登记 R46/update.md（2026-11-29 用户裁定: 未登记=重建即丢）。
# =============================================================================

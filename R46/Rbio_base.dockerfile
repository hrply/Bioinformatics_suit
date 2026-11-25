# =============================================================================
# R46_base - R 4.6.2 + Bioc 3.23 基础层
# Base: rocker/geospatial:4.5.2 (借其系统依赖, R 升级为 4.6.2 源码编译)
# 与 R45 的关键差异:
#   1. R 4.6.2 在装任何 R 包【之前】编译安装 —— 无 ABI 旧包, 不需要 198 包重编
#   2. Bioc 3.23(西湖镜像); survMisc 走 CRAN Archive; pak 安装带 stopifnot 断言
# 镜像命名: r46-bio:base-1 .. r46-bio:base-4, r46-bio:base
# 构建参数: mirror=china, 代理三项(http/https/github), GITHUB_TOKEN(env, 不写入文件)
# =============================================================================

# syntax=docker/dockerfile:1

# -----------------------------------------------------------------------------
# Stage 1-1: 系统依赖 + R 4.6.2 + R 包管理器
# 生成镜像: r46-bio:base-1
# -----------------------------------------------------------------------------
FROM docker.io/rocker/geospatial:4.5.2 AS base-1

ARG mirror=default
ARG http_proxy
ARG https_proxy
ARG github_proxy
ARG GITHUB_TOKEN

# 源由 build.sh 按 mirror 显式传入(china: CRAN=tuna, Bioc=西湖);
# 不用 ${mirror:+...} 写法(对非空值恒真, default 模式会被误导向国内镜像)
ARG CRAN_URL
ARG CRAN_URL=${CRAN_URL:-https://cloud.r-project.org}
ARG BIOC_URL
ARG BIOC_URL=${BIOC_URL:-https://bioconductor.org}

ENV DEBIAN_FRONTEND=noninteractive
ENV TZ="Etc/UTC"
ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8
ENV R_PKG_INSTALL_ARGS="--no-html"
ENV R_VERSION=4.6.2
ENV CRAN_URL=${CRAN_URL}
ENV BIOC_URL=${BIOC_URL}
ENV http_proxy=${http_proxy:-}
ENV https_proxy=${https_proxy:-}
ENV GITHUB_PROXY=${github_proxy:-}

ARG APT_MIRROR
ENV APT_MIRROR=${APT_MIRROR:-}
RUN if [ "${mirror}" = "china" ] || [ "${mirror}" = "China" ] || [ -n "${APT_MIRROR}" ]; then \
        APT_MIRROR_URL="${APT_MIRROR:-https://mirrors.tuna.tsinghua.edu.cn/ubuntu}"; \
        if [ -f /etc/apt/sources.list.d/ubuntu.sources ]; then \
            sed -i "s|http://archive.ubuntu.com/ubuntu|${APT_MIRROR_URL}|g" /etc/apt/sources.list.d/ubuntu.sources && \
            sed -i "s|http://security.ubuntu.com/ubuntu|${APT_MIRROR_URL}|g" /etc/apt/sources.list.d/ubuntu.sources; \
        elif [ -f /etc/apt/sources.list ]; then \
            sed -i "s|http://archive.ubuntu.com/ubuntu|${APT_MIRROR_URL}|g" /etc/apt/sources.list && \
            sed -i "s|http://security.ubuntu.com/ubuntu|${APT_MIRROR_URL}|g" /etc/apt/sources.list; \
        fi; \
    fi

# 系统依赖 (libreadline-dev 为 R4.6 源码编译新增)
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential cmake curl wget git libtool pkg-config \
    libcurl4-openssl-dev libssl-dev libxml2-dev libbz2-dev liblzma-dev \
    zlib1g-dev libhdf5-dev libglpk-dev libgit2-dev \
    libfftw3-dev libgdal-dev libgeos-dev libproj-dev \
    libpng-dev libjpeg-dev libtiff-dev libfreetype6-dev \
    libgmp-dev libmpfr-dev libgfortran5 openjdk-21-jdk-headless \
    libreadline-dev \
    && apt-get clean && rm -rf /var/lib/apt/lists/*

# R 4.6.2 源码编译(替换 rocker 的 4.5.2)
# make R 跳过 PDF 文档(TeX 依赖); 补编 install 需要的 NEWS*.rds
RUN cd /tmp && \
    curl -fsSL --retry 3 -o R-${R_VERSION}.tar.gz ${CRAN_URL}/src/base/R-4/R-${R_VERSION}.tar.gz && \
    tar -xzf R-${R_VERSION}.tar.gz && cd R-${R_VERSION} && \
    ./configure --enable-R-shlib --with-blas --with-lapack && \
    make -j"$(nproc)" R && \
    make -C doc NEWS.rds NEWS.2.rds NEWS.3.rds && \
    make install && \
    R --version && \
    rm -rf /tmp/R-${R_VERSION}*

# 关键: rocker 预置的 304 个 R 包是 R4.5 ABI(R4.6 移除 SETLENGTH 等), make install 不会替换它们,
# 会导致 rlang/devtools 安装即崩 —— 必须清空 site-library 干净重建, 再补装 recommended 14 包
# (原由 rocker 提供的 tidyverse/空间栈在下方批次补齐)
RUN rm -rf /usr/local/lib/R/site-library/* && \
    Rscript -e "options(timeout=600, repos = c(CRAN = '${CRAN_URL}')); \
    install.packages(c('MASS','Matrix','nlme','survival','boot','cluster','KernSmooth','lattice','codetools','foreign','nnet','rpart','spatial','mgcv'))"

RUN mkdir -p /usr/local/lib/R/etc

RUN echo 'local({' > /usr/local/lib/R/etc/Rprofile.site && \
    echo '  cran_url <- Sys.getenv("CRAN_URL", "https://cloud.r-project.org")' >> /usr/local/lib/R/etc/Rprofile.site && \
    echo '  bioc_url <- Sys.getenv("BIOC_URL", "https://bioconductor.org")' >> /usr/local/lib/R/etc/Rprofile.site && \
    echo '  options(repos = c(CRAN = cran_url))' >> /usr/local/lib/R/etc/Rprofile.site && \
    echo '  options(BioC_mirror = bioc_url)' >> /usr/local/lib/R/etc/Rprofile.site && \
    echo '})' >> /usr/local/lib/R/etc/Rprofile.site && \
    echo 'options(HTTPUserAgent = sprintf("R/%s R (%s)", getRversion(), paste(getRversion(), R.version$platform, R.version$arch, R.version$os)))' >> /usr/local/lib/R/etc/Rprofile.site

# R 包管理器 + BiocManager 升级并切到 3.23(离线映射表认 R4.6)
RUN if [ -n "${GITHUB_PROXY}" ]; then \
        export http_proxy=${GITHUB_PROXY} && \
        export https_proxy=${GITHUB_PROXY}; \
    fi && \
    Rscript -e "options(timeout=600); install.packages('pak', repos = 'https://r-lib.github.io/p/pak/stable/'); stopifnot(requireNamespace('pak'))" && \
    Rscript -e "options(timeout=600); install.packages(c('devtools', 'remotes', 'BiocManager'), repos = '${CRAN_URL}'); stopifnot(requireNamespace('devtools'), requireNamespace('remotes'), requireNamespace('BiocManager'))" && \
    Rscript -e "options(repos = c(CRAN = '${CRAN_URL}', Bioconductor = '${BIOC_URL}'), BioC_mirror = '${BIOC_URL}'); BiocManager::install(version = '3.23', ask = FALSE, update = FALSE); stopifnot(as.character(BiocManager::version()) == '3.23')" && \
    rm -rf /root/.cache/R /tmp/*

# -----------------------------------------------------------------------------
# Stage 1-2: CRAN 核心包
# 生成镜像: r46-bio:base-2
# -----------------------------------------------------------------------------
FROM base-1 AS base-2
ARG CRAN_URL
ARG BIOC_URL
ENV CRAN_URL=${CRAN_URL}
ENV BIOC_URL=${BIOC_URL}

RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install(c( \
    'tidyverse', 'rmarkdown', 'knitr', 'RColorBrewer', \
    'data.table', 'reshape2', 'tidyr', 'dplyr', 'tidymodels', \
    'cowplot', 'patchwork', 'ggridges', 'ggrepel', \
    'gridExtra', 'gtable', 'viridisLite', 'viridis', \
    'ggplotify', 'ggpubr', 'ggthemes', 'plotly', 'htmlwidgets', \
    'MASS', 'Matrix', 'lattice', 'survival', 'boot', 'cluster', 'KernSmooth', \
    'broom', 'modelr', 'car', 'multcomp', 'emmeans', 'effectsize', 'performance', \
    'rlang', 'vctrs', 'magrittr', 'glue', 'cli', 'crayon', 'tidyselect', \
    'withr', 'fs', 'rappdirs', 'rprojroot', 'desc', 'pkgbuild', 'pkgload', \
    'evaluate', 'highr', 'xfun', 'yaml', \
    'httr', 'httr2', 'curl', 'jsonlite', 'xml2', 'rvest', 'openxlsx', \
    'progress', 'progressr', 'logging', 'futile.logger', 'futile.options', \
    'lambda.r', 'snow', 'parallelly', 'future', 'future.apply', 'listenv'), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# -----------------------------------------------------------------------------
# Stage 1-3: Bioconductor 基础包 (3.23)
# 生成镜像: r46-bio:base-3
# -----------------------------------------------------------------------------
FROM base-2 AS base-3
ARG CRAN_URL
ARG BIOC_URL
ENV CRAN_URL=${CRAN_URL}
ENV BIOC_URL=${BIOC_URL}

RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install(c( \
    'BiocVersion', 'BiocBaseUtils', \
    'Biobase', 'BiocGenerics', 'BiocParallel', 'BiocStyle', 'biocViews', \
    'S4Vectors', 'IRanges', 'XVector', 'GenomicRanges', 'GenomeInfoDb', \
    'GenomicAlignments', 'SummarizedExperiment', 'SingleCellExperiment', \
    'MatrixGenerics', 'DelayedArray', 'DelayedMatrixStats', \
    'SparseArray', 'S4Arrays', 'abind', 'pillar', 'vroom', 'bit64', \
    'rhdf5', 'rhdf5filters', 'Rhdf5lib', 'HDF5Array', \
    'AnnotationDbi', 'annotate', 'BiocIO', 'rtracklayer', 'Rsamtools', \
    'KEGGREST', 'SQUAREM', 'Rcpp', 'RcppArmadillo', 'RcppEigen', \
    'testthat', 'assertthat', 'checkmate', 'RUnit' \
), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# -----------------------------------------------------------------------------
# Stage 1-4: 统计/ML/生信扩展批次
# 生成镜像: r46-bio:base-4
# -----------------------------------------------------------------------------
FROM base-3 AS base-4
ARG CRAN_URL
ARG BIOC_URL
ENV CRAN_URL=${CRAN_URL}
ENV BIOC_URL=${BIOC_URL}

# 批次 1: 矩阵运算和降维
RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install(c( \
    'irlba', 'RSpectra', 'spam', 'dotCall64', 'Rtsne', 'uwot', 'FNN', 'RANN' \
), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# 批次 2: 聚类和统计
RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install(c( \
    'cluster', 'mclust', 'Rfast', 'Rfast2', 'RcppZiggurat', \
    'glmnet', 'caret', 'lme4', 'nlme', \
    # 2026-11-24 verify 补: R45 链靠传递依赖带入的 4 包, R46 解析器不再自动拉
    'fitdistrplus', 'gplots', 'RcppTOML', 'ROCR' \
), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# 批次 3: 生存分析和ML工具
# survMisc 已于 2026-03-17 被 CRAN 下架, 从官方 Archive 安装 0.5.6
RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install('url::https://mirrors.tuna.tsinghua.edu.cn/CRAN/src/contrib/Archive/survMisc/survMisc_0.5.6.tar.gz'); \
pak::pkg_install(c( \
    'survival', 'survminer', 'recipes', 'rsample', \
    'tune', 'workflows', 'parsnip', 'yardstick' \
), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# 批次 4: Rcpp 生态
RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install(c( \
    'Rcpp', 'RcppEigen', 'RcppArmadillo', 'RcppProgress', 'RcppAnnoy', \
    'RcppHNSW', 'RcppRoll', 'spam64' \
), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# 批次 5: 生信专用
RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install(c( \
    'vegan', 'permute', 'ade4', 'ape', 'phangorn', 'phytools' \
), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# 批次 6: spatstat 系列
RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install(c( \
    'spatstat.data', 'spatstat.geom', 'spatstat.random', 'spatstat.explore', \
    'spatstat.model', 'spatstat.utils', 'spatstat.sparse', 'spatstat' \
), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# 批次 7: 图形和网络
RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install(c( \
    'igraph', 'leiden', 'clustree', 'ggraph', 'tidygraph', 'graphlayouts' \
), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# 批次 8b: 空间分析栈 —— 原由 rocker/geospatial 预装(ABI 停在 R4.5), site-library 清空后必须自装
RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install(c( \
    'sp', 'sf', 'raster', 'terra', 'stars', 'spdep', 'spatialreg', \
    'lidR', 'mapview', 'tmap', 'rJava', 'arrow', \
    # 2026-11-25 verify 补: rocker 预装的 NetCDF/地统计包
    'gstat', 'ncdf4', 'RNetCDF', 'tidync' \
), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# 批次 8: 并行计算
RUN Rscript -e "\
options(repos = c(CRAN = Sys.getenv('CRAN_URL'), Bioconductor = paste0(Sys.getenv('BIOC_URL'), '/packages/3.23/bioc'))); \
pak::pkg_install(c( \
    'pbapply', 'pbmcapply' \
), upgrade = TRUE)" && \
    rm -rf /root/.cache/R /tmp/*

# -----------------------------------------------------------------------------
# Stage 1-5: 最终 base 镜像
# 生成镜像: r46-bio:base
# -----------------------------------------------------------------------------
FROM base-4 AS base-final
ARG CRAN_URL
ARG BIOC_URL
ENV CRAN_URL=${CRAN_URL}
ENV BIOC_URL=${BIOC_URL}

RUN id rstudio &>/dev/null || useradd -m -s /bin/bash rstudio && \
    echo "rstudio:rstudio" | chpasswd && \
    mkdir -p /home/rstudio && \
    chown -R rstudio:rstudio /home/rstudio

WORKDIR /home/rstudio

CMD ["R"]

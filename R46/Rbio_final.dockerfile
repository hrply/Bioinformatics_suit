# R46_final - Jupyter Lab + RStudio Server (仅 GPU 版)
# 基底: rbio_r46:gpu (Rbio_gpu.dockerfile 产出)

FROM rbio_r46:gpu AS gpu

ARG JUPYTERLAB_VERSION=4.3.5

# 重新声明 ARG
ARG http_proxy
ARG https_proxy
ARG github_proxy
ARG CRAN_URL
ARG BIOC_URL
ARG PIP_INDEX_URL
ARG PIP_TRUSTED_HOST

# -----------------------------------------------------------------------------
# 用户认证环境变量 (运行时可覆盖)
# -----------------------------------------------------------------------------
ENV RSTUDIO_USER=rstudio
ENV RSTUDIO_PASS=rstudio
ENV JUPYTER_TOKEN=

# 其他环境变量
ENV JUPYTERLAB_VERSION=${JUPYTERLAB_VERSION}
ENV http_proxy=${http_proxy}
ENV https_proxy=${https_proxy}
ENV GITHUB_PROXY=${github_proxy}
ENV CRAN_URL=${CRAN_URL}
ENV BIOC_URL=${BIOC_URL}
ENV PIP_INDEX_URL=${PIP_INDEX_URL}
ENV PIP_TRUSTED_HOST=${PIP_TRUSTED_HOST}
ENV NVIDIA_DRIVER_CAPABILITIES=compute,utility
ENV PATH="/opt/venv/bin:${PATH:-}"
# 防止GPUbase镜像内的PIP_CONSTRAINT继续生效
ENV PIP_CONSTRAINT=

# -----------------------------------------------------------------------------
# 2a: 安装 Jupyter Lab + R kernel
# -----------------------------------------------------------------------------
RUN /opt/venv/bin/pip install --no-cache-dir \
    jupyterlab==${JUPYTERLAB_VERSION} \
    "notebook<7.0.0" \
    ipykernel \
    ipywidgets \
    jupyter-client

# R kernel for Jupyter
RUN echo "PATH=/opt/venv/bin:${PATH}" >> /usr/local/lib/R/etc/Renviron.site && \
    Rscript -e "install.packages('IRkernel', repos = Sys.getenv('CRAN_URL'))" && \
    Rscript -e "IRkernel::installspec(user = FALSE)" && \
    rm -rf /root/.cache/R /tmp/*

RUN mkdir -p /home/rstudio/.jupyter \
    && printf '%s\n' \
    "c.ServerApp.ip = '0.0.0.0'" \
    "c.ServerApp.port = 8888" \
    "c.ServerApp.open_browser = False" \
    "c.ServerApp.allow_root = True" \
    "c.ServerApp.root_dir = '/data'" > /home/rstudio/.jupyter/jupyter_server_config.py \
    && chown -R rstudio:rstudio /home/rstudio/.jupyter

# -----------------------------------------------------------------------------
# 2b: Shiny 扩展 R 包
# -----------------------------------------------------------------------------
RUN Rscript -e "options(repos = c(CRAN = Sys.getenv('CRAN_URL'))); install.packages(c('shinydashboard', 'shinythemes', 'shinyjs', 'shinyWidgets'), Ncpus = 4)" \
    && rm -rf /root/.cache/R /tmp/*

# -----------------------------------------------------------------------------
# 2c: 配置 RStudio Server
# -----------------------------------------------------------------------------
RUN echo "www-port=8787" >> /etc/rstudio/rserver.conf \
    && echo "auth-minimum-user-id=1000" >> /etc/rstudio/rserver.conf \
    && echo "session-default-working-dir=/data" >> /etc/rstudio/rsession.conf \
    && echo "RETICULATE_PYTHON=/opt/venv/bin/python" >> /usr/local/lib/R/etc/Renviron.site

# -----------------------------------------------------------------------------
# 2d: 复制外部脚本并清除缓存
# -----------------------------------------------------------------------------
COPY external_files/ScType /usr/local/lib/R/site-library/ScType
COPY external_files/RaceID /usr/local/lib/R/site-library/RaceID

RUN echo '# ScType entry point' > /usr/local/lib/R/site-library/ScType/R/ScType.R \
    && echo 'source("/usr/local/lib/R/site-library/ScType/R/sctype_wrapper.R")' >> /usr/local/lib/R/site-library/ScType/R/ScType.R

RUN rm -rf /tmp/* /var/tmp/* /root/.cache/R /root/.cache/pip

# -----------------------------------------------------------------------------
# 2e: 复制 GPU 启动脚本
# -----------------------------------------------------------------------------
COPY --chmod=755 entrypoint.sh /usr/local/bin/entrypoint.sh

EXPOSE 8787 8888
VOLUME ["/data", "/home/rstudio"]
WORKDIR /data

ENTRYPOINT ["/bin/bash", "/usr/local/bin/entrypoint.sh"]

CMD ["/bin/bash"]
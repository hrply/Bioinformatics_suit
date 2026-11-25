# docker环境配置

使用build.sh进行安装，脚本读取环境信息并依次构建base→R→cpu/gpu→final(cpu/gpu)。

## GitHub 包安装方式（2026-11 起：SSH 克隆）

api.github.com 间歇性 SSL 重置导致 `install_github` 频繁失败，R 阶段的 GitHub 包（presto、MAST、Seurat 系列、monocle3、Giotto 等）已统一改为 **SSH 克隆**：

- 构建文件内：`remotes::install_git('git@github.com:owner/repo.git', git = 'external')`，对应 RUN 行标注 `--mount=type=ssh`（仅声明，不含任何 key）
- 构建命令统一带 **`--ssh default`**（build.sh 已内置），BuildKit 把宿主 ssh-agent 转发进构建，**私钥只存在于宿主 agent，不进入镜像和构建文件**
- build.sh 启动时自动执行 `setup_ssh_agent`：没有 agent 就启动（socket `/tmp/rbio_ssh_agent.sock`），并加载 `~/.ssh/github_rsa`（可用 `GITHUB_SSH_KEY=<路径>` 覆盖）

手动构建时等价操作：

```bash
eval "$(ssh-agent -s)" && ssh-add ~/.ssh/github_rsa
docker build --ssh default -f Rbio_R.dockerfile ...
```

注意：宿主 `~/.ssh/config` 中 `IdentityFile` 若写绝对路径，容器内需能访问同路径（本方案走 agent 转发，不依赖文件路径，无此问题）。少数 GitHub 包仍保留 `external_files/*.tar.gz` 本地安装兜底（如 MAST，注意其默认分支为 devel）。

** 使用方法 **
```bash
bash -x build.sh --mirror china --github-proxy http:// --final --gpu > build.log 2>&1 &
# 如果中途在某个stage出错中断，可以不从头开始构建
# bash -x build.sh --mirror china --github-proxy http:// --final --gpu --stage 3 > build.log 2>&1 & #从stage 3开始继续构建(stage3重建而后继续往下)
```
** 注意 **

因为RAPIDS目前最新的26.02仍然基于0.65以下的numba/ 1.x numpy构建，而scanpy新版则基于2.x numpy，存在冲突，因此GPU镜像锁定了部分软件版本

** 环境测试脚本 **

- Rbio_verify.R和Rbio_verify.py分别用于测试R包以及python包正确安装。
- AnalysisSample.py则用于模拟测试构建的RAPIDS运算容器能否正确加载cuda环境进行工作。
- AnalysisDemo.py用于载入nature文章（doi ：10.1038/s41586-024-07571-1）的[单细胞数据集](https://cellxgene.cziscience.com/collections/f11cb29c-b546-4738-9bd8-66ea621a7bd5 "Single-cell integration reveals metaplasia in inflammatory gut diseases")进行数据分析以测试GPU加速环境能否正常工作的脚本。 用法：将脚本和h5ad数据通过数据卷加载至容器内/data目录后，重命名数据为sample.h5ad，而后运行 `docker exec python /data/AnalysisDemo.py /data/sample.h5ad`

## 2026-11-25 pixi 环境修复记录（补丁层方式）

- 历史构建中 `pixi install --all && ... || true` 静默吞掉求解失败，导致镜像缺 9 个 pixi 环境
- 根因（详见 R46/external_files/pixi_env/pixi.toml 注释）：solve-group 混组无解 + tuna PyPI 缺 dynamo-release
- 修复方式：`FROM rbio:latest` + COPY pixi 二进制 + 修复版 toml + `pixi install --all`（等价于原 Rbio_gpu_final 的 pixi 段）
- 当前 `rbio:latest` = 2026-11-24 全量重建版 + 1 个 pixi 补丁层；未来从本目录 build.sh 全量重建会自然包含修复（toml 已修正）

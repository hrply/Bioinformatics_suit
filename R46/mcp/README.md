# rbio MCP 运行时（mcphub 后端）

容器内 Type-1 MCP 服务，监听 `:9700`（仅 bio-network 容器间可达，不发布宿主机端口）。
模板源文件维护于 `/home/bio/software/fastmcp/type1_runtime_server.py`（部署与陷阱见其 README.md）。

## 组成

- `runtime_server.py` — Type-1 模板副本，compose 以 ro 挂载到容器 `/opt/mcp/`
- 启动逻辑在 `../entrypoint.sh`（容器启动即拉起，日志 `/data/mcp/server.log`）
- 运行环境：容器内独立 venv `/custom/python/mcp_venv`（docker 命名卷持久化，
  需 `PYTHONPATH=/opt/venv/lib/python3.12/site-packages` 复用主环境包）

## 更新流程（热覆盖）

模板更新后，逐项目同步副本并重启进程：

```bash
# 1. 覆盖本项目副本（ro 挂载，容器内即时可见）
cp /home/bio/software/fastmcp/type1_runtime_server.py mcp/runtime_server.py

# 2. 重启容器内进程
docker exec rbio sh -c "pkill -f runtime_server.py"
docker exec -d rbio bash -c 'cd /opt/mcp && PYTHONPATH=/opt/venv/lib/python3.12/site-packages \
  /custom/python/mcp_venv/bin/python runtime_server.py >> /data/mcp/server.log 2>&1'
```

## 验证

```bash
docker exec rbio sh -c "ps aux | grep runtime_server | grep -v grep"
curl -s http://localhost:20431/health   # mcphub 侧 backends 应含 rbio
```

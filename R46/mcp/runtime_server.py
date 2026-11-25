#!/usr/bin/env python3
"""
Type-1 通用 MCP 服务端模板 —— 给「运行时环境容器」(docking / rbio / 未来的计算容器) 用。

能力（对应需求三分法）:
  1. 读取容器内文件:  list_dir / read_file (可限定根目录 MCP_ROOT)
  2. 传入代码并执行:  write_file 写入 + run_command 执行
  3. 取执行日志:      run_command 直接返回 stdout/stderr;
                     若脚本自己把日志写进文件, 用 read_file 读即可

环境变量:
  MCP_NAME           服务显示名, 默认 "runtime" (hermes 侧命名空间由 config 键名决定, 与此无关)
  MCP_ABOUT          容器能力声明, 会附加到每个工具描述里让 agent 自动认路
                     (hermes 不读取 MCP 协议的 server instructions, 工具描述是唯一可靠通道)
  MCP_ROOT           可访问的根目录, 默认 "/" (整个容器), 可限定如 "/data"
  MCP_CMD_TIMEOUT    run_command 默认超时秒数, 默认 300
  MCP_MAX_OUTPUT     run_command 返回内容截断上限(字符), 默认 200000
  MCP_MAX_FILE_READ  read_file 单次读取上限(字符), 默认 200000

部署与陷阱见同目录 README.md。端口约定 9700, 仅容器网络内可达, 不发布宿主机。
"""
import os
import subprocess
import time
from pathlib import Path

from fastmcp import FastMCP

ROOT = os.path.realpath(os.environ.get("MCP_ROOT", "/"))
CMD_TIMEOUT = int(os.environ.get("MCP_CMD_TIMEOUT", "300"))
MAX_OUTPUT = int(os.environ.get("MCP_MAX_OUTPUT", "200000"))
MAX_FILE_READ = int(os.environ.get("MCP_MAX_FILE_READ", "200000"))

ABOUT = os.environ.get("MCP_ABOUT", "").strip()
mcp = FastMCP(os.environ.get("MCP_NAME", "runtime"))


def _resolve(path: str) -> Path:
    raw = os.path.expanduser(path)
    if not raw.startswith("/") or any(seg == ".." for seg in raw.split("/")):
        raise ValueError(f"非法路径 {path}: 必须是绝对路径且不含 .. 段")
    p = Path(os.path.realpath(raw))
    if not str(p).startswith(ROOT.rstrip("/") + "/") and str(p) != ROOT:
        raise ValueError(f"path {path} 在 MCP_ROOT={ROOT} 之外")
    return p


def _clip(text: str, limit: int) -> str:
    if len(text) <= limit:
        return text
    return text[:limit] + f"\n...[截断, 共 {len(text)} 字符, 只显示前 {limit}]"


def list_dir(path: str) -> str:
    """列出容器内目录: 名称、类型、大小、修改时间。最多 500 项。path 为容器内路径。"""
    p = _resolve(path)
    if not p.is_dir():
        return f"不是目录: {path}"
    rows = []
    for c in sorted(p.iterdir(), key=lambda x: x.name)[:500]:
        try:
            st = c.stat()
            kind = "d" if c.is_dir() else ("l" if c.is_symlink() else "f")
            rows.append(f"{kind} {st.st_size:>12} {time.strftime('%Y-%m-%d %H:%M', time.localtime(st.st_mtime))}  {c.name}")
        except OSError as e:
            rows.append(f"? {'':>12} {'':16}  {c.name}  ({e})")
    return f"{p} ({len(rows)} 项)\n" + "\n".join(rows)


def read_file(path: str, offset: int = 0, limit: int = 500) -> str:
    """读容器内文本文件: 按行窗口读取, 默认 offset=0 起 500 行。
    大文件分段读; 二进制内容会以替换字符显示。path 为容器内路径。"""
    p = _resolve(path)
    if not p.is_file():
        return f"不是文件: {path}"
    with open(p, "r", errors="replace") as f:
        lines = f.readlines()
    total = len(lines)
    chunk = "".join(lines[offset : offset + limit])
    return f"{p} 共 {total} 行, 返回第 {offset}~{min(offset + limit, total)} 行:\n" + _clip(chunk, MAX_FILE_READ)


def write_file(path: str, content: str, append: bool = False) -> str:
    """向容器内写文件(自动创建父目录)。用于把写好的代码/脚本传入容器, 再用 run_command 执行。"""
    p = _resolve(path)
    p.parent.mkdir(parents=True, exist_ok=True)
    with open(p, "a" if append else "w") as f:
        f.write(content)
    return f"已写入 {p} ({len(content)} 字符, {'追加' if append else '覆盖'})"


def run_command(command: str, timeout: int = 0) -> str:
    """在容器内用 bash 执行任意命令并直接返回 stdout+stderr、退出码、耗时。
    可用于 grep/查找等只读操作, 也可执行 write_file 写入的脚本;
    脚本日志若写入文件, 用 read_file 读取。timeout 秒, 0 表示用默认值。"""
    t0 = time.time()
    try:
        r = subprocess.run(
            ["bash", "-lc", command],
            capture_output=True,
            text=True,
            timeout=timeout or CMD_TIMEOUT,
        )
        out = (r.stdout or "") + (("\n[stderr]\n" + r.stderr) if r.stderr else "")
        return (
            f"$ {command}\nexit={r.returncode}  耗时 {time.time() - t0:.1f}s\n"
            + _clip(out or "(无输出)", MAX_OUTPUT)
        )
    except subprocess.TimeoutExpired:
        return f"$ {command}\n超时 (> {timeout or CMD_TIMEOUT}s) 被终止, 耗时 {time.time() - t0:.1f}s"


if ABOUT:
    for _fn in (list_dir, read_file, write_file, run_command):
        _fn.__doc__ = (_fn.__doc__ or "") + f"\n\n[所属环境] {ABOUT}"

for _fn in (list_dir, read_file, write_file, run_command):
    mcp.tool(_fn)


if __name__ == "__main__":
    mcp.run(transport="http", host="0.0.0.0", port=9700)

#!/usr/bin/env bash
# 一键导出 Web 版并在局域网发布（macOS bash 3.2 兼容）。
#
#   ./tools/serve_web.sh                 # 导出 Web 发布包 + 局域网服务（默认 8000 端口）
#   ./tools/serve_web.sh -p 9000         # 指定端口
#   ./tools/serve_web.sh --no-export     # 跳过导出，直接发布现有 build/web
#   GODOT_BIN=/path/to/godot ./tools/serve_web.sh
#
# 浏览器打开脚本打印的「局域网」地址即可；首次运行若 macOS 弹出防火墙提示，请允许 python3 接入局域网。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="$ROOT/build/web"
PORT=8000
DO_EXPORT=1
GODOT_BIN="${GODOT_BIN:-godot}"
EXPORT_PRESET="Web"

usage() {
  sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
}

detect_lan_ip() {
  local iface ip
  iface="$(route -n get default 2>/dev/null | awk '/interface:/{print $2; exit}')"
  if [ -n "${iface:-}" ]; then
    ip="$(ipconfig getifaddr "$iface" 2>/dev/null || true)"
    if [ -n "$ip" ]; then printf '%s' "$ip"; return 0; fi
  fi
  for iface in en0 en1 en2; do
    ip="$(ipconfig getifaddr "$iface" 2>/dev/null || true)"
    if [ -n "$ip" ]; then printf '%s' "$ip"; return 0; fi
  done
  ip="$(ifconfig 2>/dev/null | awk '/inet / && $2 != "127.0.0.1" {print $2; exit}')"
  printf '%s' "${ip:-127.0.0.1}"
}

while [ $# -gt 0 ]; do
  case "$1" in
    -p|--port)
      [ $# -ge 2 ] || { echo "缺少端口号" >&2; exit 2; }
      PORT="$2"; shift 2 ;;
    --no-export)
      DO_EXPORT=0; shift ;;
    -h|--help)
      usage; exit 0 ;;
    *)
      echo "未知参数：$1" >&2; usage; exit 2 ;;
  esac
done

case "$PORT" in
  ''|*[!0-9]*) echo "端口必须是数字：$PORT" >&2; exit 2 ;;
esac
if [ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ]; then
  echo "端口超出范围：$PORT" >&2; exit 2
fi

if lsof -nP -iTCP:"$PORT" -sTCP:LISTEN >/dev/null 2>&1; then
  echo "端口 $PORT 已被占用；换一个端口：$0 -p 9000" >&2
  exit 1
fi

if [ "$DO_EXPORT" = "1" ]; then
  if command -v "$GODOT_BIN" >/dev/null 2>&1; then
    echo "▶ 导出 Web 发布包（预设：${EXPORT_PRESET}）→ $OUT_DIR"
    mkdir -p "$OUT_DIR"
    if ! "$GODOT_BIN" --headless --path "$ROOT" --export-release "$EXPORT_PRESET" "$OUT_DIR/index.html"; then
      echo "⚠ 导出失败：检查导出模板与 export_presets.cfg" >&2
      if [ -f "$OUT_DIR/index.html" ]; then
        echo "→ 继续发布现有 build/web" >&2
      else
        exit 1
      fi
    fi
  else
    echo "⚠ 未找到 Godot（可用 GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot 指定）" >&2
    if [ -f "$OUT_DIR/index.html" ]; then
      echo "→ 改用现有 build/web" >&2
    else
      exit 1
    fi
  fi
fi

if [ ! -f "$OUT_DIR/index.html" ]; then
  echo "缺少 $OUT_DIR/index.html；先执行一次不带 --no-export 的部署。" >&2
  exit 1
fi

LAN_IP="$(detect_lan_ip)"

echo ""
echo "════════ 局域网 Web 服务已启动 ════════"
echo "  本机：  http://localhost:${PORT}/"
if [ "$LAN_IP" != "127.0.0.1" ]; then
  echo "  局域网：http://${LAN_IP}:${PORT}/"
else
  echo "  局域网：未检测到非回环网卡，请确认已连接 Wi-Fi/网线"
fi
echo "  目录：  $OUT_DIR"
echo "  停止：  Ctrl+C"
echo "═══════════════════════════════════════"
echo ""

PORCELAIN_SERVER_DIR="$OUT_DIR" python3 - "$PORT" <<'PY'
import functools
import http.server
import os
import socketserver
import sys


class LanHandler(http.server.SimpleHTTPRequestHandler):
    # Godot Web 发布包必需/推荐的 MIME 类型，覆盖 Python 默认表。
    extensions_map = {
        **http.server.SimpleHTTPRequestHandler.extensions_map,
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
        ".js": "text/javascript",
        ".json": "application/json",
    }

    def end_headers(self):
        # 单线程导出也要跨源隔离头：便于后续开启线程版模板。
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        self.send_header("Cache-Control", "no-store")
        super().end_headers()

    def log_message(self, fmt, *args):
        sys.stderr.write("  %s\n" % (fmt % args))


def main():
    port = int(sys.argv[1])
    root = os.environ["PORCELAIN_SERVER_DIR"]
    socketserver.TCPServer.allow_reuse_address = True
    handler = functools.partial(LanHandler, directory=root)
    with socketserver.ThreadingTCPServer(("0.0.0.0", port), handler) as httpd:
        httpd.daemon_threads = True
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\n已停止局域网服务。")


if __name__ == "__main__":
    main()
PY

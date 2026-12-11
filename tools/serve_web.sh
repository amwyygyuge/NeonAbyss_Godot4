#!/usr/bin/env bash
# 一键导出 Web 版并在局域网发布（macOS bash 3.2 兼容）。
#
#   ./tools/serve_web.sh                 # 导出 Web 发布包 + 局域网 HTTPS 服务（默认 8000 端口）
#   ./tools/serve_web.sh -p 9000         # 指定端口
#   ./tools/serve_web.sh --no-export     # 跳过导出，直接发布现有 build/web
#   ./tools/serve_web.sh --http          # 用普通 HTTP 发布（局域网浏览器会静音，仅调试用）
#   ./tools/serve_web.sh --no-compress   # 跳过 gzip 预压缩（默认后台压缩 wasm/pck 并带 Cache 头）
#   GODOT_BIN=/path/to/godot ./tools/serve_web.sh
#
# 默认使用自签 HTTPS：浏览器只在 HTTPS 或 localhost 下开放 AudioWorklet，普通 HTTP 的局域网地址会完全没有声音。
# 首次打开需在浏览器警告页点「高级 → 继续前往」。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="$ROOT/build/web"
CERT_DIR="$ROOT/build/.lan-cert"
PORT=8000
DO_EXPORT=1
USE_HTTPS=1
DO_COMPRESS=1
GODOT_BIN="${GODOT_BIN:-godot}"
EXPORT_PRESET="Web"

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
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

ensure_cert() {
  local cert="$CERT_DIR/lan.crt" key="$CERT_DIR/lan.key"
  if [ -f "$cert" ] && [ -f "$key" ]; then
    if openssl x509 -in "$cert" -noout -text 2>/dev/null | grep -q "IP Address:${LAN_IP}"; then
      printf '%s' "$cert"
      return 0
    fi
  fi
  if ! command -v openssl >/dev/null 2>&1; then
    return 1
  fi
  mkdir -p "$CERT_DIR"
  if ! openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
      -keyout "$key" -out "$cert" \
      -subj "/CN=NeonAbyss-LAN" \
      -addext "subjectAltName=DNS:localhost,IP:127.0.0.1,IP:${LAN_IP}" >/dev/null 2>&1; then
    return 1
  fi
  printf '%s' "$cert"
}

while [ $# -gt 0 ]; do
  case "$1" in
    -p|--port)
      [ $# -ge 2 ] || { echo "缺少端口号" >&2; exit 2; }
      PORT="$2"; shift 2 ;;
    --no-export)
      DO_EXPORT=0; shift ;;
    --http)
      USE_HTTPS=0; shift ;;
    --no-compress)
      DO_COMPRESS=0; shift ;;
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
TLS_CERT=""
TLS_KEY=""
if [ "$USE_HTTPS" = "1" ]; then
  TLS_CERT="$(ensure_cert || true)"
  if [ -n "$TLS_CERT" ]; then
    TLS_KEY="$CERT_DIR/lan.key"
  else
    echo "⚠ 无法生成自签证书（缺少 openssl）；改用 HTTP，局域网浏览器将没有声音。" >&2
    USE_HTTPS=0
  fi
fi

SCHEME="http"
if [ "$USE_HTTPS" = "1" ]; then
  SCHEME="https"
fi

echo ""
echo "════════ 局域网 Web 服务已启动 ════════"
echo "  本机：  ${SCHEME}://localhost:${PORT}/"
if [ "$LAN_IP" != "127.0.0.1" ]; then
  echo "  局域网：${SCHEME}://${LAN_IP}:${PORT}/"
else
  echo "  局域网：未检测到非回环网卡，请确认已连接 Wi-Fi/网线"
fi
echo "  目录：  $OUT_DIR"
echo "  停止：  Ctrl+C"
if [ "$USE_HTTPS" = "1" ]; then
  echo "  提示：  自签证书首次打开需点「高级 → 继续前往」；HTTPS 才能让浏览器启用音频。"
  echo "  提示：  仅适配桌面 Chrome/Edge；未做手机触摸适配。"
fi
echo "═══════════════════════════════════════"
echo ""

PORCELAIN_SERVER_DIR="$OUT_DIR" \
PORCELAIN_TLS_CERT="$TLS_CERT" \
PORCELAIN_TLS_KEY="$TLS_KEY" \
PORCELAIN_COMPRESS="$DO_COMPRESS" \
python3 - "$PORT" <<'PYSRV'
import functools
import gzip
import http.server
import os
import socketserver
import ssl
import sys
import threading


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
        # 跨源隔离头：Godot Web 音频/线程需要，HTTPS 下才生效。
        self.send_header("Cross-Origin-Opener-Policy", "same-origin")
        self.send_header("Cross-Origin-Embedder-Policy", "require-corp")
        # no-cache = 允许落盘、每次用 ETag/Last-Modified 复验；命中即 304，不再重传整包。
        self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def log_message(self, fmt, *args):
        sys.stderr.write("  %s\n" % (fmt % args))

    def _encoded_path(self):
        """返回 (预压缩文件路径, 编码)；客户端不支持或文件缺失时返回 (None, None)。"""
        accepts = self.headers.get("Accept-Encoding", "")
        plain = self.translate_path(self.path)
        for suffix, encoding in ((".br", "br"), (".gz", "gzip")):
            if encoding not in accepts:
                continue
            candidate = plain + suffix
            if not os.path.isfile(candidate):
                continue
            # 源文件重新导出过就忽略旧压缩包，避免把上一版内容发给浏览器。
            if os.path.getmtime(candidate) >= os.path.getmtime(plain):
                return candidate, encoding
        return None, None

    def do_GET(self):
        encoded, encoding = self._encoded_path()
        if not encoded:
            return super().do_GET()
        plain = self.translate_path(self.path)
        stat = os.stat(plain)
        etag = 'W/"%d-%d"' % (int(stat.st_mtime), stat.st_size)
        self.send_response(200 if self.headers.get("If-None-Match") != etag else 304)
        self.send_header("ETag", etag)
        self.send_header("Content-Type", self.guess_type(plain))
        self.send_header("Vary", "Accept-Encoding")
        if self.headers.get("If-None-Match") == etag:
            self.end_headers()
            return
        self.send_header("Content-Encoding", encoding)
        self.send_header("Content-Length", str(os.path.getsize(encoded)))
        self.end_headers()
        with open(encoded, "rb") as handle:
            self.wfile.write(handle.read())


def compress_async(root):
    """后台把 wasm/pck/js 压成 .gz；源文件更新过就重压，页面首开不阻塞。"""
    # pck 里已经是压缩过的图/音频，gzip 只能省几个百分点，不值得写一份 78MB 副本；
    # 浏览器侧靠 Service Worker 做整包缓存。
    targets = ["index.wasm", "index.js",
               "index.audio.worklet.js", "index.audio.position.worklet.js"]

    def work():
        for name in targets:
            src = os.path.join(root, name)
            dst = src + ".gz"
            if not os.path.isfile(src):
                continue
            if os.path.isfile(dst) and os.path.getmtime(dst) >= os.path.getmtime(src):
                continue
            tmp = dst + ".tmp"
            try:
                with open(src, "rb") as fin, gzip.open(tmp, "wb", compresslevel=6) as fout:
                    while True:
                        chunk = fin.read(4 * 1024 * 1024)
                        if not chunk:
                            break
                        fout.write(chunk)
                os.replace(tmp, dst)  # 原子替换：半成品不会以正式文件名出现在磁盘上
                sys.stderr.write("  预压缩完成：%s (%.1f MB)\n" % (name, os.path.getsize(dst) / 1048576.0))
            except OSError as err:
                sys.stderr.write("  预压缩失败：%s (%s)\n" % (name, err))

    threading.Thread(target=work, daemon=True).start()


def main():
    port = int(sys.argv[1])
    root = os.environ["PORCELAIN_SERVER_DIR"]
    cert = os.environ.get("PORCELAIN_TLS_CERT", "")
    key = os.environ.get("PORCELAIN_TLS_KEY", "")
    if os.environ.get("PORCELAIN_COMPRESS", "1") == "1":
        compress_async(root)
    socketserver.TCPServer.allow_reuse_address = True
    handler = functools.partial(LanHandler, directory=root)
    with socketserver.ThreadingTCPServer(("0.0.0.0", port), handler) as httpd:
        httpd.daemon_threads = True
        if cert and key:
            ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
            ctx.load_cert_chain(cert, key)
            httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True)
        try:
            httpd.serve_forever()
        except KeyboardInterrupt:
            print("\n已停止局域网服务。")


if __name__ == "__main__":
    main()
PYSRV

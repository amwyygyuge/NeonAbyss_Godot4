#!/usr/bin/env bash
# 按项目实际字符集子集化内置中文字体，降低 Web 包体。
# 原始字体保留在 assets/fonts/source/（导出已排除）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
FONT_DIR="$ROOT/assets/fonts"
SOURCE_DIR="$FONT_DIR/source"
VENV="${FONT_VENV:-$ROOT/.fonttools-venv}"
CHARSET="$(mktemp -t neon_charset.XXXXXX)"

if [ ! -x "$VENV/bin/pyftsubset" ]; then
	echo "▶ 创建 fonttools 虚拟环境：$VENV"
	python3 -m venv "$VENV"
	"$VENV/bin/pip" install --quiet fonttools brotli
fi

python3 - "$ROOT" "$CHARSET" <<'PY'
import sys
from pathlib import Path

root = Path(sys.argv[1])
out = Path(sys.argv[2])
chars = set()
for path in root.rglob("*"):
    if not path.is_file() or path.suffix not in {".gd", ".tscn", ".tres", ".html", ".godot", ".cfg"}:
        continue
    if ".godot" in path.parts or "build" in path.parts:
        continue
    try:
        chars.update(path.read_text(encoding="utf-8"))
    except (UnicodeDecodeError, OSError):
        pass
chars.update("，。！？：；、“”‘’（）【】《》·—…￥％◆◇★☆※■□▲▼→←↑↓¢√×⚡　")
chars.update(chr(i) for i in range(32, 127))
text = "".join(sorted(c for c in chars if c.isprintable() or c == "\u3000"))
out.write_text(text, encoding="utf-8")
print("字符集：%d 个" % len(text))
PY

for pair in "NotoSansSC-Regular.otf" "NotoSansSC-Bold.otf" "SmileySans-Oblique.ttf"; do
	echo "▶ 子集化 $pair"
	"$VENV/bin/pyftsubset" "$SOURCE_DIR/$pair" \
		--text-file="$CHARSET" \
		--output-file="$FONT_DIR/$pair" \
		--layout-features='*' --glyph-names --symbol-cmap --legacy-cmap \
		--notdef-glyph --notdef-outline --recommended-glyphs
done

rm -f "$CHARSET"
echo "完成。重新导入：godot --headless --path \"$ROOT\" --import"

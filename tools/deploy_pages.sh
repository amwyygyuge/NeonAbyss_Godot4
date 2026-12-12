#!/usr/bin/env bash
# 导出 Web 发布包并发布到 GitHub Pages（gh-pages 分支），保留单条部署提交。
#
#   ./tools/deploy_pages.sh
#   GODOT_BIN=/Applications/Godot.app/Contents/MacOS/Godot ./tools/deploy_pages.sh
#
# 首次使用前需在仓库设置里把 Pages 源指向 gh-pages 分支的根目录。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT_BIN="${GODOT_BIN:-godot}"
EXPORT_PRESET="Web"
OUT_DIR="$ROOT/build/web"
PAGES_BRANCH="gh-pages"
REMOTE="${PAGES_REMOTE:-origin}"
PAGES_URL="https://amwyygyuge.github.io/NeonAbyss_Godot4/"

if ! command -v "$GODOT_BIN" >/dev/null 2>&1; then
	echo "找不到 Godot：$GODOT_BIN（用 GODOT_BIN=... 指定）" >&2
	exit 1
fi

echo "▶ 导出 Web 发布包（预设：${EXPORT_PRESET}）→ $OUT_DIR"
mkdir -p "$OUT_DIR"
"$GODOT_BIN" --headless --path "$ROOT" --export-release "$EXPORT_PRESET" "$OUT_DIR/index.html"

WORKTREE="$(mktemp -d "${TMPDIR:-/tmp}/neon-pages.XXXXXX")"
rmdir "$WORKTREE"
DEPLOY_BRANCH="pages-deploy-$$"
cleanup() {
	git -C "$ROOT" worktree remove --force "$WORKTREE" >/dev/null 2>&1 || rm -rf "$WORKTREE"
	git -C "$ROOT" branch -D "$DEPLOY_BRANCH" >/dev/null 2>&1 || true
}
trap cleanup EXIT

# 每次部署重新起一条无父提交，gh-pages 只保留最新静态包，避免仓库体积线性增长。
git -C "$ROOT" worktree add --quiet --detach "$WORKTREE" HEAD
git -C "$WORKTREE" checkout --quiet --orphan "$DEPLOY_BRANCH"
git -C "$WORKTREE" rm -rfq .

# 排除本地预压缩副本：GitHub Pages 自带 gzip 与缓存，不让它们进入提交。
rsync -a --delete \
	--exclude='.git' \
	--exclude='.nojekyll' \
	--exclude='*.gz' \
	--exclude='.DS_Store' \
	"$OUT_DIR/" "$WORKTREE/"
touch "$WORKTREE/.nojekyll"

git -C "$WORKTREE" add -A
AUTHOR_NAME="$(git -C "$ROOT" config user.name)"
AUTHOR_EMAIL="$(git -C "$ROOT" config user.email)"
git -C "$WORKTREE" -c user.name="$AUTHOR_NAME" -c user.email="$AUTHOR_EMAIL" \
	commit -qm "deploy: Web 版静态包 $(date '+%Y-%m-%d %H:%M')"

echo "▶ 推送 $PAGES_BRANCH"
git -C "$WORKTREE" push --quiet --force "$REMOTE" "HEAD:${PAGES_BRANCH}"

echo "✔ 已发布：$PAGES_URL"
echo "  GitHub Pages 构建通常需要约 30 秒；更新后若无变化请强制刷新（Cmd+Shift+R）。"

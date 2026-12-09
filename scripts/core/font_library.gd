class_name FontLibrary
## Bundled CJK font provider shared by the global theme, HUD and VFX text.
## Web exports cannot access system fonts: SystemFont silently falls back to the
## engine's Latin-only built-in font there, so every Chinese glyph rendered as tofu.
## All UI surfaces therefore load Noto Sans SC (OFL) from res:// instead;
## headings additionally use Smiley Sans (OFL) through display_font().

enum Weight { REGULAR, BOLD }

const REGULAR_PATH := "res://assets/fonts/NotoSansSC-Regular.otf"
const BOLD_PATH := "res://assets/fonts/NotoSansSC-Bold.otf"
## Smiley Sans (OFL) adds a condensed angled display face for headings and banners.
const DISPLAY_PATH := "res://assets/fonts/SmileySans-Oblique.ttf"
const NATIVE_FONT_NAMES := [
	"PingFang SC",
	"Hiragino Sans GB",
	"Heiti SC",
	"Microsoft YaHei",
	"Noto Sans CJK SC",
	"Noto Sans SC",
	"sans-serif",
]
const NATIVE_WEIGHT_REGULAR := 400
const NATIVE_WEIGHT_BOLD := 700

static var _cache: Dictionary = {}
static var _display_cache: Font = null

static func display_font() -> Font:
	if _display_cache != null:
		return _display_cache
	var bundled: Font = _load_font_file(DISPLAY_PATH)
	if bundled is FontFile:
		# Smiley Sans 只带正文常用字；◆ ◎ ※ ■ 等符号缺字，Web 无系统字体回退会渲染成豆腐块。
		(bundled as FontFile).fallbacks = [ui_font(Weight.REGULAR)]
	_display_cache = bundled if bundled != null else ui_font(Weight.BOLD)
	return _display_cache

static func ui_font(weight: Weight = Weight.REGULAR) -> Font:
	if _cache.has(weight):
		return _cache[weight] as Font
	var path: String = BOLD_PATH if weight == Weight.BOLD else REGULAR_PATH
	var bundled: Font = _load_font_file(path)
	var resolved: Font = bundled if bundled != null else _make_native_fallback(weight)
	_cache[weight] = resolved
	return resolved

static func _load_font_file(path: String) -> Font:
	var res: Resource = load(path)
	if res is FontFile:
		var ff := res as FontFile
		ff.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		ff.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		return ff
	if res is Font:
		return res as Font
	return null

static func _make_native_fallback(weight: Weight) -> Font:
	var sf := SystemFont.new()
	sf.font_names = PackedStringArray(NATIVE_FONT_NAMES)
	sf.font_weight = NATIVE_WEIGHT_BOLD if weight == Weight.BOLD else NATIVE_WEIGHT_REGULAR
	return sf

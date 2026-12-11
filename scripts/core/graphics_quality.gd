class_name GraphicsQuality
extends RefCounted

## 桌面画质档位（Web/GL Compatibility 保留既有兼容光照配置，不受此档位抬高）。
## 低档优先保证 720p 60fps：关闭 SSAO/SSIL/SSR/体积雾，MSAA 关闭并以 0.85 渲染 3D。

enum Level { LOW, MEDIUM, HIGH }

const LEVEL_ORDER: Array[int] = [Level.LOW, Level.MEDIUM, Level.HIGH]
const LEVEL_NAMES: Dictionary = {
	Level.LOW: "低",
	Level.MEDIUM: "中",
	Level.HIGH: "高",
}
const LEVEL_KEYS: Dictionary = {
	"low": Level.LOW,
	"medium": Level.MEDIUM,
	"high": Level.HIGH,
}
const DEFAULT_LEVEL: int = Level.MEDIUM
const LOW_RENDER_SCALE: float = 0.85
const MEDIUM_RENDER_SCALE: float = 1.0
const HIGH_RENDER_SCALE: float = 1.0


static func clamp_level(level: int) -> int:
	return clampi(level, int(Level.LOW), int(Level.HIGH))


static func level_name(level: int) -> String:
	return str(LEVEL_NAMES.get(clamp_level(level), LEVEL_NAMES[DEFAULT_LEVEL]))


static func next_level(level: int) -> int:
	var idx: int = LEVEL_ORDER.find(clamp_level(level))
	return int(LEVEL_ORDER[(idx + 1) % LEVEL_ORDER.size()])


static func from_name(value: String) -> int:
	return int(LEVEL_KEYS.get(value.to_lower(), DEFAULT_LEVEL))

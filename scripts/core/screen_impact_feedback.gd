class_name ScreenImpactFeedback
extends RefCounted

## 屏幕打击反馈的帧级包络：
## - 受击红边按时间衰减（持续威胁感，不能按帧硬切）
## - 对比度冲击与漫画冲击帧按渲染帧保持后硬切（2~3 帧的“帧感”，不是渐隐光）
## 冲击帧带命中点 UV 与通道色，供全屏后处理从真实命中位置发散。

const HIT_FLASH_DECAY: float = 1.8
const IMPACT_FLASH_FRAMES: int = 2
const IMPACT_FRAME_FRAMES: int = 3
const IMPACT_FRAME_COOLDOWN: float = 0.10
const DEFAULT_IMPACT_UV: Vector2 = Vector2(0.5, 0.5)
const DEFAULT_IMPACT_COLOR: Color = Color(1.0, 0.95, 0.84)

var hit_flash: float = 0.0
var hit_dir: Vector2 = Vector2.ZERO
## 光敏/无障碍降级：关闭 3 帧强冲击帧，仅保留轻微的对比度冲击。
var strong_frames_enabled: bool = true
var impact_uv: Vector2 = DEFAULT_IMPACT_UV
var impact_color: Color = DEFAULT_IMPACT_COLOR

var _flash: FrameEnvelope = FrameEnvelope.new()
var _frame: FrameEnvelope = FrameEnvelope.new()
var _frame_cooldown: float = 0.0
var _priority_floor := 0.0

var impact_flash: float:
	get:
		return _flash.value

var impact_frame: float:
	get:
		return _frame.value


func request_hit_flash(intensity: float) -> void:
	hit_flash = maxf(hit_flash, intensity)


func set_hit_dir(dir: Vector2) -> void:
	hit_dir = dir.normalized() if dir.length_squared() > 0.001 else Vector2.ZERO


func request_impact_flash(intensity: float) -> void:
	if intensity <= 0.0:
		return
	_flash.request(intensity, IMPACT_FLASH_FRAMES)


func request_impact_frame(request: ImpactFrameRequest, screen_uv: Vector2) -> void:
	if not strong_frames_enabled or request == null or request.strength <= 0.0:
		return
	# 冷却只挡不弱于当前的重复请求；更强的击杀/换相位仍可升级覆盖。
	if _frame_cooldown > 0.0 and request.strength <= _priority_floor:
		return
	_priority_floor = request.strength
	_frame.request(request.strength, IMPACT_FRAME_FRAMES)
	_frame_cooldown = IMPACT_FRAME_COOLDOWN
	impact_uv = screen_uv.clamp(Vector2.ZERO, Vector2.ONE)
	impact_color = request.color


func step(delta: float) -> void:
	hit_flash = maxf(0.0, hit_flash - delta * HIT_FLASH_DECAY)
	if hit_flash <= 0.001:
		hit_dir = Vector2.ZERO
	_frame_cooldown = maxf(0.0, _frame_cooldown - delta)
	_flash.step()
	_frame.step()


func reset() -> void:
	hit_flash = 0.0
	hit_dir = Vector2.ZERO
	_frame_cooldown = 0.0
	_priority_floor = 0.0
	impact_uv = DEFAULT_IMPACT_UV
	impact_color = DEFAULT_IMPACT_COLOR
	_flash.reset()
	_frame.reset()


class FrameEnvelope:
	var value: float = 0.0
	var frames: int = 0
	var peak: float = 0.0

	func request(intensity: float, hold_frames: int) -> void:
		peak = maxf(peak, intensity)
		frames = maxi(frames, hold_frames)

	func step() -> void:
		if frames <= 0:
			value = 0.0
			peak = 0.0
			return
		frames -= 1
		value = peak

	func reset() -> void:
		value = 0.0
		frames = 0
		peak = 0.0

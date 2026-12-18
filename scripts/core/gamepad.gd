extends RefCounted
## PlayStation-style controller helpers (works with any SDL gamepad Godot recognises).
## Godot names buttons by Xbox position: A = Cross, B = Circle, X = Square, Y = Triangle.

const CROSS := JOY_BUTTON_A
const CIRCLE := JOY_BUTTON_B
const SQUARE := JOY_BUTTON_X
const TRIANGLE := JOY_BUTTON_Y
const SHARE := JOY_BUTTON_BACK
const OPTIONS := JOY_BUTTON_START
const L1 := JOY_BUTTON_LEFT_SHOULDER
const R1 := JOY_BUTTON_RIGHT_SHOULDER
const L3 := JOY_BUTTON_LEFT_STICK
const R3 := JOY_BUTTON_RIGHT_STICK
const DPAD_UP := JOY_BUTTON_DPAD_UP
const DPAD_LEFT := JOY_BUTTON_DPAD_LEFT
const DPAD_RIGHT := JOY_BUTTON_DPAD_RIGHT
const L2 := JOY_AXIS_TRIGGER_LEFT
const R2 := JOY_AXIS_TRIGGER_RIGHT

const MOVE_DEADZONE := 0.15
const LOOK_DEADZONE := 0.12
const TRIGGER_DOWN := 0.35

## Tests set this to pretend a controller is plugged in (scripts can't fake a connection).
static var forced_device := -1

## First connected controller, or -1.
static func device() -> int:
	if forced_device >= 0:
		return forced_device
	var pads := Input.get_connected_joypads()
	return pads[0] if pads.size() > 0 else -1

## Stick with a radial dead zone, rescaled so it still reaches 1.0 at full tilt.
static func stick(dev: int, x_axis: int, y_axis: int, deadzone: float) -> Vector2:
	if dev < 0:
		return Vector2.ZERO
	var v := Vector2(Input.get_joy_axis(dev, x_axis), Input.get_joy_axis(dev, y_axis))
	var length := v.length()
	if length <= deadzone:
		return Vector2.ZERO
	return v / length * minf((length - deadzone) / (1.0 - deadzone), 1.0)

static func left(dev: int) -> Vector2:
	return stick(dev, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y, MOVE_DEADZONE)

static func right(dev: int) -> Vector2:
	return stick(dev, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y, LOOK_DEADZONE)

static func held(dev: int, button: int) -> bool:
	return dev >= 0 and Input.is_joy_button_pressed(dev, button)

static func trigger(dev: int, axis: int) -> bool:
	return dev >= 0 and Input.get_joy_axis(dev, axis) > TRIGGER_DOWN

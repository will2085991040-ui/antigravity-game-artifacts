class_name BigNumber
extends RefCounted
## Arbitrary-scale non-negative idle game number (mantissa * 10^exponent).
## Normalized invariant: (mantissa == 0.0 and exponent == 0) or (1.0 <= mantissa < 10.0).

const ALPHABET: String = "abcdefghijklmnopqrstuvwxyz"
const LOG10: float = 2.302585092994046
const EPSILON: float = 1e-9

var mantissa: float = 0.0
var exponent: int = 0


func _init(m: float = 0.0, e: int = 0) -> void:
	mantissa = m
	exponent = e
	_normalize()


static func zero() -> BigNumber:
	return BigNumber.new(0.0, 0)


static func one() -> BigNumber:
	return BigNumber.new(1.0, 0)


static func from_float(v: float) -> BigNumber:
	if is_nan(v) or v <= 0.0:
		return BigNumber.new(0.0, 0)
	if is_inf(v):
		return BigNumber.new(9.999999, 308)
	return BigNumber.new(v, 0)


static func from_parts(m: float, e: int) -> BigNumber:
	return BigNumber.new(m, e)


static func from_dict(d: Dictionary) -> BigNumber:
	if d.is_empty():
		return BigNumber.zero()
	var m: float = float(d.get("mantissa", d.get("m", 0.0)))
	var e: int = int(d.get("exponent", d.get("e", 0)))
	return BigNumber.new(m, e)


static func pow_float_int(base_val: float, n: int) -> BigNumber:
	if n == 0:
		return BigNumber.one()
	if base_val <= 0.0 or is_nan(base_val):
		return BigNumber.zero()
	return BigNumber.from_float(base_val).pow_int(n)


func _normalize() -> void:
	if is_nan(mantissa) or mantissa <= 0.0:
		mantissa = 0.0
		exponent = 0
		return
	if is_inf(mantissa):
		mantissa = 9.999999
		exponent = maxi(exponent, 308)
		return
	if mantissa >= 1000.0 or mantissa < 0.001:
		var shift: int = int(floor(log(mantissa) / LOG10))
		mantissa /= pow(10.0, float(shift))
		exponent += shift
	while mantissa >= 10.0:
		mantissa *= 0.1
		exponent += 1
	while mantissa > 0.0 and mantissa < 1.0:
		mantissa *= 10.0
		exponent -= 1
	# Snap floating-point drift right next to 10.0
	if mantissa >= 10.0 - 1e-12:
		mantissa = 1.0
		exponent += 1


func clone() -> BigNumber:
	var copy: BigNumber = BigNumber.new()
	copy.mantissa = mantissa
	copy.exponent = exponent
	return copy


func is_zero() -> bool:
	return mantissa <= 0.0


func add(o: BigNumber) -> BigNumber:
	if o == null or o.is_zero():
		return clone()
	if is_zero():
		return o.clone()
	var diff: int = exponent - o.exponent
	if diff > 15:
		return clone()
	if diff < -15:
		return o.clone()
	if diff >= 0:
		return BigNumber.from_parts(mantissa + o.mantissa * pow(10.0, float(-diff)), exponent)
	return BigNumber.from_parts(o.mantissa + mantissa * pow(10.0, float(diff)), o.exponent)


func sub(o: BigNumber) -> BigNumber:
	if o == null or o.is_zero():
		return clone()
	if not gt(o):
		return BigNumber.zero()
	var diff: int = exponent - o.exponent
	if diff > 15:
		return clone()
	var res_m: float = mantissa - o.mantissa * pow(10.0, float(-diff))
	if res_m <= 1e-12:
		return BigNumber.zero()
	return BigNumber.from_parts(res_m, exponent)


func mul(o: BigNumber) -> BigNumber:
	if o == null or is_zero() or o.is_zero():
		return BigNumber.zero()
	return BigNumber.from_parts(mantissa * o.mantissa, exponent + o.exponent)


func mul_float(k: float) -> BigNumber:
	if is_zero() or is_nan(k) or k <= 0.0:
		return BigNumber.zero()
	if is_inf(k):
		return BigNumber.from_parts(mantissa, exponent + 308)
	var factor: BigNumber = BigNumber.from_float(k)
	return BigNumber.from_parts(mantissa * factor.mantissa, exponent + factor.exponent)


func div_float(k: float) -> BigNumber:
	if is_zero() or is_nan(k) or k <= 0.0 or is_inf(k):
		return BigNumber.zero()
	var divisor: BigNumber = BigNumber.from_float(k)
	return BigNumber.from_parts(mantissa / divisor.mantissa, exponent - divisor.exponent)


func div(o: BigNumber) -> BigNumber:
	if is_zero() or o == null or o.is_zero():
		return BigNumber.zero()
	return BigNumber.from_parts(mantissa / o.mantissa, exponent - o.exponent)


func pow_int(n: int) -> BigNumber:
	if n == 0:
		return BigNumber.one()
	if is_zero():
		return BigNumber.zero()
	if n < 0:
		var pos_pow: BigNumber = pow_int(-n)
		return BigNumber.one().div(pos_pow)
	var result: BigNumber = BigNumber.one()
	var base_val: BigNumber = clone()
	var exp_n: int = n
	while exp_n > 0:
		if (exp_n & 1) == 1:
			result = result.mul(base_val)
		exp_n >>= 1
		if exp_n > 0:
			base_val = base_val.mul(base_val)
	return result


func to_float() -> float:
	if is_zero():
		return 0.0
	if exponent > 300:
		return 1e300
	if exponent < -300:
		return 0.0
	return mantissa * pow(10.0, float(exponent))


func log10_value() -> float:
	if is_zero():
		return -INF
	return float(exponent) + log(mantissa) / LOG10


func compare(o: BigNumber) -> int:
	if o == null:
		return 0 if is_zero() else 1
	if is_zero() and o.is_zero():
		return 0
	if is_zero():
		return -1
	if o.is_zero():
		return 1
	if exponent != o.exponent:
		return 1 if exponent > o.exponent else -1
	var diff: float = mantissa - o.mantissa
	if absf(diff) <= EPSILON:
		return 0
	return 1 if diff > 0.0 else -1


func eq(o: BigNumber) -> bool:
	return compare(o) == 0


func gt(o: BigNumber) -> bool:
	return compare(o) > 0


func gte(o: BigNumber) -> bool:
	return compare(o) >= 0


func lt(o: BigNumber) -> bool:
	return compare(o) < 0


func lte(o: BigNumber) -> bool:
	return compare(o) <= 0


func to_dict() -> Dictionary:
	return {
		"mantissa": mantissa,
		"exponent": exponent,
	}


static func get_suffix(tier: int) -> String:
	if tier <= 0:
		return ""
	var n: int = tier
	var chars: PackedStringArray = PackedStringArray()
	while n > 0:
		n -= 1
		var rem: int = n % 26
		chars.append(ALPHABET[rem])
		n = int(floor(float(n) / 26.0))
	chars.reverse()
	return "".join(chars)


func to_short_string() -> String:
	if is_zero():
		return "0"
	if exponent < 0:
		var small_v: float = to_float()
		if small_v < 0.05:
			return "0"
		return "%.1f" % small_v
	if exponent < 3:
		var raw_val: float = mantissa * pow(10.0, float(exponent))
		if raw_val >= 999.5:
			return "1.00a"
		return str(roundi(raw_val))

	var tier: int = int(floor(float(exponent) / 3.0))
	var rem_exp: int = exponent - tier * 3
	var scaled: float = mantissa * pow(10.0, float(rem_exp))

	if scaled >= 999.5:
		tier += 1
		scaled = 1.0
	var suffix: String = BigNumber.get_suffix(tier)
	if scaled < 9.995:
		return "%.2f%s" % [scaled, suffix]
	if scaled < 99.95:
		return "%.1f%s" % [scaled, suffix]
	return "%d%s" % [roundi(scaled), suffix]


func _to_string() -> String:
	return to_short_string()

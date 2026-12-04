class_name NumberFmt
extends RefCounted

## Formats large incremental-game numbers concisely (e.g. 1.23K, 4.56M, 7.89B).

const SUFFIXES: PackedStringArray = [
	"", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc"
]

static func fmt(value: float) -> String:
	if value < 0.0:
		return "-" + fmt(-value)
	if value < 1000.0:
		return str(int(floor(value)))
	var idx: int = 0
	var v: float = value
	while v >= 1000.0 and idx < SUFFIXES.size() - 1:
		v /= 1000.0
		idx += 1
	if v >= 100.0:
		return "%.1f%s" % [v, SUFFIXES[idx]]
	elif v >= 10.0:
		return "%.2f%s" % [v, SUFFIXES[idx]]
	else:
		return "%.2f%s" % [v, SUFFIXES[idx]]

extends RefCounted
## Half widths of the resin header, steel banks and interlocking fingers.
const WIDTH := Vector3(0.220,0.181,0.098)
const SEARCH := 0.42 # header plus the longest loaded half-footprint
const RELIEF := Vector3(0.0015,0.0060,-0.0025)

static func height(station: float, half_patch: float) -> float:
	# Average support under the tread. The steel banks stand proud of the
	# resin and the interleaved tips carry slightly less rubber in the gap.
	var right := (Vector3.ONE*(station+half_patch)).min(WIDTH)
	var left := (Vector3.ONE*(station-half_patch)).max(-WIDTH)
	var overlap := (right-left).max(Vector3.ZERO)
	return RELIEF.dot(overlap)/(2.0*half_patch)

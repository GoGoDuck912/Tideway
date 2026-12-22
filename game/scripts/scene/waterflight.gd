extends RefCounted
## World-space survey of open water and wakes. Each cut is a moving camera
## over the live game. Angles, lens and water time are independent of frame rate.
const SHOTS = [
	# cut seconds, water seconds, then start and end (east, south, height, yaw,
	# depression in degrees, vertical field of view, optional roll)
	[0., 15., [1438., 119., 454., -1.365, 15.97, 28.9, -.009], [1320., -52., 418., -1.492, 15.26, 27.7, -.007]],
	[7., 4.8, [727., -195., 269., -1.356, 28.92, 35.75], [546., -296., 185., -1.198, 31.2, 36.5]],
	[13., 8., [5420., -3570., 279., -2.29, 31., 55.], [5540., -3810., 211., -2.392, 28., 53.]],
	[20., 287., [5143., -2464., 930., .012, 88.1, 60.], [5458., -2217., 738., -.027, 88.4, 60.]],
	[26., 11., [1954., -596., 469., 1.813, 55., 57.], [2014., -439., 345., 1.752, 52., 61.]],
	[32., 48., [6122., -5240., 99., .226, 17.5, 48.], [6164., -5490., 43., .307, 13.91, 46.]],
	[39., 34., [-823., -569., 96., 1.408, 12.7, 52.], [-917., -432., 39., 1.480, 9.12, 51.]],
	[46., 13.6, [188., -354., 108., -2.759, 15.5, 40.], [146., -262., 43., -2.644, 4.04, 37.9]]
]
const LENGTH = 53.


static func index(t: float) -> int:
	var j = 0
	while j + 1 < SHOTS.size() and t >= SHOTS[j + 1][0]:
		j += 1
	return j


static func cut(t: float, step: int) -> float:
	return SHOTS[clampi(index(t) + step, 0, SHOTS.size() - 1)][0]


static func pose(t: float) -> PackedFloat64Array:
	var j = index(t)
	var shot = SHOTS[j]
	var end_time = SHOTS[j + 1][0] if j + 1 < SHOTS.size() else LENGTH
	var u = clampf((t - shot[0]) / (end_time - shot[0]), 0., 1.)
	var a = shot[2]
	var b = shot[3]
	var p = PackedFloat64Array()
	for k in a.size():
		p.append(lerpf(a[k], b[k], u))
	if a.size() < 7:
		p.append(.0)
	p.append(shot[1] + t - shot[0])
	return p

extends RefCounted
## Day-ride calibration. Deliberately independent of race times and
## authored cinema. Values in metres and seconds.
const HERMITE = [
	[1.38888889, -0.0000061083, 0.0002041624, 0.1277714286],
	[11.11111111, 0.0018518436, -0.0031262000, 0.1291789722],
	[13.88888889, 0.0034634840, -0.0023703393, 0.1347840000],
	[16.66666667, -0.0042627496, 0.0207646014, 0.1549241379],
	[19.44444444, 0.0078271941, -0.0091034439, 0.1797120000],
	[22.22222222, 0.0028344532, 0.0215208486, 0.2148196721],
	[25.00000000, 0.0177290887, 0.0129095306, 0.2964705882],
	[27.77777778, -0.0184567560, 0.1811103554, 0.4691289199]
]


static func drive(v: float) -> float:
	var band = clampi(int(v * .36) - 3, 0, 7)
	var q = HERMITE[band]
	var u = maxf(.0, v - q[0])
	return 1. / maxf(.0309, (q[1] * u + q[2]) * u + q[3])


static func coasting(v: float) -> float:
	return 1.57898042 + 0.008261109 * v * v


static func bucket(v: float) -> float:
	return 1.76797980 + 0.021913992 * v * v

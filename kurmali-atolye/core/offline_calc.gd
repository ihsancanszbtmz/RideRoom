class_name OfflineCalc
extends RefCounted
## Oyuncu yokken kazanılan coin. Saat geri alınırsa (negatif süre) kazanç 0;
## süre tavanla sınırlı olduğundan saat ileri alma hilesinin etkisi de sınırlıdır.


static func compute(last_unix: float, now_unix: float, income_per_sec: float,
		cap_seconds: float, efficiency: float) -> Dictionary:
	if last_unix <= 0.0 or income_per_sec <= 0.0:
		return {"seconds": 0.0, "coins": 0.0, "capped": false}
	var elapsed := now_unix - last_unix
	if elapsed <= 0.0:
		return {"seconds": 0.0, "coins": 0.0, "capped": false}
	var secs := minf(elapsed, cap_seconds)
	return {
		"seconds": secs,
		"coins": income_per_sec * secs * efficiency,
		"capped": elapsed >= cap_seconds,
	}

extends Node
## Lifetime player statistics tracker for achievements, quests, and analytics.

var stats: Dictionary = {}


func increment(stat_key: String, delta: float = 1.0) -> void:
	if stat_key.is_empty():
		return
	var current: float = float(stats.get(stat_key, 0.0))
	stats[stat_key] = current + delta


func set_max(stat_key: String, value: float) -> void:
	if stat_key.is_empty():
		return
	var current: float = float(stats.get(stat_key, -INF))
	if value > current:
		stats[stat_key] = value


func get_stat(stat_key: String) -> float:
	return float(stats.get(stat_key, 0.0))


func reset() -> void:
	stats.clear()


func serialize() -> Dictionary:
	return stats.duplicate(true)


func deserialize(d: Dictionary) -> void:
	stats.clear()
	if d.is_empty():
		return
	for k in d.keys():
		stats[str(k)] = float(d[k])

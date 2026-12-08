extends Node
## Unified reward processor for events, gacha, minigames, photos, and offline gifts.

const CURRENCY_LABELS: Dictionary = {
	"star_candy": "星星糖",
	"sweetness": "甜蜜点",
	"decor_points": "装饰币",
	"sugar_crystal": "糖晶",
	"gacha_ticket": "盲盒券",
	"divination_ticket": "占卜券",
	"arcade_ticket": "街机币",
	"macaron": "星星马卡龙",
}


func grant(rewards: Array, source: String = "") -> Array:
	var granted: Array = []
	for item_v in rewards:
		if not (item_v is Dictionary):
			continue
		var item: Dictionary = item_v as Dictionary
		var rtype: String = str(item.get("type", ""))
		var rid: String = str(item.get("id", ""))
		var amount_v: Variant = item.get("amount", 0)
		if rtype.is_empty():
			continue

		match rtype:
			"gold":
				var gold_bn: BigNumber = _to_big_number(amount_v)
				if not gold_bn.is_zero():
					EconomyManager.add_gold(gold_bn)
					granted.append({
						"type": "gold",
						"id": "gold",
						"amount": gold_bn.to_dict(),
						"display": gold_bn.to_short_string(),
						"label": "+%s 金币" % gold_bn.to_short_string(),
					})

			"gold_hours":
				var hours: float = maxf(0.01, float(amount_v))
				var cps: BigNumber = EconomyManager.get_total_cps()
				if cps.is_zero():
					cps = BigNumber.from_float(5.0)
				var earned: BigNumber = cps.mul_float(hours * 3600.0)
				EconomyManager.add_gold(earned)
				granted.append({
					"type": "gold",
					"id": "gold",
					"hours": hours,
					"amount": earned.to_dict(),
					"display": earned.to_short_string(),
					"label": "+%s 金币" % earned.to_short_string(),
				})

			"star_candy", "sweetness", "decor_points", "sugar_crystal", "gacha_ticket", "divination_ticket", "arcade_ticket", "macaron":
				var qty_f: float = float(amount_v)
				if (source.begins_with("minigame") or source.begins_with("arcade")) and (rtype == "star_candy" or rtype == "decor_points"):
					qty_f *= (1.0 + _get_minigame_skill_bonus())
				var qty: int = maxi(1, int(round(qty_f)))
				EconomyManager.add_currency(rtype, qty)
				var cn_name: String = str(CURRENCY_LABELS.get(rtype, rtype))
				granted.append({
					"type": rtype,
					"id": rtype,
					"amount": qty,
					"display": str(qty),
					"label": "+%d %s" % [qty, cn_name],
				})

			"ingredient":
				var ing_qty: int = maxi(1, int(round(float(amount_v))))
				var ing_id: String = rid if not rid.is_empty() else "sugar"
				EconomyManager.add_ingredient(ing_id, ing_qty)
				granted.append({
					"type": "ingredient",
					"id": ing_id,
					"amount": ing_qty,
					"display": str(ing_qty),
					"label": "+%d 原料(%s)" % [ing_qty, ing_id],
				})

			"collectible":
				var col_qty: int = maxi(1, int(round(float(amount_v))))
				if not rid.is_empty():
					var res: Dictionary = GameManager.grant_collectible(rid, col_qty)
					var cdef: Dictionary = DataRegistry.get_collectible_def(rid)
					var cname: String = str(cdef.get("name", rid))
					var is_dup: bool = bool(res.get("is_duplicate", false))
					var lbl: String = ("%s 碎片+%d (Lv.%d)" % [cname, col_qty, int(res.get("level", 1))]) if is_dup else ("新珍藏：%s" % cname)
					granted.append({
						"type": "collectible",
						"id": rid,
						"amount": col_qty,
						"is_duplicate": is_dup,
						"level": int(res.get("level", 1)),
						"shards": int(res.get("shards", 0)),
						"label": lbl,
					})

			"furniture":
				var furn_qty: int = maxi(1, int(round(float(amount_v))))
				if not rid.is_empty():
					GameManager.owned_furniture[rid] = int(GameManager.owned_furniture.get(rid, 0)) + furn_qty
					var fdef: Dictionary = DataRegistry.get_furniture_def(rid)
					var fname: String = str(fdef.get("name", rid))
					granted.append({
						"type": "furniture",
						"id": rid,
						"amount": furn_qty,
						"label": "获得家具：%s x%d" % [fname, furn_qty],
					})

			"sweetness_buff":
				var mult: float = maxf(1.2, float(item.get("mult", amount_v if float(amount_v) > 1.0 else 2.0)))
				var dur: float = maxf(15.0, float(item.get("duration", 120.0)))
				EconomyManager.activate_buff(mult, dur)
				granted.append({
					"type": "sweetness_buff",
					"id": "sweetness_buff",
					"mult": mult,
					"duration": dur,
					"label": "甜蜜狂欢 x%.1f (%ds)" % [mult, int(dur)],
				})

			_:
				push_warning("RewardPipeline: unknown reward type '%s'" % rtype)

	if not granted.is_empty():
		SignalBus.reward_granted.emit(granted, source)
	return granted


func _to_big_number(v: Variant) -> BigNumber:
	if v is BigNumber:
		return (v as BigNumber).clone()
	if v is Dictionary:
		return BigNumber.from_dict(v as Dictionary)
	return BigNumber.from_float(float(v))


func _get_minigame_skill_bonus() -> float:
	var bonus: float = 0.0
	for b_uid in GameManager.bunnies.keys():
		var b_v: Variant = GameManager.bunnies[b_uid]
		if b_v is Dictionary:
			var sk_v: Variant = (b_v as Dictionary).get("secondary_skills", [])
			if sk_v is Array:
				for sk in sk_v:
					if sk is Dictionary and str((sk as Dictionary).get("id", "")) == "minigame_bonus":
						bonus += float((sk as Dictionary).get("bonus_value", 0.25))
	return bonus

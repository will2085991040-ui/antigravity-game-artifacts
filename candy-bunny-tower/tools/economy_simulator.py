"""
Candy Bunny Tower (兔兔们的糖果屋) — 30-Day Economy Simulator & Data Calibrator
Stdlib-only Python script implementing the exact ARCHITECTURE_CONTRACT.md formulas:
  TotalOutput = Base * (1 + sum(station_bonuses)) * bunny_mult * costume_mult
                * collection_mult * sweetness_mult * event_mult
  Cost(lv)    = BaseCost * (growth_rate ** lv)
  Offline     = min(offline_sec, cap) * cps * rate_factor

Usage:
  python tools/economy_simulator.py            # Run 30-day simulation using data/economy.json & data/stations.json
  python tools/economy_simulator.py --write    # Generate/update data/economy.json, data/stations.json, data/candies_mapping.json and verify
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from dataclasses import dataclass, field
from pathlib import Path
from typing import Dict, List, Tuple


# ---------------------------------------------------------------------------
# BigNumber (1:1 mirror of res://scripts/systems/big_number.gd)
# ---------------------------------------------------------------------------

def generate_suffixes() -> List[str]:
    """Generate Cats & Soup alphabet suffixes: '', 'a'..'z', 'aa'..'gz' (up to 10^624)."""
    suffixes = [""]
    letters = "abcdefghijklmnopqrstuvwxyz"
    for ch in letters:
        suffixes.append(ch)
    for first in letters[:7]:  # aa..gz -> 182 two-letter tiers
        for second in letters:
            suffixes.append(first + second)
    return suffixes


SUFFIXES = generate_suffixes()


class BigNumber:
    __slots__ = ("mantissa", "exponent")

    def __init__(self, mantissa: float = 0.0, exponent: int = 0) -> None:
        self.mantissa = float(mantissa)
        self.exponent = int(exponent)
        self._normalize()

    def _normalize(self) -> None:
        if self.mantissa == 0.0 or math.isnan(self.mantissa):
            self.mantissa = 0.0
            self.exponent = 0
            return
        sign = -1.0 if self.mantissa < 0.0 else 1.0
        val = abs(self.mantissa)
        if val >= 10.0 or val < 1.0:
            shift = int(math.floor(math.log10(val)))
            val /= 10.0 ** shift
            self.exponent += shift
            # Guard floating-point rounding edge cases
            if val >= 10.0:
                val /= 10.0
                self.exponent += 1
            elif val < 1.0:
                val *= 10.0
                self.exponent -= 1
        self.mantissa = sign * val

    @classmethod
    def zero(cls) -> "BigNumber":
        return cls(0.0, 0)

    @classmethod
    def from_float(cls, v: float) -> "BigNumber":
        if v == 0.0:
            return cls(0.0, 0)
        return cls(v, 0)

    @classmethod
    def from_parts(cls, m: float, e: int) -> "BigNumber":
        return cls(m, e)

    @classmethod
    def from_log10(cls, log10_val: float) -> "BigNumber":
        if log10_val < -300.0:
            return cls.zero()
        exp = int(math.floor(log10_val))
        mant = 10.0 ** (log10_val - exp)
        return cls(mant, exp)

    def copy(self) -> "BigNumber":
        return BigNumber(self.mantissa, self.exponent)

    def is_zero(self) -> bool:
        return self.mantissa == 0.0

    def log10_approx(self) -> float:
        if self.mantissa <= 0.0:
            return -999999.0
        return self.exponent + math.log10(self.mantissa)

    def add(self, other: "BigNumber") -> "BigNumber":
        if self.mantissa == 0.0:
            return other.copy()
        if other.mantissa == 0.0:
            return self.copy()
        diff = self.exponent - other.exponent
        if diff > 15:
            return self.copy()
        if diff < -15:
            return other.copy()
        if diff >= 0:
            return BigNumber(self.mantissa + other.mantissa * (10.0 ** (-diff)), self.exponent)
        return BigNumber(other.mantissa + self.mantissa * (10.0 ** diff), other.exponent)

    def sub(self, other: "BigNumber") -> "BigNumber":
        return self.add(BigNumber(-other.mantissa, other.exponent))

    def mul(self, other: "BigNumber") -> "BigNumber":
        if self.mantissa == 0.0 or other.mantissa == 0.0:
            return BigNumber.zero()
        return BigNumber(self.mantissa * other.mantissa, self.exponent + other.exponent)

    def mul_float(self, k: float) -> "BigNumber":
        if self.mantissa == 0.0 or k == 0.0:
            return BigNumber.zero()
        return BigNumber(self.mantissa * k, self.exponent)

    def div_float(self, k: float) -> "BigNumber":
        if self.mantissa == 0.0:
            return BigNumber.zero()
        return BigNumber(self.mantissa / k, self.exponent)

    def div_big(self, other: "BigNumber") -> float:
        if self.mantissa == 0.0 or other.mantissa == 0.0:
            return 0.0
        diff = self.exponent - other.exponent
        if diff > 300:
            return float("inf")
        if diff < -300:
            return 0.0
        return (self.mantissa / other.mantissa) * (10.0 ** diff)

    def pow_float(self, factor: float, power: int) -> "BigNumber":
        """Return self * (factor ** power) safely without float overflow."""
        if self.mantissa == 0.0:
            return BigNumber.zero()
        if power == 0 or factor == 1.0:
            return self.copy()
        log10_total = self.log10_approx() + power * math.log10(factor)
        return BigNumber.from_log10(log10_total)

    def gte(self, other: "BigNumber") -> bool:
        if self.mantissa == 0.0 and other.mantissa == 0.0:
            return True
        if self.mantissa <= 0.0 < other.mantissa:
            return False
        if self.mantissa > 0.0 >= other.mantissa:
            return True
        if self.exponent != other.exponent:
            return self.exponent > other.exponent
        return self.mantissa >= other.mantissa - 1e-12

    def gt(self, other: "BigNumber") -> bool:
        if self.mantissa <= 0.0 and other.mantissa >= 0.0:
            return False
        if self.mantissa > 0.0 >= other.mantissa:
            return True
        if self.exponent != other.exponent:
            return self.exponent > other.exponent
        return self.mantissa > other.mantissa + 1e-12

    def to_short_string(self, suffixes: List[str] | None = None) -> str:
        suf = suffixes if suffixes is not None else SUFFIXES
        if self.mantissa == 0.0:
            return "0"
        if self.exponent < 3:
            val = self.mantissa * (10.0 ** self.exponent)
            if val < 10.0:
                return f"{val:.1f}"
            return f"{int(round(val))}"
        tier = self.exponent // 3
        rem = self.exponent % 3
        val = self.mantissa * (10.0 ** rem)
        suffix = suf[tier] if tier < len(suf) else f"e{tier * 3}"
        if val >= 100.0:
            return f"{val:.0f}{suffix}"
        if val >= 10.0:
            return f"{val:.1f}{suffix}"
        return f"{val:.2f}{suffix}"

    def __repr__(self) -> str:
        return f"BigNumber({self.mantissa:.3f}e{self.exponent} / {self.to_short_string()})"


# ---------------------------------------------------------------------------
# Canonical 1:1 Cats & Soup -> Candy Bunny Tower Blueprint
# ---------------------------------------------------------------------------

FLOORS_SPEC = [
    (1, "奶油薄荷糖果厅", "cream_mint_lobby", "#FFF5E4", "#DCECE5", "#D6A577", 4),
    (2, "焦糖烘焙工坊", "caramel_bakery", "#FBF0DC", "#F2DFC4", "#C89362", 4),
    (3, "草莓奶霜果园", "berry_orchard", "#FFF0F4", "#FADCE5", "#D69F86", 4),
    (4, "抹茶森系茶室", "matcha_tea_loft", "#F3F8EE", "#DCEAD3", "#B99268", 4),
    (5, "黑糖燕麦糖坊", "oat_brown_sugar", "#F9F1E6", "#EBDAC5", "#B58152", 4),
    (6, "热带暖阳温室", "tropical_sunroom", "#FFF8E1", "#FCEBB8", "#D9A46B", 4),
    (7, "海盐芝士甜品台", "seasalt_cheese_bar", "#EFF7FA", "#D8ECF3", "#C9A17C", 4),
    (8, "玫瑰芋泥花园", "rose_taro_garden", "#F8F0FA", "#E8DAF2", "#C4957E", 4),
    (9, "樱桂和风糖阁", "sakura_osmanthus_pavilion", "#FFF3F0", "#FBE0DA", "#C78D69", 4),
    (10, "柑橘星光阁楼", "citrus_starlight_attic", "#FFF7E8", "#FDE5BC", "#CA935C", 3),
    (11, "薰衣草仲夏梦境", "lavender_summer_dream", "#F4F0FC", "#E3D9F7", "#B88C74", 3),
    (12, "星空红宝石顶阁", "starry_ruby_observatory", "#F0EEF9", "#DDD6F3", "#9F745C", 3),
    (13, "摩卡烘豆咖啡阁", "mocha_roastery_loft", "#F6EDE2", "#E5D3BE", "#A97856", 4),
    (14, "仲夏热带果香廊", "summer_orchard_veranda", "#FFF5E8", "#FCDFC2", "#CC8E5E", 4),
    (15, "可可坚果栗子屋", "cocoa_praline_cellar", "#F5ECE4", "#E4D2C1", "#9E6E4B", 4),
    (16, "紫罗兰雪梨花房", "violet_pear_conservatory", "#F6F0FA", "#E5D7F4", "#B58A7A", 4),
    (17, "英伦伯爵下午茶厅", "earl_grey_tea_salon", "#EEF6F2", "#D6E9E0", "#B68B66", 4),
    (18, "云端星糖梦幻穹顶", "celestial_sugar_dome", "#F2F0FC", "#DCE3FA", "#9A7484", 4),
]

MASTER_STATIONS_SPEC = [
    # (id, name, master_line, unlock_order, floor_index, origin, color_hex, icon_key, base_candy_id, base_candy_name, base_candy_color, cycle_sec)
    ("master_hard_candy", "熬糖锅", "hard_candy", 1, 1, "Soup (煮汤)", "#FFE28A", "station_hard_candy",
     "candy_base_hard_candy", "原味冰糖", "#FFF1C9", 4.0),
    ("master_gummy", "果冻模具", "gummy", 4, 1, "Juice (榨汁)", "#A8E6CF", "station_gummy",
     "candy_base_gummy", "原味水滴冻", "#CFF5E7", 4.5),
    ("master_chocolate", "巧克力炉", "chocolate", 8, 2, "Stir-Fry (翻炒)", "#B88456", "station_chocolate",
     "candy_base_chocolate", "原味生巧", "#8C5A3C", 5.0),
]

# 63 Ingredient stations in exact 1:1 Cats & Soup parity (3 Cook + 63 Material = 66)
# (ing_index, id, name, unlock_order, floor_index, origin, color_hex, icon_key,
#  hard_candy_name, hard_color, gummy_name, gummy_color, choco_name, choco_color)
INGREDIENT_STATIONS_SPEC = [
    (1, "ing_apple", "苹果站", 2, 1, "Carrot (胡萝卜)", "#F78CA2", "station_apple",
     "焦糖苹果棒棒糖", "#F9A1B1", "苹果脆心软糖", "#FBD0D6", "苹果肉桂夹心巧", "#B86B5E"),
    (2, "ing_strawberry", "草莓站", 3, 1, "Cabbage (卷心菜)", "#F9B8CE", "station_strawberry",
     "草莓牛奶硬糖", "#F9B8CE", "草莓爆浆果冻", "#F48FB1", "草莓白巧松露", "#E6A8B8"),
    (3, "ing_honey", "蜂蜜站", 5, 2, "Corn (玉米)", "#FFD97D", "station_honey",
     "琥珀蜂蜜润喉糖", "#FFDA79", "蜂蜜柠檬QQ冻", "#FFEAA7", "蜂蜜蜂巢脆巧", "#C9964C"),
    (4, "ing_caramel", "焦糖站", 6, 2, "Acorn (橡子)", "#D6A577", "station_caramel",
     "海盐太妃硬糖", "#DDA874", "焦糖布丁软糖", "#E9C496", "焦糖流心生巧", "#9E6B43"),
    (5, "ing_mint", "薄荷站", 7, 2, "Broccoli (西兰花)", "#B4E4D1", "station_mint",
     "清凉薄荷水晶糖", "#B8EBD6", "薄荷苏打水滴冻", "#CEF3E4", "薄荷黑巧薄片", "#6B8F80"),
    (6, "ing_lemon", "柠檬站", 9, 3, "Lemon (柠檬)", "#FFF08A", "station_lemon",
     "酸甜柠檬维C糖", "#FFF099", "蜂蜜柠檬软糖", "#FFF6BA", "柠檬白巧贝壳", "#E8D98A"),
    (7, "ing_cherry", "樱桃站", 10, 3, "Honey (蜂蜜)", "#EB7A92", "station_cherry",
     "樱桃红宝石棒棒糖", "#EC7D95", "樱桃酒心果冻", "#F3A3B5", "黑森林樱桃松露", "#8A4652"),
    (8, "ing_vanilla_cream", "香草奶油站", 11, 3, "Wheat (小麦)", "#FFF3D6", "station_vanilla_cream",
     "香草牛奶太妃糖", "#FFF4DA", "香草奶冻布丁", "#FFF8E8", "香草白巧方块", "#EBDDC0"),
    (9, "ing_peach", "蜜桃站", 12, 3, "Radish (白萝卜)", "#FFC1AE", "station_peach",
     "白桃乌龙水果糖", "#FFC5B4", "水蜜桃汁QQ冻", "#FFD8CC", "蜜桃粉巧夹心", "#DC9B8C"),
    (10, "ing_blueberry", "蓝莓站", 13, 4, "Pumpkin (南瓜)", "#9EB4E8", "station_blueberry",
     "蓝莓酸奶硬糖", "#A9BCEB", "蓝莓爆珠软糖", "#C1CFF2", "蓝莓黑巧豆", "#6D7AA6"),
    (11, "ing_matcha", "抹茶站", 14, 4, "Mushrooms (蘑菇)", "#A7D397", "station_matcha",
     "宇治抹茶牛奶糖", "#B0D9A1", "抹茶红豆水信玄冻", "#C8E6BC", "宇治抹茶生巧", "#759B69"),
    (12, "ing_hazelnut", "榛果站", 15, 4, "Celery (芹菜)", "#C99A6B", "station_hazelnut",
     "焦糖榛果脆糖", "#D1A579", "榛果奶香软糖", "#E2C19E", "费列罗榛果松露", "#8B5E3C"),
    (13, "ing_grape", "葡萄站", 16, 4, "Lotus Root (莲藕)", "#C5A3E8", "station_grape",
     "巨峰葡萄果汁糖", "#CCAEEB", "剥皮葡萄QQ糖", "#DEC8F5", "葡萄干黑巧块", "#7F609E"),
    (14, "ing_lychee", "荔枝站", 17, 5, "Grapes (葡萄)", "#FBE0E6", "station_lychee",
     "冰爽荔枝水晶糖", "#FCE4E9", "荔枝玫瑰冻冻", "#F8C8D4", "荔枝白巧珍珠", "#E6CFD5"),
    (15, "ing_brown_sugar", "甘蔗黑糖站", 18, 5, "Sugarcane (甘蔗)", "#A97654", "station_brown_sugar",
     "古法黑糖姜暖糖", "#B58360", "黑糖珍珠QQ冻", "#C99C7C", "黑糖厚乳巧克力", "#784F36"),
    (16, "ing_raspberry", "树莓站", 19, 5, "Strawberry (草莓)", "#E8789E", "station_raspberry",
     "覆盆子酸甜硬糖", "#EC82A6", "树莓果酱夹心冻", "#F4A4C0", "树莓粉红宝石巧", "#BA5B7C"),
    (17, "ing_oat_milk", "燕麦奶站", 20, 5, "Oats (燕麦)", "#EADBC8", "station_oat_milk",
     "烤燕麦牛奶硬糖", "#EFE2D1", "燕麦拿铁奶冻", "#F6EDE0", "燕麦脆脆牛奶巧", "#BFA488"),
    (18, "ing_cinnamon", "肉桂站", 21, 6, "Garlic (大蒜)", "#C88762", "station_cinnamon",
     "肉桂苹果暖心糖", "#D19471", "肉桂蜂蜜软糖", "#E3B091", "肉桂香料黑巧", "#8A563C"),
    (19, "ing_pineapple", "凤梨站", 22, 6, "Pineapple (菠萝)", "#FFE066", "station_pineapple",
     "金钻凤梨水果糖", "#FFE57A", "凤梨百香果冻", "#FFF0A6", "凤梨椰香白巧", "#E6CA67"),
    (20, "ing_mango", "芒果站", 23, 6, "Papaya (木瓜)", "#FFC45E", "station_mango",
     "芒果冰沙硬糖", "#FFCB70", "爆汁芒果布丁冻", "#FFDD99", "芒果百香果夹心巧", "#D99A44"),
    (21, "ing_black_sesame", "黑芝麻站", 24, 6, "Sesame (芝麻)", "#8E8A94", "station_black_sesame",
     "炒香黑芝麻酥糖", "#9E9AA4", "黑芝麻流心麻薯冻", "#B8B4BE", "黑芝麻厚切生巧", "#5B5661"),
    (22, "ing_seasalt_cheese", "海盐芝士站", 25, 7, "Cheese (芝士)", "#BCE0F0", "station_seasalt_cheese",
     "海盐芝士奶盖糖", "#C8E6F4", "芝士布蕾软糖", "#FFF0BA", "海盐芝士白巧块", "#A9C8D9"),
    (23, "ing_green_apple", "青苹果站", 26, 7, "Apples (苹果)", "#B7E48C", "station_green_apple",
     "青苹果酸爽气泡糖", "#C2EA9B", "青苹果脆脆软糖", "#D6F2B8", "青苹果抹茶白巧", "#8DB86A"),
    (24, "ing_red_bean_mochi", "红豆麻薯站", 27, 7, "Red Beans (红豆)", "#C97C86", "station_red_bean_mochi",
     "红豆抹茶牛奶糖", "#D48B95", "红豆雪媚娘软冻", "#E8B7BD", "红豆糯米夹心巧", "#8F5059"),
    (25, "ing_mangosteen", "山竹站", 28, 7, "Mangosteen (山竹)", "#C299D6", "station_mangosteen",
     "蜜甜山竹冰晶糖", "#EEDCF7", "山竹果肉水滴冻", "#F7EEFC", "山竹丝滑白巧", "#9F76B5"),
    (26, "ing_pistachio", "开心果站", 29, 8, "Asparagus (芦笋)", "#B5D99C", "station_pistachio",
     "盐焗开心果牛轧糖", "#C2E0AC", "开心果奶冻软糖", "#D5EBBE", "迪拜开心果脆巧", "#84A86C"),
    (27, "ing_taro_purple_yam", "紫薯芋泥站", 30, 8, "Potatoes (土豆)", "#CDB4E8", "station_taro_purple_yam",
     "香芋牛奶硬糖", "#D6C0ED", "芋泥波波QQ冻", "#E5D6F5", "紫薯芋泥松露巧", "#977AB5"),
    (28, "ing_coconut", "椰子站", 31, 8, "Avocado (牛油果)", "#F5EFE6", "station_coconut",
     "海南烤椰子酥糖", "#F7F2EA", "椰奶冻冻方块", "#FCF9F4", "椰蓉脆心白巧", "#DFD4C3"),
    (29, "ing_rose_petal", "玫瑰花瓣站", 32, 8, "Onion (洋葱)", "#F4A4BA", "station_rose_petal",
     "玫瑰荔枝花瓣糖", "#F6B0C4", "玫瑰露水晶软冻", "#FACCD9", "玫瑰丝绒黑巧", "#A85E74"),
    (30, "ing_peanut_brittle", "花生酥站", 33, 9, "Peanut (花生)", "#E5BE8A", "station_peanut_brittle",
     "焦糖花生牛轧硬糖", "#EAC797", "花生酱夹心软糖", "#F2D8B3", "花生脆脆牛奶巧", "#B08452"),
    (31, "ing_sakura", "樱花站", 34, 9, "Tomatoes (番茄)", "#FFC8DC", "station_sakura",
     "樱花盐渍水晶糖", "#FFD1E2", "樱花水信玄果冻", "#FFE3EE", "樱花草莓粉巧", "#E39EB8"),
    (32, "ing_osmanthus", "桂花站", 35, 9, "Olives (橄榄)", "#FFE394", "station_osmanthus",
     "金桂蜜酿冰糖", "#FFE9A8", "桂花酒酿QQ冻", "#FFF2C9", "桂花龙井生巧", "#C9A55A"),
    (33, "ing_yuzu", "柚子站", 36, 9, "Beets (甜菜)", "#FFE680", "station_yuzu",
     "蜂蜜柚子清润糖", "#FFEC99", "黄金柚子果粒冻", "#FFF4BD", "柚子柑橘黑巧", "#B89A48"),
    (34, "ing_orange", "香橙站", 37, 10, "Oranges (橙子)", "#FFB36B", "station_orange",
     "血橙维C水果糖", "#FFBD7D", "鲜橙果肉软糖", "#FFD4A6", "糖渍橙皮黑巧", "#B5733C"),
    (35, "ing_almond", "杏仁巴旦木站", 38, 10, "Sunflower Seeds (葵花籽)", "#DFBA92", "station_almond",
     "琥珀焦糖巴旦木糖", "#E5C4A0", "杏仁豆腐软冻", "#F4E5D2", "整颗巴旦木脆巧", "#9E7752"),
    (36, "ing_starfruit", "杨桃星星站", 39, 10, "Starfruit (杨桃)", "#F7E57C", "station_starfruit",
     "杨桃星形水晶糖", "#FAEC96", "星星杨桃果冻", "#FCF3BA", "星光杨桃白巧", "#D9C662"),
    (37, "ing_rum_raisin", "朗姆葡萄站", 40, 11, "Bamboo Shoot (竹笋)", "#B585B0", "station_rum_raisin",
     "朗姆焦糖太妃糖", "#C497BF", "朗姆酒心葡萄冻", "#D9B7D5", "朗姆葡萄干生巧", "#7A4F75"),
    (38, "ing_lavender", "薰衣草站", 41, 11, "Basil (罗勒)", "#C7B5EE", "station_lavender",
     "普罗旺斯薰衣草糖", "#D1C2F2", "薰衣草蓝莓星空冻", "#E2D8F8", "薰衣草伯爵黑巧", "#8570B3"),
    (39, "ing_watermelon", "西瓜站", 42, 11, "Watermelon (西瓜)", "#FA8B99", "station_watermelon",
     "冰镇西瓜气泡硬糖", "#FC9CA8", "西瓜双层QQ糖", "#BFE8B7", "西瓜薄荷跳跳巧", "#C2606E"),
    (40, "ing_mulberry", "桑葚紫莓站", 43, 12, "Eggplant (茄子)", "#9F78BA", "station_mulberry",
     "紫莓桑葚果味硬糖", "#AF8BC7", "桑葚爆浆果冻", "#C8ACDB", "桑葚红酒黑巧", "#66467D"),
    (41, "ing_popping_cola", "跳跳可乐站", 44, 12, "Tabasco Peppers (塔巴斯科辣椒)", "#C47D63", "station_popping_cola",
     "复古跳跳可乐硬糖", "#D18D74", "可乐瓶气泡QQ糖", "#E0AA94", "跳跳糖可乐黑巧", "#7D4735"),
    (42, "ing_pomegranate", "红石榴宝石站", 45, 12, "Pomegranate (石榴)", "#E56B85", "station_pomegranate",
     "红石榴星钻水晶糖", "#EC7C94", "石榴籽爆珠冻冻", "#F4A3B5", "红宝石石榴松露巧", "#963E52"),
    (43, "ing_sweet_potato", "烤蜜薯糖站", 46, 13, "Sweet Potato (红薯)", "#E6A972", "station_sweet_potato",
     "焦糖烤蜜薯硬糖", "#EBB683", "蜜薯流心麻薯冻", "#F5CFA6", "焦香蜜薯松露巧", "#A66A3E"),
    (44, "ing_gingerbread", "姜饼蜂蜜站", 47, 13, "Ginseng (人参)", "#D19564", "station_gingerbread",
     "暖冬姜饼蜂蜜糖", "#DAA477", "姜汁红糖QQ冻", "#E8BC96", "肉桂姜饼脆心巧", "#8F5A38"),
    (45, "ing_espresso_mocha", "手冲摩卡站", 48, 13, "Coffee Beans (咖啡豆)", "#9E745B", "station_espresso_mocha",
     "丝滑摩卡咖啡糖", "#AE846B", "浓缩拿铁咖啡冻", "#C7A48F", "特浓摩卡可可生巧", "#5E3E2E"),
    (46, "ing_buckwheat_tea", "焦香荞麦茶站", 49, 13, "Buckwheat (荞麦)", "#DFC39B", "station_buckwheat_tea",
     "焙香荞麦麦芽糖", "#E6CEA9", "黄金荞麦茶奶冻", "#F2E0C2", "荞麦脆米牛奶巧", "#A8875E"),
    (47, "ing_fig", "蜜酿无花果站", 50, 14, "Fig (无花果)", "#D28FA8", "station_fig",
     "蜜酿无花果水晶糖", "#DB9EB5", "红心无花果软冻", "#EBBFD0", "无花果红酒黑巧", "#8B4E66"),
    (48, "ing_apricot", "金杏果酱站", 51, 14, "Peach / Apricot (油桃/杏)", "#FFB878", "station_apricot",
     "阳光金杏酸甜糖", "#FFC48D", "杏子果酱爆浆冻", "#FFD9B3", "蜜杏杏仁白巧块", "#D4884A"),
    (49, "ing_banana_split", "焦糖香蕉站", 52, 14, "Banana (香蕉)", "#FCE27C", "station_banana_split",
     "香蕉牛奶太妃糖", "#FDE892", "香蕉布丁QQ软糖", "#FFF1B8", "焦糖香蕉脆皮巧", "#C9A148"),
    (50, "ing_dragonfruit", "火龙果红心站", 53, 14, "Dragon Fruit (火龙果)", "#F07AA8", "station_dragonfruit",
     "红心火龙果冰晶糖", "#F48EB6", "火龙果椰奶冻冻", "#F9B8D1", "玫红火龙果粉巧", "#B84C78"),
    (51, "ing_walnut_praline", "核桃帕林糖站", 54, 15, "Walnut Crack (砸核桃)", "#C29166", "station_walnut_praline",
     "法式核桃帕林硬糖", "#CCA078", "琥珀核桃奶酪冻", "#E0BE9F", "焦糖核桃仁黑巧", "#7D5434"),
    (52, "ing_cucumber_lime", "青瓜青柠站", 55, 15, "Cucumber Peeling (削黄瓜)", "#A9E2B6", "station_cucumber_lime",
     "青瓜青柠冰爽糖", "#B8E8C3", "青柠苏打水滴冻", "#D2F2D9", "青柠薄荷白巧片", "#6FA37C"),
    (53, "ing_chestnut_montblanc", "栗子蒙布朗站", 56, 15, "Chickpeas (鹰嘴豆)", "#C5946B", "station_chestnut_montblanc",
     "糖炒板栗酥心糖", "#CFA37D", "蒙布朗栗蓉软冻", "#E3C1A3", "法式栗子奶油松露", "#825838"),
    (54, "ing_ruby_cocoa", "红宝石可可站", 57, 15, "Cacao (可可豆)", "#D4788E", "station_ruby_cocoa",
     "红宝石可可琉璃糖", "#DE8B9F", "莓果可可奶冻", "#EBB3C1", "厄瓜多尔红宝生巧", "#944256"),
    (55, "ing_snow_pear", "秋月雪梨站", 58, 16, "Pear (梨子)", "#F4E8A8", "station_snow_pear",
     "冰糖秋月雪梨糖", "#F7EEBC", "川贝雪梨水晶冻", "#FAF4D4", "雪梨桂花白巧块", "#CDBB70"),
    (56, "ing_madagascar_vanilla", "马达加斯加香草站", 59, 16, "Vanilla Bean (香草荚)", "#F8ECD2", "station_madagascar_vanilla",
     "海盐香草荚硬糖", "#FAF0DC", "波本香草籽奶冻", "#FDF7EA", "香草荚白巧松露", "#D6C198"),
    (57, "ing_violet_sugar", "星霜紫罗兰站", 60, 16, "Violet (紫罗兰)", "#C5A8EB", "station_violet_sugar",
     "法式糖渍紫罗兰", "#D0B8F0", "紫罗兰露水晶冻", "#E3D4F7", "紫罗兰蓝莓白巧", "#8A6BB8"),
    (58, "ing_musk_melon", "蜜汁哈密瓜站", 61, 17, "Melon (哈密瓜)", "#BBE6A3", "station_musk_melon",
     "静冈哈密瓜硬糖", "#C7EBB3", "蜜瓜爆汁果冻", "#DCF4CE", "哈密瓜奶霜白巧", "#85B36E"),
    (59, "ing_earl_grey", "伯爵红茶站", 62, 17, "Leek (大葱)", "#C99F78", "station_earl_grey",
     "佛手柑伯爵茶糖", "#D4AE8A", "伯爵奶茶波波冻", "#E6CBB0", "伯爵红茶丝绒巧", "#875D3B"),
    (60, "ing_cloud_berry", "云端极光莓站", 63, 17, "Sky Apple (天空苹果)", "#A9D8F5", "station_cloud_berry",
     "极光云莓玻璃糖", "#BBE1F8", "天空果冻星云块", "#D9EFFC", "云端蓝莓银河巧", "#6A9EC2"),
    (61, "ing_golden_kiwi", "黄金奇异果站", 64, 18, "Kiwi (猕猴桃)", "#D9E27B", "station_golden_kiwi",
     "黄金奇异果维C糖", "#E1E890", "奇异果籽爆珠冻", "#EEF2B8", "奇异果青柠白巧", "#9FA846"),
    (62, "ing_macadamia", "夏威夷果奶油站", 65, 18, "Classic Walnut (经典核桃)", "#F2DEC0", "station_macadamia",
     "海盐夏威夷果牛轧", "#F6E5CC", "夏威夷果奶霜冻", "#FAF0DF", "整颗夏威夷果巧", "#C2A178"),
    (63, "ing_starlight_honeydew", "星夜露水糖站", 66, 18, "Classic Cucumber (经典青瓜)", "#C2EBF0", "station_starlight_honeydew",
     "星穹露水水晶糖", "#D0F0F5", "流星蜜露星辰冻", "#E5F7FA", "星夜金箔皇家巧", "#78AEB8"),
]


# ---------------------------------------------------------------------------
# Calibrated Progression Curve for Orders 1..66 (18 Vertical Floors)
# ---------------------------------------------------------------------------

# Hand-tuned log10(unlock_cost) table for orders 1..66:
# - Order 1: Free (0)
# - Order 2 (苹果站): ~1.26a (10^3.10) -> unlocked in <= 10 min!
# - Orders 3-4 (Floor 1): 10^6.45, 10^9.85 -> Floor 1 filled on Day 1!
# - Orders 5-8 (Floor 2): 10^12.80 .. 10^22.00 -> Floor 2 filled by Day 3!
# - Orders 9-12 (Floor 3): 10^25.30 .. 10^35.80 -> ~12 stations by Day 7!
# - Orders 13-26 (Floors 4-7): smooth acceleration reaching ~10^81 ('aa') on Day 30!
# - Orders 27-45 (Floors 8-12): smooth post-Day-30 mid-endgame up to ~10^214!
# - Orders 46-66 (Floors 13-18): extended 1:1 Cats & Soup endgame up to ~10^384 ('dx')!
UNLOCK_LOG10_BY_ORDER: Dict[int, float] = {
    1: -1.0,    # Free!
    2: 3.10,    # 1.26a -> <=10 min (~7-8 min!)
    3: 6.45,    # 2.82b -> Day 1
    4: 9.85,    # 7.08c -> Day 1-2 (Floor 1 complete!)
    5: 12.80,   # 6.31d -> Day 2 (Floor 2 start)
    6: 15.80,   # 6.31e -> Day 2
    7: 18.80,   # 6.31f -> Day 3
    8: 22.00,   # 10.0g -> Day 3 (Floor 2 complete!)
    9: 25.30,   # 20.0h -> Day 4 (Floor 3 start)
    10: 28.70,  # 50.1i -> Day 5
    11: 32.20,  # 158j -> Day 6
    12: 35.80,  # 631k -> Day 7 (12 stations, Floor 3 complete!)
    13: 39.60,  # 3.98m -> Floor 4
    14: 43.50,  # 31.6n
    15: 47.50,  # 316o
    16: 51.60,  # 3.98q
    17: 55.80,  # 63.1r -> Floor 5
    18: 60.10,  # 1.26t
    19: 64.50,  # 31.6u
    20: 69.00,  # 1.00w
    21: 73.60,  # 3.98x -> Floor 6
    22: 78.30,  # 2.00z
    23: 83.10,  # 12.6aa
    24: 88.00,  # 100ab -> Day 30 target zone!
    25: 93.00,  # 1.00ae -> Floor 7
    26: 98.10,  # 12.6af
    27: 103.30, # 200ag
    28: 108.60, # 3.98aj
    29: 114.00, # 1.00al -> Floor 8
    30: 119.50, # 316am
    31: 125.10, # 12.6ao
    32: 130.80, # 631ap
    33: 136.60, # 39.8as -> Floor 9
    34: 142.50, # 3.16au
    35: 148.50, # 316av
    36: 154.60, # 39.8ay
    37: 160.80, # 6.31ba -> Floor 10
    38: 167.10, # 126bc
    39: 173.50, # 316bd
    40: 180.00, # 1.00bg -> Floor 11
    41: 186.60, # 3.98bi
    42: 193.30, # 200bk
    43: 200.10, # 126bm -> Floor 12
    44: 207.00, # 1.00bp
    45: 214.00, # 10.0br
    46: 221.10, # 1.26bu -> Floor 13
    47: 228.30, # 2.00bw
    48: 235.60, # 39.8by
    49: 243.00, # 1.00cb
    50: 250.50, # 31.6cd -> Floor 14
    51: 258.10, # 1.26cg
    52: 265.80, # 63.1ci
    53: 273.60, # 3.98cl
    54: 281.50, # 316cn -> Floor 15
    55: 289.50, # 31.6cq
    56: 297.60, # 3.98ct
    57: 305.80, # 631cv
    58: 314.10, # 126cy -> Floor 16
    59: 322.50, # 31.6db
    60: 331.00, # 10.0de
    61: 339.60, # 3.98dh -> Floor 17
    62: 348.30, # 2.00dk
    63: 357.10, # 1.26dn
    64: 366.00, # 1.00dq -> Floor 18
    65: 375.00, # 1.00dt
    66: 384.10, # 1.26dw
}


def build_economy_json() -> dict:
    return {
        "big_number_suffixes": SUFFIXES,
        "base_upgrade_growth_rate": 1.134,
        "recipe_upgrade_growth_rate": 1.15,
        "offline_cap_seconds": 10800,
        "offline_rate_factor": 0.5,
        "sweetness_mult_per_point": 0.002,
        "ad_double_multiplier": 2.0,
        "reroll_star_candy_cost": 100,
        "gacha_star_candy_cost": 150,
        "furniture_shop_refresh_seconds": 21600,
        "furniture_shop_daily_ad_limit": 3,
        "photo_cooldown_seconds": 300,
        "photo_base_reward_decor": 60,
        "daily_first_photo_multiplier": 3.0,
        "station_level_output_mode": "compound",
        "recipe_bonus_per_level": 0.15,
        "station_synergy_bonus_per_sibling": 0.08,
        "milestone_interval": 25,
        "milestone_bonus_step": 0.5,
        "free_station_base_upgrade_cost": 15.0,
        "station_base_upgrade_cost_ratio": 0.25,
        "furniture_costume_bonus_per_item": 0.03,
        "candy_feed_heart_xp": 20,
        "macaron_feed_heart_xp": 100,
        "max_station_level": 24000,
        "max_recipe_level": 1100,
        "sale_tray_slots": 8,
        "overflow_sale_factor": 0.5,
        "critical_candy_rate": 0.05,
        "critical_candy_mult": 5.0,
        "night_sweetness_mult": 1.5,
        "fever_speed_mult": 2.0,
        "fever_duration_sec": 300.0,
        "choco_mole_unlock_stars": 150,
        "penguin_angler_unlock_stars": 120,
        "redpanda_claw_unlock_stars": 120,
        "rest_upgrade_growth_rate": 1.134,
        "rest_sweetness_growth_per_level": 0.055,
        "starter_sweetness": 600,
        "starting_gold": 0.0,
        "starting_currencies": {
            "star_candy": 200,
            "sweetness": 600,
            "decor_points": 150,
            "sugar_crystal": 0,
            "gacha_ticket": 3,
            "divination_ticket": 2,
            "arcade_ticket": 3,
        },
    }


def _round_mantissa(val: float) -> float:
    return round(val, 2)


def _parts_from_log10(log10_val: float) -> Tuple[float, int]:
    bn = BigNumber.from_log10(log10_val)
    m = _round_mantissa(bn.mantissa)
    e = bn.exponent
    if m >= 10.0:
        m = round(m / 10.0, 2)
        e += 1
    return m, e


def build_stations_json() -> dict:
    master_stations = []
    ingredient_stations = []
    first_order_by_floor: Dict[int, float] = {}

    # Price bonus per level (compound per level: 1.0335 ** (lv - 1))
    price_bonus_per_level = 0.0335

    for (sid, name, mline, order, floor_idx, origin, color_hex, icon_key,
         cid, cname, ccolor, cycle_sec) in MASTER_STATIONS_SPEC:
        u_log = UNLOCK_LOG10_BY_ORDER[order]
        if u_log < 0:
            u_m, u_e = 0.0, 0
            # Starter station base output = 10 gold per 4.0s cycle = 2.5 CPS
            out_m, out_e = 1.0, 1
            up_m, up_e = 1.5, 1
        else:
            u_m, u_e = _parts_from_log10(u_log)
            # Base output gives smooth 5-min payback (~1/300 of unlock_cost per second)
            out_log = u_log - math.log10(300.0) + math.log10(cycle_sec)
            out_m, out_e = _parts_from_log10(out_log)
            up_m, up_e = _parts_from_log10(u_log + math.log10(0.25))

        first_order_by_floor.setdefault(floor_idx, u_log)
        master_stations.append({
            "id": sid,
            "name": name,
            "category": "master",
            "master_line": mline,
            "unlock_order": order,
            "floor_index": floor_idx,
            "unlock_cost_mantissa": u_m,
            "unlock_cost_exp": u_e,
            "base_upgrade_cost_mantissa": up_m,
            "base_upgrade_cost_exp": up_e,
            "base_output_mantissa": out_m,
            "base_output_exp": out_e,
            "cycle_seconds": cycle_sec,
            "price_bonus_per_level": price_bonus_per_level,
            "candies": [
                {
                    "id": cid,
                    "name": cname,
                    "master_line": mline,
                    "color_hex": ccolor,
                }
            ],
            "cats_and_soup_origin": origin,
            "color_hex": color_hex,
            "icon_key": icon_key,
        })

    for (ing_idx, sid, name, order, floor_idx, origin, color_hex, icon_key,
         hc_name, hc_col, gm_name, gm_col, ch_name, ch_col) in INGREDIENT_STATIONS_SPEC:
        u_log = UNLOCK_LOG10_BY_ORDER[order]
        u_m, u_e = _parts_from_log10(u_log)
        cycle_sec = round(4.5 + (ing_idx % 4) * 0.4, 1)
        out_log = u_log - math.log10(300.0) + math.log10(cycle_sec)
        out_m, out_e = _parts_from_log10(out_log)
        up_m, up_e = _parts_from_log10(u_log + math.log10(0.25))

        if floor_idx not in first_order_by_floor or u_log < first_order_by_floor[floor_idx]:
            first_order_by_floor[floor_idx] = u_log

        slug = sid.replace("ing_", "")
        ingredient_stations.append({
            "id": sid,
            "name": name,
            "category": "ingredient",
            "master_line": "",
            "unlock_order": order,
            "floor_index": floor_idx,
            "unlock_cost_mantissa": u_m,
            "unlock_cost_exp": u_e,
            "base_upgrade_cost_mantissa": up_m,
            "base_upgrade_cost_exp": up_e,
            "base_output_mantissa": out_m,
            "base_output_exp": out_e,
            "cycle_seconds": cycle_sec,
            "price_bonus_per_level": price_bonus_per_level,
            "candies": [
                {
                    "id": f"candy_{slug}_hard_candy",
                    "name": hc_name,
                    "master_line": "hard_candy",
                    "color_hex": hc_col,
                },
                {
                    "id": f"candy_{slug}_gummy",
                    "name": gm_name,
                    "master_line": "gummy",
                    "color_hex": gm_col,
                },
                {
                    "id": f"candy_{slug}_chocolate",
                    "name": ch_name,
                    "master_line": "chocolate",
                    "color_hex": ch_col,
                },
            ],
            "cats_and_soup_origin": origin,
            "color_hex": color_hex,
            "icon_key": icon_key,
        })

    floors = []
    for (f_idx, f_name, theme_id, wall_hex, stripe_hex, wood_hex, slots_count) in FLOORS_SPEC:
        if f_idx == 1:
            fu_m, fu_e = 0.0, 0
        else:
            # Floor unlock cost is 45% of its first station's unlock cost -> smooth transition!
            f_log = first_order_by_floor[f_idx] + math.log10(0.45)
            fu_m, fu_e = _parts_from_log10(f_log)
        floors.append({
            "floor_index": f_idx,
            "name": f_name,
            "theme_id": theme_id,
            "unlock_cost_mantissa": fu_m,
            "unlock_cost_exp": fu_e,
            "wall_color_hex": wall_hex,
            "stripe_color_hex": stripe_hex,
            "wood_color_hex": wood_hex,
            "slots_count": slots_count,
        })

    return {
        "master_stations": master_stations,
        "ingredient_stations": ingredient_stations,
        "floors": floors,
    }


def build_candies_mapping_json(stations_data: dict) -> dict:
    master_mapping = []
    ingredient_mapping = []
    all_candies_index = []

    for st in stations_data["master_stations"]:
        c = st["candies"][0]
        master_mapping.append({
            "unlock_order": st["unlock_order"],
            "floor_index": st["floor_index"],
            "station_id": st["id"],
            "candy_bunny_tower_name": st["name"],
            "master_line": st["master_line"],
            "cats_and_soup_origin": st["cats_and_soup_origin"],
            "base_candy": {
                "id": c["id"],
                "name": c["name"],
                "color_hex": c["color_hex"],
            },
        })
        all_candies_index.append({
            "id": c["id"],
            "name": c["name"],
            "master_line": c["master_line"],
            "station_id": st["id"],
            "station_name": st["name"],
            "cats_and_soup_dish_origin": f"{st['cats_and_soup_origin']} Base Dish",
        })

    for idx, st in enumerate(stations_data["ingredient_stations"], start=1):
        origin_en = st["cats_and_soup_origin"].split(" (")[0]
        mapped_candies = {}
        for c in st["candies"]:
            mapped_candies[c["master_line"]] = {
                "id": c["id"],
                "name": c["name"],
                "color_hex": c["color_hex"],
            }
            dish_suffix = {
                "hard_candy": "Soup",
                "gummy": "Juice",
                "chocolate": "Stir-Fry",
            }[c["master_line"]]
            all_candies_index.append({
                "id": c["id"],
                "name": c["name"],
                "master_line": c["master_line"],
                "station_id": st["id"],
                "station_name": st["name"],
                "cats_and_soup_dish_origin": f"{origin_en} {dish_suffix}",
            })
        ingredient_mapping.append({
            "ingredient_index": idx,
            "unlock_order": st["unlock_order"],
            "floor_index": st["floor_index"],
            "station_id": st["id"],
            "candy_bunny_tower_name": st["name"],
            "cats_and_soup_origin": st["cats_and_soup_origin"],
            "candies": mapped_candies,
        })

    return {
        "meta": {
            "source_game": "Cats & Soup (猫咪和汤)",
            "target_game": "Candy Bunny Tower (兔兔们的糖果屋)",
            "version": "4.0.0",
            "counts": {
                "master_stations": len(master_mapping),
                "ingredient_stations": len(ingredient_mapping),
                "total_stations": len(master_mapping) + len(ingredient_mapping),
                "total_candies": len(all_candies_index),
                "total_floors": len(stations_data["floors"]),
                "rest_stations": 59,
                "bunny_breeds": 50,
                "fish_species": 60,
                "pets_friends": 32,
                "costume_pieces": 48,
                "costume_sets": 12,
            },
        },
        "core_concepts_mapping": [
            {"cats_and_soup": "Forest Clearing (森林空地)", "candy_bunny_tower": "18-Floor Vertical Candy Tower (18层竖版糖果小屋)", "notes": "纵向展开的温馨甜品树屋结构，支持逐层解锁与电梯/镜头跳转，承载66座生产工坊与59座休息设施"},
            {"cats_and_soup": "Cats (猫咪 50+品种)", "candy_bunny_tower": "Candy Bunnies (50种绘本风兔兔)", "notes": "每建造新生产站自带一只可爱兔兔，覆盖常见18/稀有15/史诗11/传说6，支持星级×爱心双维成长"},
            {"cats_and_soup": "Soup / Juice / Stir-Fry (煮汤/榨汁/翻炒 + 63原料)", "candy_bunny_tower": "Hard Candy / Gummy / Chocolate (熬糖锅/果冻模具/巧克力炉 + 63原料)", "notes": "三大主糖果生产线×63原料站=66工坊、192道独特糖果，1:1完整对齐"},
            {"cats_and_soup": "Rest Facilities (59座休息设施 -> 菜谱点)", "candy_bunny_tower": "59 Candy-Bunny Rest Facilities (59座治愈休息设施 -> 甜蜜值)", "notes": "全塔18层分布59座休息设施，兔兔活态巡游休息并产出甜蜜值用于升级糖果配方，夜晚1.5倍加成"},
            {"cats_and_soup": "Fishing Pond & Aquarium (钓鱼池与水族馆)", "candy_bunny_tower": "Candy Koi Pond & Sweet Crystal Aquarium (60种糖果鱼与水晶水族馆)", "notes": "10种剪影60种原创糖果鱼，投喂提升兔兔爱心等级，入驻水族馆解锁永久糖果售价+甜蜜值双倍增"},
            {"cats_and_soup": "Friends / Pets (萌宠伙伴双槽位)", "candy_bunny_tower": "32 Collectible Mini-Pet Companions (32只地面/飞行迷你萌宠)", "notes": "覆盖地面与飞行双形态，好感5心解锁第2萌宠槽位，全图跟随兔兔巡游并激活全局被动"},
            {"cats_and_soup": "Treasure Chest & Wardrobe (装扮换装)", "candy_bunny_tower": "48 Wearable Costume Pieces / 12 Sets (48件12套4槽位换装)", "notes": "覆盖帽/衣/手持/面饰4槽位与12套完整主题套装，拥有即生效全局加成+碎片升星"},
            {"cats_and_soup": "Cat's Mini-Room (猫咪迷你屋)", "candy_bunny_tower": "Bunny Dormitory Room (兔兔小屋与糖果复古游戏机)", "notes": "5槽位自由装扮 + 放置糖果复古游戏机畅玩6合1内置小游戏与糖果抓娃娃机"},
            {"cats_and_soup": "Observatory (天文台 5重随模式)", "candy_bunny_tower": "Starlight Candy Observatory (5模式星光占卜天文台)", "notes": "支持品种+技能重随、仅换品种、锁词条换技能、指定品种券与限定季节池"},
            {"cats_and_soup": "Collection & Tarot (收藏图鉴)", "candy_bunny_tower": "Standee, Badge & 22 Major Arcana Tarot (16立牌吧唧+22张大阿卡纳塔罗)", "notes": "收集亚克力立牌、闪耀吧唧与22张完整塔罗牌获得全局永久倍率加成"},
            {"cats_and_soup": "Camera Snapshot (快捷拍照)", "candy_bunny_tower": "Day/Night/Season Polaroid Studio (昼夜四季拍立得影棚)", "notes": "结合四时昼夜天气变化，每日首拍享3倍装饰点奖励"},
        ],
        "currencies_mapping": [
            {"id": "gold", "cats_and_soup": "Gold (金币)", "candy_bunny_tower": "糖果金币", "format": "BigNumber (a..z..aa..gz)"},
            {"id": "star_candy", "cats_and_soup": "Gems (宝石)", "candy_bunny_tower": "星星糖", "format": "Integer"},
            {"id": "sweetness", "cats_and_soup": "Recipe Points (食谱点)", "candy_bunny_tower": "甜蜜值/甜度点", "format": "BigNumber"},
            {"id": "decor_points", "cats_and_soup": "Furniture Coins (家具币)", "candy_bunny_tower": "装饰点", "format": "Integer"},
            {"id": "sugar_crystal", "cats_and_soup": "Stamp / Event Token (邮票/活动币)", "candy_bunny_tower": "糖晶", "format": "Integer"},
            {"id": "divination_ticket", "cats_and_soup": "Observatory Ticket (天文台券)", "candy_bunny_tower": "占卜券", "format": "Integer"},
            {"id": "gacha_ticket", "cats_and_soup": "Treasure Chest Ticket (宝箱券)", "candy_bunny_tower": "扭蛋券", "format": "Integer"},
            {"id": "arcade_ticket", "cats_and_soup": "Claw Machine / Fishing Attempt (娃娃机/钓鱼次数)", "candy_bunny_tower": "街机券", "format": "Integer"},
        ],
        "events_mapping": [
            {"id": "sugar_jar_fairy", "cats_and_soup": "Jar Fairy (罐子仙子)", "candy_bunny_tower": "糖罐仙子", "reward": "1小时金币产量（支持广告双倍）"},
            {"id": "star_sprite", "cats_and_soup": "Frog Prince (青蛙王子)", "candy_bunny_tower": "星星精灵 / 雨天糖露蛙", "reward": "甜蜜值爆发奖励（雨天额外触发，支持广告双倍）"},
            {"id": "little_magpie", "cats_and_soup": "Cat's Gift / Owl (猫咪礼物/猫头鹰)", "candy_bunny_tower": "小小喜鹊 / 兔兔三选一礼盒", "reward": "星星糖与三选一惊喜礼盒（支持广告全拿）"},
            {"id": "cloud_balloon_bunny", "cats_and_soup": "Hot Air Balloon (热气球)", "candy_bunny_tower": "云朵气球兔", "reward": "快速连点掉落大量糖果金币"},
        ],
        "roles_and_systems_mapping": [
            {"cats_and_soup": "Cat Star Skill (1★–5★)", "candy_bunny_tower": "兔兔主专精技能 (1★–5★)", "notes": "匹配对应站点触发完整 5×10 星级×爱心矩阵倍率"},
            {"cats_and_soup": "6 Global Sub-skills (Jar/Offline/Order/Photo/Balloon/Frog)", "candy_bunny_tower": "7种副词条 (jar_bonus/order_bonus/offline_bonus/photo_bonus/minigame_bonus/balloon_bonus/rain_sprite_bonus)", "notes": "全局生效的功能增益，完整覆盖6大原版副词条+街机加成"},
            {"cats_and_soup": "Fish & Star Macarons (喂鱼与星星马卡龙)", "candy_bunny_tower": "60种糖果鱼、糖果 (+20 XP) 与马卡龙 (+100 XP)", "notes": "提升兔兔爱心等级（1♥–10♥），5♥解锁第2萌宠槽、7♥解锁第2饰品槽"},
            {"cats_and_soup": "Furniture Shop (家具店刷新)", "candy_bunny_tower": "兔兔家具屋 (每6小时刷新 + 每日3次广告刷新 + 展厅购物车)", "notes": "覆盖5大主题、5种槽位与糖果复古游戏机"},
        ],
        "master_stations_mapping": master_mapping,
        "ingredient_stations_mapping": ingredient_mapping,
        "all_candies_index": all_candies_index,
    }


# ---------------------------------------------------------------------------
# 30-Day Economy Simulator Engine
# ---------------------------------------------------------------------------

@dataclass
class StationState:
    definition: dict
    level: int = 1
    recipe_level: int = 1
    bunny_stars: int = 2
    bunny_hearts: int = 1
    bunny_matched: bool = True


@dataclass
class SimState:
    economy: dict
    all_stations: List[dict]
    floors: Dict[int, dict]
    gold: BigNumber = field(default_factory=BigNumber.zero)
    unlocked_floors: int = 1
    built: Dict[str, StationState] = field(default_factory=dict)
    floor_counts: Dict[int, int] = field(default_factory=dict)
    sweetness: int = 20
    furniture_count: int = 0
    collectibles_unlocked: int = 0
    elapsed_seconds: float = 0.0
    event_mult: float = 1.0

    def __post_init__(self) -> None:
        # Station 1 (熬糖锅) starts built for free at level 1!
        first = self.all_stations[0]
        self.built[first["id"]] = StationState(
            definition=first, level=1, recipe_level=1, bunny_stars=2, bunny_hearts=1, bunny_matched=True
        )
        self.floor_counts[first["floor_index"]] = 1

    def _heart_star_mult(self, stars: int, hearts: int, matched: bool) -> float:
        # Mirrors data/bunnies.json 5x10 heart_star_matrix
        matrix = [
            [1.2, 1.3, 1.45, 1.65, 1.9, 2.2, 2.6, 3.1, 3.8, 4.8],
            [1.5, 1.65, 1.85, 2.1, 2.45, 2.85, 3.35, 4.0, 4.9, 6.2],
            [2.0, 2.2, 2.5, 2.85, 3.3, 3.85, 4.5, 5.4, 6.6, 8.2],
            [3.0, 3.3, 3.7, 4.2, 4.85, 5.65, 6.6, 7.9, 9.6, 12.0],
            [4.5, 5.0, 5.6, 6.4, 7.4, 8.6, 10.0, 12.0, 14.5, 18.0],
        ]
        unmatched = [1.0, 1.1, 1.2, 1.35, 1.5, 1.75, 2.0, 2.4, 3.0, 4.0]
        h_idx = max(0, min(9, hearts - 1))
        if not matched:
            return unmatched[h_idx]
        s_idx = max(0, min(4, stars - 1))
        return matrix[s_idx][h_idx]

    def costume_mult(self) -> float:
        bonus_per = self.economy.get("furniture_costume_bonus_per_item", 0.03)
        return 1.0 + self.furniture_count * bonus_per

    def collection_mult(self) -> float:
        # Realistic smooth progression across 16 collectibles (1.0x -> ~4.5x)
        return 1.08 ** self.collectibles_unlocked

    def sweetness_mult(self) -> float:
        return 1.0 + min(self.sweetness, 500) * self.economy["sweetness_mult_per_point"]

    def get_station_output_per_cycle(self, st: StationState) -> BigNumber:
        """
        EXACT Contract Formula:
        TotalOutput = Base * (1 + sum(station_bonuses)) * bunny_mult * costume_mult
                      * collection_mult * sweetness_mult * event_mult
        """
        d = st.definition
        base_out = BigNumber.from_parts(d["base_output_mantissa"], d["base_output_exp"])
        # Level growth with smooth early-fast piecewise bump (Lv 1..20 accelerate, smoothly tapers to 1.0x by Lv 80)
        if st.level <= 20:
            early_piecewise_mult = 1.0 + 0.009 * (st.level - 1)
        elif st.level < 80:
            early_piecewise_mult = 1.0 + 0.171 * ((80 - st.level) / 60.0)
        else:
            early_piecewise_mult = 1.0
        level_base = base_out.pow_float(1.0 + d["price_bonus_per_level"], st.level - 1).mul_float(early_piecewise_mult)

        # Station bonuses:
        # 1) Recipe bonus from sweetness upgrades
        recipe_bonus = (st.recipe_level - 1) * self.economy.get("recipe_bonus_per_level", 0.15)
        # 2) Floor & line synergy from built sibling stations
        same_floor_siblings = max(0, self.floor_counts.get(d["floor_index"], 1) - 1)
        synergy_bonus = same_floor_siblings * self.economy.get("station_synergy_bonus_per_sibling", 0.08)
        # 3) Level milestone bonus every 25 levels
        m_interval = self.economy.get("milestone_interval", 25)
        m_step = self.economy.get("milestone_bonus_step", 0.5)
        milestone_bonus = (st.level // m_interval) * m_step

        station_bonuses_sum = recipe_bonus + synergy_bonus + milestone_bonus

        bunny_mult = self._heart_star_mult(st.bunny_stars, st.bunny_hearts, st.bunny_matched)
        total_mult = (
            (1.0 + station_bonuses_sum)
            * bunny_mult
            * self.costume_mult()
            * self.collection_mult()
            * self.sweetness_mult()
            * self.event_mult
        )
        return level_base.mul_float(total_mult)

    def get_station_cps(self, st: StationState) -> BigNumber:
        return self.get_station_output_per_cycle(st).div_float(st.definition["cycle_seconds"])

    def get_total_cps(self) -> BigNumber:
        total = BigNumber.zero()
        for st in self.built.values():
            total = total.add(self.get_station_cps(st))
        return total

    def get_upgrade_cost(self, st: StationState) -> BigNumber:
        """
        EXACT Contract Formula:
        Cost(lv) = BaseCost * (growth_rate ** lv)
        """
        d = st.definition
        if "base_upgrade_cost_mantissa" in d:
            base_cost = BigNumber.from_parts(d["base_upgrade_cost_mantissa"], d["base_upgrade_cost_exp"])
        elif d["unlock_cost_mantissa"] == 0.0:
            base_cost = BigNumber.from_float(self.economy.get("free_station_base_upgrade_cost", 15.0))
        else:
            unlock = BigNumber.from_parts(d["unlock_cost_mantissa"], d["unlock_cost_exp"])
            base_cost = unlock.mul_float(self.economy.get("station_base_upgrade_cost_ratio", 0.2))
        return base_cost.pow_float(self.economy["base_upgrade_growth_rate"], st.level)

    def calculate_offline(self, offline_sec: float, ad_double: bool = False) -> BigNumber:
        """
        EXACT Contract Formula:
        Offline = min(offline_sec, cap) * cps * rate_factor
        """
        cap = self.economy["offline_cap_seconds"]
        rate = self.economy["offline_rate_factor"]
        cps = self.get_total_cps()
        eff_sec = min(offline_sec, cap)
        earnings = cps.mul_float(eff_sec * rate)
        if ad_double:
            earnings = earnings.mul_float(self.economy["ad_double_multiplier"])
        return earnings

    def next_unbuilt_station(self) -> dict | None:
        for st in self.all_stations:
            if st["id"] not in self.built:
                return st
        return None

    def try_unlock_progress(self) -> List[str]:
        """Unlock next floor and/or next station if affordable."""
        notes = []
        while True:
            nxt = self.next_unbuilt_station()
            if nxt is None:
                break
            req_floor = nxt["floor_index"]
            if req_floor > self.unlocked_floors:
                f_def = self.floors[self.unlocked_floors + 1]
                f_cost = BigNumber.from_parts(f_def["unlock_cost_mantissa"], f_def["unlock_cost_exp"])
                if self.gold.gte(f_cost):
                    self.gold = self.gold.sub(f_cost)
                    self.unlocked_floors += 1
                    notes.append(f"Unlocked Floor {self.unlocked_floors} ({f_def['name']})")
                else:
                    break
            if req_floor <= self.unlocked_floors:
                u_cost = BigNumber.from_parts(nxt["unlock_cost_mantissa"], nxt["unlock_cost_exp"])
                if self.gold.gte(u_cost):
                    self.gold = self.gold.sub(u_cost)
                    # Deterministic realistic bunny roll (average ~2.3 stars, 80% matched over time via rerolls)
                    order = nxt["unlock_order"]
                    stars = [2, 2, 3, 2, 3, 4, 2, 3, 3, 4][order % 10]
                    matched = (order % 5 != 0) or (order <= 4)
                    self.built[nxt["id"]] = StationState(
                        definition=nxt,
                        level=1,
                        recipe_level=1,
                        bunny_stars=stars,
                        bunny_hearts=1,
                        bunny_matched=matched,
                    )
                    self.floor_counts[req_floor] = self.floor_counts.get(req_floor, 0) + 1
                    notes.append(f"Built #{order} {nxt['name']} (Floor {req_floor})")
                else:
                    break
        return notes

    def spend_on_best_upgrades(self, reserve_for_next: bool = True) -> int:
        """Greedily upgrade highest-ROI station (CPS gain per gold spent)."""
        bought = 0
        # If we're already >= 40% of the way to unlocking the next floor/station, save up!
        nxt = self.next_unbuilt_station()
        save_target: BigNumber | None = None
        if reserve_for_next and nxt is not None:
            if nxt["floor_index"] > self.unlocked_floors:
                f_def = self.floors[self.unlocked_floors + 1]
                save_target = BigNumber.from_parts(f_def["unlock_cost_mantissa"], f_def["unlock_cost_exp"])
            else:
                save_target = BigNumber.from_parts(nxt["unlock_cost_mantissa"], nxt["unlock_cost_exp"])

        max_steps = 400
        while bought < max_steps:
            if save_target is not None:
                # If our current gold is already >= 35% of target, or target is within 180s of CPS, save!
                if self.gold.gte(save_target.mul_float(0.35)):
                    break
                if self.get_total_cps().mul_float(180.0).gte(save_target):
                    break

            best_st: StationState | None = None
            best_roi = -1.0
            best_cost: BigNumber | None = None
            for st in self.built.values():
                if st.level >= self.economy.get("max_station_level", 22000):
                    continue
                cost = self.get_upgrade_cost(st)
                if not self.gold.gte(cost):
                    continue
                cur_cps = self.get_station_cps(st)
                # Marginal CPS gain for +1 level
                gain_cps = cur_cps.mul_float(st.definition["price_bonus_per_level"])
                roi = gain_cps.div_big(cost)
                if roi > best_roi:
                    best_roi = roi
                    best_st = st
                    best_cost = cost

            if best_st is None or best_cost is None:
                break
            self.gold = self.gold.sub(best_cost)
            best_st.level += 1
            bought += 1
            # Check if upgrading just helped unlock anything? No, unlocking checks after earning.
        return bought

    def upgrade_recipes_with_sweetness(self) -> None:
        """Spend accumulated sweetness on the latest unlocked station's recipe."""
        latest = max(self.built.values(), key=lambda s: s.definition["unlock_order"])
        while True:
            cost = int(round(10 * (self.economy["recipe_upgrade_growth_rate"] ** (latest.recipe_level - 1))))
            if self.sweetness >= cost + 25 and latest.recipe_level < 100:
                self.sweetness -= cost
                latest.recipe_level += 1
            else:
                break

    def simulate_active_minutes(self, minutes: int, ad_double_jar: bool = False) -> None:
        """Simulate active play minute-by-minute with timed events."""
        for m in range(1, minutes + 1):
            self.elapsed_seconds += 60.0
            # Continuous production (60s)
            self.gold = self.gold.add(self.get_total_cps().mul_float(60.0))

            # Cloud Balloon Bunny every 3 minutes (0.15 hours = 9 min of CPS)
            if m % 3 == 0:
                self.gold = self.gold.add(self.get_total_cps().mul_float(3600.0 * 0.15))

            # Star Sprite every 4 minutes (+35 sweetness)
            if m % 4 == 0:
                self.sweetness += 35

            # Sugar Jar Fairy every 5 minutes (1 hour of CPS, optionally ad-doubled)
            if m % 5 == 0:
                mult = self.economy["ad_double_multiplier"] if ad_double_jar else 1.0
                self.gold = self.gold.add(self.get_total_cps().mul_float(3600.0 * mult))

            self.try_unlock_progress()
            self.spend_on_best_upgrades(reserve_for_next=True)
            self.try_unlock_progress()
            self.upgrade_recipes_with_sweetness()


def run_30_day_simulation(economy: dict, stations_data: dict) -> dict:
    all_stations = sorted(
        stations_data["master_stations"] + stations_data["ingredient_stations"],
        key=lambda s: s["unlock_order"],
    )
    floors = {f["floor_index"]: f for f in stations_data["floors"]}
    sim = SimState(economy=economy, all_stations=all_stations, floors=floors)

    snapshots: Dict[str, dict] = {}
    second_station_unlock_min: float | None = None

    def capture(label: str) -> dict:
        max_lv = max(s.level for s in sim.built.values())
        latest = max(sim.built.values(), key=lambda s: s.definition["unlock_order"])
        nxt = sim.next_unbuilt_station()
        next_cost_str = "MAX"
        if nxt is not None:
            next_cost_str = BigNumber.from_parts(
                nxt["unlock_cost_mantissa"], nxt["unlock_cost_exp"]
            ).to_short_string(economy["big_number_suffixes"])
        snap = {
            "label": label,
            "stations_unlocked": len(sim.built),
            "latest_station": latest.definition["name"],
            "unlocked_floors": sim.unlocked_floors,
            "cps_str": sim.get_total_cps().to_short_string(economy["big_number_suffixes"]),
            "cps_exp": sim.get_total_cps().exponent,
            "gold_str": sim.gold.to_short_string(economy["big_number_suffixes"]),
            "gold_exp": sim.gold.exponent,
            "max_station_level": max_lv,
            "next_station": nxt["name"] if nxt else "ALL UNLOCKED",
            "next_station_cost": next_cost_str,
            "collection_mult": round(sim.collection_mult(), 2),
            "costume_mult": round(sim.costume_mult(), 2),
        }
        snapshots[label] = snap
        return snap

    # --- Day 1: First 10 minutes tracked minute-by-minute (onboarding!) ---
    for minute in range(1, 11):
        sim.simulate_active_minutes(1, ad_double_jar=False)
        if second_station_unlock_min is None and len(sim.built) >= 2:
            second_station_unlock_min = float(minute)
    capture("10_min")

    # Remainder of Day 1:
    # - 10 min more in Session 1 (with 1 ad-double jar fairy),
    # - 2 offline periods (4h each, capped at 3h, 1 ad-double),
    # - 2 more 12-min active sessions, plus first photo & 1 furniture & 1 collectible
    sim.simulate_active_minutes(10, ad_double_jar=False)
    for sess in range(2):
        sim.gold = sim.gold.add(sim.calculate_offline(4 * 3600, ad_double=(sess == 0)))
        sim.try_unlock_progress()
        sim.spend_on_best_upgrades(reserve_for_next=True)
        sim.simulate_active_minutes(12, ad_double_jar=(sess == 0))
    sim.furniture_count = 2
    sim.collectibles_unlocked = 1
    capture("Day_1")

    # --- Days 2 to 30: Realistic casual-idle daily player loop ---
    # 3 sessions/day:
    # - Morning login: 8h sleep (capped at 3h offline, ad-doubled!) + 15 min active (1 ad jar)
    # - Lunch login:   5h offline (capped at 3h, normal)           + 15 min active
    # - Evening login: 5h offline (capped at 3h, normal)           + 15 min active (1 ad jar)
    # Plus gradual daily progression of furniture, collectibles, and bunny hearts!
    for day in range(2, 31):
        # Morning
        sim.gold = sim.gold.add(sim.calculate_offline(8 * 3600, ad_double=True))
        sim.try_unlock_progress()
        sim.spend_on_best_upgrades(reserve_for_next=True)
        sim.simulate_active_minutes(15, ad_double_jar=True)

        # Lunch
        sim.gold = sim.gold.add(sim.calculate_offline(5 * 3600, ad_double=False))
        sim.try_unlock_progress()
        sim.spend_on_best_upgrades(reserve_for_next=True)
        sim.simulate_active_minutes(15, ad_double_jar=False)

        # Evening
        sim.gold = sim.gold.add(sim.calculate_offline(5 * 3600, ad_double=False))
        sim.try_unlock_progress()
        sim.spend_on_best_upgrades(reserve_for_next=True)
        sim.simulate_active_minutes(15, ad_double_jar=True)

        # Daily meta-progression: daily photo + furniture + gacha + bunny feeding
        if sim.furniture_count < 35:
            sim.furniture_count += 1
        if day % 2 == 0 and sim.collectibles_unlocked < 16:
            sim.collectibles_unlocked += 1
        # Feed leading bunny macarons/candies to gradually climb heart levels (1 -> 8 by Day 30)
        leading = max(sim.built.values(), key=lambda s: s.definition["unlock_order"])
        target_heart = min(9, 1 + day // 4)
        if leading.bunny_hearts < target_heart:
            leading.bunny_hearts = target_heart

        if day in (3, 7, 14, 21, 30):
            capture(f"Day_{day}")

    return {
        "second_station_unlock_min": second_station_unlock_min,
        "snapshots": snapshots,
    }


def validate_targets(report: dict) -> List[str]:
    issues = []
    snaps = report["snapshots"]
    t2 = report["second_station_unlock_min"]
    if t2 is None or t2 > 10.0:
        issues.append(f"FAIL <=10 min target: 2nd station unlocked at {t2} min")
    d1 = snaps["Day_1"]
    if not (3 <= d1["stations_unlocked"] <= 5):
        issues.append(f"WARN Day 1 stations={d1['stations_unlocked']} (target 3-4)")
    d3 = snaps["Day_3"]
    if not (6 <= d3["stations_unlocked"] <= 10 and d3["unlocked_floors"] >= 2):
        issues.append(f"WARN Day 3 stations={d3['stations_unlocked']} floors={d3['unlocked_floors']} (target ~7-9, Floor 2)")
    d7 = snaps["Day_7"]
    if not (10 <= d7["stations_unlocked"] <= 14 and d7["unlocked_floors"] >= 2):
        issues.append(f"WARN Day 7 stations={d7['stations_unlocked']} floors={d7['unlocked_floors']} (target ~12, Floor 2-3)")
    d30 = snaps["Day_30"]
    if not (5 <= d30["unlocked_floors"] <= 7):
        issues.append(f"WARN Day 30 floors={d30['unlocked_floors']} (target Floors 5-7)")
    if d30["cps_exp"] < 60 or d30["cps_exp"] > 120:
        issues.append(f"WARN Day 30 cps_exp={d30['cps_exp']} (target alphabet z..aa.. range ~65-100)")
    return issues


def print_report(report: dict) -> None:
    print("=" * 84)
    print("Candy Bunny Tower (兔兔们的糖果屋) — 30-Day Economy Progression Report")
    print("=" * 84)
    t2 = report["second_station_unlock_min"]
    print(f"2nd Station (苹果站) Unlock Time: {t2:.1f} min (Target: <= 10.0 min)" if t2 else "2nd Station NOT unlocked in 10 min!")
    print("-" * 84)
    header = f"{'Milestone':<10} | {'Stations':>8} | {'Floor':>5} | {'CPS':>10} | {'Gold':>10} | {'MaxLv':>5} | {'Latest Station':<12}"
    print(header)
    print("-" * 84)
    for key in ("10_min", "Day_1", "Day_3", "Day_7", "Day_14", "Day_21", "Day_30"):
        s = report["snapshots"][key]
        print(
            f"{s['label']:<10} | {s['stations_unlocked']:>8} | {s['unlocked_floors']:>5} | "
            f"{s['cps_str']:>10} | {s['gold_str']:>10} | {s['max_station_level']:>5} | {s['latest_station']:<12}"
        )
    print("-" * 84)
    issues = validate_targets(report)
    if not issues:
        print("ALL PACING TARGETS PASSED! (10 min, Day 1, Day 3, Day 7, Day 30)")
    else:
        for msg in issues:
            print("  !", msg)
    print("=" * 84)


def main() -> int:
    parser = argparse.ArgumentParser(description="Candy Bunny Tower 30-day Economy Simulator & Data Generator")
    parser.add_argument("--write", action="store_true", help="Write calibrated data/economy.json, data/stations.json, and data/candies_mapping.json")
    parser.add_argument("--write-stations", action="store_true", help="Write only data/stations.json and data/candies_mapping.json (preserve data/economy.json untouched)")
    args = parser.parse_args()

    project_root = Path(__file__).resolve().parent.parent
    data_dir = project_root / "data"
    data_dir.mkdir(parents=True, exist_ok=True)

    econ_path = data_dir / "economy.json"
    stations_path = data_dir / "stations.json"
    mapping_path = data_dir / "candies_mapping.json"

    if args.write or args.write_stations or not stations_path.exists():
        stations_data = build_stations_json()
        mapping_data = build_candies_mapping_json(stations_data)
        if args.write or not econ_path.exists():
            economy = build_economy_json()
            econ_path.write_text(json.dumps(economy, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        stations_path.write_text(json.dumps(stations_data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        mapping_path.write_text(json.dumps(mapping_data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"Wrote {stations_path.name} and {mapping_path.name} to {data_dir}")

    # Always load directly from JSON files on disk to verify the live game data!
    economy = json.loads(econ_path.read_text(encoding="utf-8"))
    stations_data = json.loads(stations_path.read_text(encoding="utf-8"))

    # Sanity-check station and candy counts (v4.0: 3 master + 63 ingredient = 66 stations, 192 candies, 18 floors)
    n_master = len(stations_data["master_stations"])
    n_ing = len(stations_data["ingredient_stations"])
    n_candies = sum(len(s["candies"]) for s in stations_data["master_stations"] + stations_data["ingredient_stations"])
    n_floors = len(stations_data["floors"])
    print(f"Loaded JSON data: {n_master} master + {n_ing} ingredient = {n_master + n_ing} stations, {n_candies} candies, {n_floors} floors.")
    assert n_master == 3, f"Expected 3 master stations, got {n_master}"
    assert n_ing == 63, f"Expected 63 ingredient stations, got {n_ing}"
    assert n_candies == 192, f"Expected 192 candies, got {n_candies}"
    assert n_floors == 18, f"Expected 18 floors, got {n_floors}"

    report = run_30_day_simulation(economy, stations_data)
    print_report(report)
    issues = validate_targets(report)
    return 0 if not issues else 1


if __name__ == "__main__":
    sys.exit(main())

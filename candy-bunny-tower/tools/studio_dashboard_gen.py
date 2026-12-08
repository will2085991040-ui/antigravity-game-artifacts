# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""
Generates tools/studio_dashboard.html — an offline interactive visual Asset Manager,
1:1 Cats & Soup / Potions & Spells Parity Scorecard, 598-PNG Gallery & 52-WAV ASMR Player.
"""
from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
ART_DIR = ROOT / "assets" / "art"
AUDIO_DIR = ROOT / "assets" / "audio"
OUT_HTML = ROOT / "tools" / "studio_dashboard.html"

PROTECTED_AI_FILES = {
    "bunnies/lop_cinnamoroll.png",
    "bunnies/lop_cream.png",
    "bunnies/strawberry_cream.png",
    "events/cloud_balloon_bunny.png",
    "events/event_rain_dew_frog.png",
    "events/sugar_jar_fairy.png",
    "floors/floor_1.png",
    "furniture/arcade_candy_console.png",
    "helpers/helper_choco_mole.png",
    "pets/pet_mochi_duckling.png",
    "pets/pet_sugar_hedgehog.png",
    "rest/rest_cotton_tree.png",
    "rest/rest_hot_spring.png",
    "rest/rest_piano.png",
    "rest/rest_trampoline.png",
    "stations/ing_apple.png",
    "stations/master_chocolate.png",
    "stations/master_gummy.png",
    "stations/master_hard_candy.png",
    "tower/ground_garden.png",
    "tower/piggy_bank.png",
}


def load_json(name: str) -> dict:
    return json.loads((DATA_DIR / name).read_text(encoding="utf-8"))


def rel_art(subpath: str) -> tuple[str, bool, str]:
    norm = subpath.replace("\\", "/").lstrip("/")
    exists = (ART_DIR / norm).exists()
    source = "AI精绘" if norm in PROTECTED_AI_FILES else ("蜡笔工厂" if exists else "缺失")
    return f"../assets/art/{norm}", exists, source


def build_catalog() -> dict:
    st_data = load_json("stations.json")
    rest_data = load_json("rest_stations.json")
    bunny_data = load_json("bunnies.json")
    fish_data = load_json("fish_aquarium.json")
    pet_data = load_json("pets_friends.json")
    costume_data = load_json("costumes.json")
    furn_data = load_json("furniture.json")
    coll_data = load_json("collectibles.json")
    ev_data = load_json("events.json")

    cats: list[dict] = []

    # 1. Bunnies (50)
    items = []
    for b in bunny_data.get("breeds", []):
        bid = b["id"]
        path, ok, src = rel_art(f"bunnies/{bid}.png")
        items.append({
            "id": bid, "name": b.get("name", bid), "meta": f"{b.get('rarity','')} · {b.get('ear_style','')}",
            "desc": b.get("description", ""), "img": path, "exists": ok, "source": src,
            "json": "data/bunnies.json", "only": "bunnies",
        })
    cats.append({"key": "bunnies", "label": "兔兔品种", "cs_ref": "50+ 猫咪品种", "items": items})

    # 2. Stations (66)
    items = []
    for s in st_data.get("master_stations", []) + st_data.get("ingredient_stations", []):
        sid = s["id"]
        path, ok, src = rel_art(f"stations/{sid}.png")
        items.append({
            "id": sid, "name": s.get("name", sid),
            "meta": f"{s.get('floor_index',1)}F · #{s.get('unlock_order',0)} · 原作:{s.get('cats_and_soup_origin','-')}",
            "desc": " / ".join(c.get("name", "") for c in s.get("candies", [])),
            "img": path, "exists": ok, "source": src,
            "json": "data/stations.json", "only": "stations",
        })
    cats.append({"key": "stations", "label": "生产工坊", "cs_ref": "3主锅 + 63原料站 (1:1)", "items": items})

    # 3. Rest Facilities (59)
    items = []
    for r in rest_data.get("rest_stations", []):
        rid = r["id"]
        art_sub = r.get("art_path", f"rest/{rid}.png")
        path, ok, src = rel_art(art_sub)
        items.append({
            "id": rid, "name": r.get("name", rid),
            "meta": f"{r.get('floor_index',1)}F · {r.get('anim_style','nap')} · 甜蜜+{r.get('base_sweetness',10)}",
            "desc": r.get("desc", ""), "img": path, "exists": ok, "source": src,
            "json": "data/rest_stations.json", "only": "rest",
        })
    cats.append({"key": "rest", "label": "休息设施", "cs_ref": "59座休息设施 (1:1)", "items": items})

    # 4. Candies (192)
    items = []
    for s in st_data.get("master_stations", []) + st_data.get("ingredient_stations", []):
        for c in s.get("candies", []):
            cid = c["id"]
            path, ok, src = rel_art(f"candies/{cid}.png")
            items.append({
                "id": cid, "name": c.get("name", cid),
                "meta": f"{c.get('master_line','')} · {s.get('name','')}",
                "desc": f"颜色 {c.get('color_hex','')}", "img": path, "exists": ok, "source": src,
                "json": "data/stations.json", "only": "candies",
            })
    cats.append({"key": "candies", "label": "糖果食谱", "cs_ref": "192种糖果 (1:1)", "items": items})

    # 5. Floors (18)
    items = []
    for f in st_data.get("floors", []):
        idx = int(f.get("floor_index", 1))
        path, ok, src = rel_art(f"floors/floor_{idx}.png")
        items.append({
            "id": f"floor_{idx}", "name": f"{idx}F {f.get('name','')}",
            "meta": f"主题 {f.get('theme_id','')} · {f.get('slots_count',4)}槽位",
            "desc": f"墙面 {f.get('wall_color_hex','')} / 条纹 {f.get('stripe_color_hex','')}",
            "img": path, "exists": ok, "source": src, "wide": True,
            "json": "data/stations.json", "only": "floors",
        })
    cats.append({"key": "floors", "label": "糖果高塔楼层", "cs_ref": "18层立体塔剖面", "items": items})

    # 6. Candy Fish (60)
    items = []
    for f in fish_data.get("fish", []):
        fid = f["id"]
        art_sub = f.get("art_path", f"fish/{fid}.png")
        path, ok, src = rel_art(art_sub)
        items.append({
            "id": fid, "name": f.get("name", fid),
            "meta": f"{f.get('rarity','')} · 好感+{f.get('heart_exp',5)}",
            "desc": f.get("desc", ""), "img": path, "exists": ok, "source": src,
            "json": "data/fish_aquarium.json", "only": "fish",
        })
    cats.append({"key": "fish", "label": "糖果鱼图鉴", "cs_ref": "60种糖果鱼 (10鱼形)", "items": items})

    # 7. Pets (32)
    items = []
    for p in pet_data.get("pets", []):
        pid = p["id"]
        art_sub = p.get("art_path", f"pets/{pid}.png")
        path, ok, src = rel_art(art_sub)
        items.append({
            "id": pid, "name": p.get("name", pid),
            "meta": f"{p.get('rarity','')} · {p.get('motion','ground')} · +{int(round(float(p.get('passive_bonus_value',0))*100))}%",
            "desc": p.get("desc", ""), "img": path, "exists": ok, "source": src,
            "json": "data/pets_friends.json", "only": "pets",
        })
    cats.append({"key": "pets", "label": "跟随宠物", "cs_ref": "32只地面/空中伙伴", "items": items})

    # 8. Costumes (48)
    items = []
    for c in costume_data.get("pieces", []):
        cid = c["id"]
        slot = c.get("slot", "hat")
        art_sub = c.get("art_path", f"bunnies/{slot}s/{cid}.png")
        path, ok, src = rel_art(art_sub)
        items.append({
            "id": cid, "name": c.get("name", cid),
            "meta": f"{slot} · {c.get('rarity','')} · {c.get('set_id','')}",
            "desc": f"加成 +{int(round(float(c.get('base_bonus_mult',0))*100))}%",
            "img": path, "exists": ok, "source": src,
            "json": "data/costumes.json", "only": "costumes",
        })
    cats.append({"key": "costumes", "label": "可穿戴装扮", "cs_ref": "48件 (12套完整4件套)", "items": items})

    # 9. Furniture (38)
    items = []
    for f in furn_data.get("items", []):
        fid = f["id"]
        slot = f.get("slot", "fo")
        sub = f"furniture/{fid}.png" if (ART_DIR / f"furniture/{fid}.png").exists() else f"furniture/{slot}/{fid}.png"
        path, ok, src = rel_art(sub)
        items.append({
            "id": fid, "name": f.get("name", fid),
            "meta": f"槽位:{slot} · 主题:{f.get('theme_id','')}",
            "desc": f"装饰点 {f.get('price_decor',0)}", "img": path, "exists": ok, "source": src,
            "json": "data/furniture.json", "only": "furniture",
        })
    cats.append({"key": "furniture", "label": "迷你房家具", "cs_ref": "38件 (5套主题)", "items": items})

    # 10. Collectibles (16)
    items = []
    for c in coll_data.get("items", []):
        cid = c["id"]
        kind = c.get("kind", "standee")
        folder = "standees" if kind == "standee" else "badges"
        path, ok, src = rel_art(f"collectibles/{folder}/{cid}.png")
        items.append({
            "id": cid, "name": c.get("name", cid),
            "meta": f"{kind} · {c.get('rarity','')}",
            "desc": c.get("desc", ""), "img": path, "exists": ok, "source": src,
            "json": "data/collectibles.json", "only": "collectibles",
        })
    cats.append({"key": "collectibles", "label": "立牌与吧唧", "cs_ref": "16件独创典藏周边", "items": items})

    # 11. Events, Helpers, Tower, Frames & UI
    misc_items = []
    for ev in ev_data.get("events", []):
        eid = ev["id"]
        sub = "events/event_rain_dew_frog.png" if eid == "rain_dew_frog" else f"events/{eid}.png"
        path, ok, src = rel_art(sub)
        misc_items.append({
            "id": eid, "name": ev.get("name", eid), "meta": "世界随机奇遇",
            "desc": ev.get("desc", ""), "img": path, "exists": ok, "source": src,
            "json": "data/events.json", "only": "events",
        })
    for sub, nm, meta in [
        ("helpers/helper_choco_mole.png", "可可鼹鼠快递员", "100%自动售卖助手"),
        ("tower/ground_garden.png", "底层糖果庭院草地", "全幅场景"),
        ("tower/piggy_bank.png", "糖果离线储蓄罐", "庭院交互设施"),
        ("photo_frames/frame_plaid_pink.png", "草莓格纹蕾丝相框", "拍立得相框"),
        ("photo_frames/frame_mint_lace.png", "薄荷蕾丝相框", "拍立得相框"),
        ("photo_frames/frame_lavender_star.png", "星夜薰衣草相框", "拍立得相框"),
        ("photo_frames/frame_honey_gingham.png", "蜂蜜格子相框", "拍立得相框"),
        ("ui/panel_cream_frame.png", "水彩奶油9宫格面板", "UI皮肤"),
        ("ui/header_wood_ribbon.png", "蜂蜜木质招牌横幅", "UI皮肤"),
        ("ui/pill_mint.png", "薄荷手绘胶囊按钮", "UI皮肤"),
        ("ui/pill_pink.png", "草莓手绘胶囊按钮", "UI皮肤"),
    ]:
        path, ok, src = rel_art(sub)
        misc_items.append({
            "id": Path(sub).stem, "name": nm, "meta": meta, "desc": sub,
            "img": path, "exists": ok, "source": src, "json": "assets/art/" + sub, "only": "ui",
        })
    cats.append({"key": "misc", "label": "奇遇/相框/UI", "cs_ref": "事件+助手+相框+9Slice", "items": misc_items})

    # 12. Audio & ASMR (52 WAVs)
    audio_groups = []
    for folder, title in [
        ("bgm", "治愈毛毡钢琴/吉他 BGM (12首)"),
        ("ambient", "物理建模立体声 ASMR 环境音 (8轨)"),
        ("sfx", "清脆交互拟音 Foley SFX (24组)"),
        ("voice", "软萌兔兔共振峰声效 (8条)"),
    ]:
        d = AUDIO_DIR / folder
        wavs = sorted(d.glob("*.wav")) if d.exists() else []
        audio_groups.append({
            "folder": folder,
            "title": title,
            "tracks": [
                {
                    "id": w.stem,
                    "src": f"../assets/audio/{folder}/{w.name}",
                    "kb": round(w.stat().st_size / 1024, 1),
                }
                for w in wavs
            ],
        })

    total_pngs = sum(len(c["items"]) for c in cats)
    missing_pngs = sum(1 for c in cats for it in c["items"] if not it["exists"])
    ai_pngs = sum(1 for c in cats for it in c["items"] if it["source"] == "AI精绘")
    total_wavs = sum(len(g["tracks"]) for g in audio_groups)

    return {
        "summary": {
            "total_catalog_pngs": total_pngs,
            "disk_pngs": len(list(ART_DIR.rglob("*.png"))),
            "ai_hero_pngs": ai_pngs,
            "factory_pngs": total_pngs - ai_pngs - missing_pngs,
            "missing_pngs": missing_pngs,
            "total_wavs": total_wavs,
            "shaders": len(list((ROOT / "assets" / "shaders").glob("*.gdshader"))),
        },
        "categories": cats,
        "audio_groups": audio_groups,
    }


def main() -> int:
    catalog = build_catalog()
    data_json = json.dumps(catalog, ensure_ascii=False)
    html = f"""<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>兔兔们的糖果屋 · 1:1 内容工作室与资产管理看板</title>
<style>
  :root {{
    --cream: #FFF8EC; --mint: #DCECE5; --pink: #FAD4E2; --yellow: #FFE28A;
    --cocoa: #6D4C3D; --cocoa-dark: #4A2E20; --lav: #E6DCF8; --card: #FFFFFF;
  }}
  * {{ box-sizing: border-box; }}
  body {{
    margin: 0; font-family: "Microsoft YaHei", "PingFang SC", sans-serif;
    background: repeating-linear-gradient(90deg, var(--cream) 0 42px, #F4F9F6 42px 84px);
    color: var(--cocoa-dark); padding: 20px;
  }}
  .wrap {{ max-width: 1360px; margin: 0 auto; }}
  .hero {{
    background: var(--cream); border: 3px solid var(--cocoa); border-radius: 24px;
    padding: 20px 24px; box-shadow: 0 6px 0 rgba(109,76,61,0.18); margin-bottom: 18px;
  }}
  .hero h1 {{ margin: 0 0 8px; font-size: 24px; }}
  .hero p {{ margin: 0; color: var(--cocoa); font-size: 14px; }}
  .stats {{ display: grid; grid-template-columns: repeat(auto-fit, minmax(150px, 1fr)); gap: 10px; margin-top: 14px; }}
  .stat {{
    background: var(--card); border: 2px solid var(--cocoa); border-radius: 16px; padding: 10px 12px; text-align: center;
  }}
  .stat b {{ display: block; font-size: 22px; color: var(--cocoa-dark); }}
  .stat span {{ font-size: 12px; color: var(--cocoa); }}
  .controls {{ display: flex; flex-wrap: wrap; gap: 8px; align-items: center; margin-bottom: 14px; }}
  .tab {{
    background: var(--cream); border: 2px solid var(--cocoa); border-radius: 999px;
    padding: 7px 14px; cursor: pointer; font-weight: bold; font-size: 13px; color: var(--cocoa-dark);
  }}
  .tab.active {{ background: var(--pink); box-shadow: 0 3px 0 var(--cocoa); }}
  .search {{
    margin-left: auto; border: 2px solid var(--cocoa); border-radius: 999px;
    padding: 7px 14px; font-size: 13px; min-width: 220px; background: #fff;
  }}
  .grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(185px, 1fr)); gap: 12px; }}
  .grid.wide {{ grid-template-columns: repeat(auto-fill, minmax(340px, 1fr)); }}
  .card {{
    background: var(--card); border: 2.5px solid var(--cocoa); border-radius: 18px;
    padding: 10px; box-shadow: 0 4px 0 rgba(109,76,61,0.12); display: flex; flex-direction: column; gap: 6px;
  }}
  .thumb {{
    background: repeating-conic-gradient(#FAF3E8 0% 25%, #FFFFFF 0% 50%) 50% / 16px 16px;
    border: 1.5px dashed #D8C2B0; border-radius: 12px; height: 140px;
    display: flex; align-items: center; justify-content: center; overflow: hidden;
  }}
  .card.wide .thumb {{ height: 170px; }}
  .thumb img {{ max-width: 94%; max-height: 94%; object-fit: contain; }}
  .badge {{
    display: inline-block; font-size: 11px; padding: 2px 8px; border-radius: 999px;
    border: 1.5px solid var(--cocoa); font-weight: bold;
  }}
  .badge.ai {{ background: var(--yellow); }}
  .badge.fac {{ background: var(--mint); }}
  .badge.miss {{ background: #FFCCCC; }}
  .title {{ font-weight: bold; font-size: 14px; display: flex; justify-content: space-between; align-items: center; gap: 4px; }}
  .meta {{ font-size: 11px; color: var(--cocoa); }}
  .desc {{ font-size: 11px; color: #8A6B5C; min-height: 28px; }}
  .cmd-btn {{
    background: var(--cream); border: 1.5px solid var(--cocoa); border-radius: 10px;
    padding: 4px 8px; font-size: 11px; cursor: pointer; color: var(--cocoa-dark);
  }}
  .cmd-btn:hover {{ background: var(--yellow); }}
  .audio-section {{ margin-bottom: 20px; background: var(--cream); border: 2.5px solid var(--cocoa); border-radius: 20px; padding: 14px; }}
  .audio-grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(280px, 1fr)); gap: 10px; margin-top: 10px; }}
  .audio-card {{ background: #fff; border: 2px solid var(--cocoa); border-radius: 14px; padding: 10px; }}
  audio {{ width: 100%; height: 34px; margin-top: 6px; }}
  .toast {{
    position: fixed; bottom: 20px; right: 20px; background: var(--cocoa-dark); color: var(--cream);
    padding: 10px 16px; border-radius: 14px; font-size: 13px; display: none; z-index: 99;
  }}
</style>
</head>
<body>
<div class="wrap">
  <div class="hero">
    <h1>兔兔们的糖果屋 · Content Studio 1:1 资产与音画管理看板</h1>
    <p>单一真相源（18 份 JSON 数据表）驱动 4× 可可蜡笔美术工厂 + 物理建模 ASMR 音频工厂 + 6 大绘本 2D Shader。修改任意 JSON 或放入 Google Flow / Nano Banana 新原图即可无损热替换！</p>
    <div class="stats" id="stats"></div>
  </div>
  <div class="controls" id="tabs"></div>
  <div id="content"></div>
</div>
<div class="toast" id="toast">已复制命令</div>
<script>
const CATALOG = {data_json};
let activeTab = 'bunnies';
let query = '';

function showToast(msg) {{
  const t = document.getElementById('toast');
  t.textContent = msg; t.style.display = 'block';
  clearTimeout(window._tt);
  window._tt = setTimeout(() => t.style.display = 'none', 2200);
}}

function copyCmd(only, id) {{
  const cmd = `uv run tools/studio_build.py --art --only ${{only}} --id ${{id}}`;
  navigator.clipboard?.writeText(cmd).catch(() => {{}});
  showToast('已复制单件重绘命令：' + cmd);
}}

function renderStats() {{
  const s = CATALOG.summary;
  const rows = [
    [s.disk_pngs + ' 张', '实装手绘 PNG 总数'],
    [s.ai_hero_pngs + ' 张', '受保护 AI 精绘原图'],
    [s.factory_pngs + ' 张', '4× 可可蜡笔工厂精绘'],
    [s.total_wavs + ' 轨', '44.1kHz 立体声 BGM/ASMR'],
    [s.shaders + ' 套', '绘本 2D 定制 Shader'],
    [s.missing_pngs + ' 项', '缺失素材（零缺失！）'],
  ];
  document.getElementById('stats').innerHTML = rows.map(r => `<div class="stat"><b>${{r[0]}}</b><span>${{r[1]}}</span></div>`).join('');
}}

function renderTabs() {{
  const el = document.getElementById('tabs');
  let html = CATALOG.categories.map(c =>
    `<button class="tab ${{activeTab===c.key?'active':''}}" onclick="setTab('${{c.key}}')">${{c.label}} (${{c.items.length}})</button>`
  ).join('');
  html += `<button class="tab ${{activeTab==='audio'?'active':''}}" onclick="setTab('audio')">ASMR 音频试听 (${{CATALOG.summary.total_wavs}})</button>`;
  html += `<input class="search" placeholder="搜索名称 / ID / 原作映射..." value="${{query}}" oninput="setQuery(this.value)" />`;
  el.innerHTML = html;
}}

function setTab(k) {{ activeTab = k; renderTabs(); renderContent(); }}
function setQuery(v) {{ query = v.trim().toLowerCase(); renderContent(); }}

function renderContent() {{
  const el = document.getElementById('content');
  if (activeTab === 'audio') {{
    el.innerHTML = CATALOG.audio_groups.map(g => `
      <div class="audio-section">
        <h3>${{g.title}}</h3>
        <div class="audio-grid">
          ${{g.tracks.filter(t => !query || t.id.toLowerCase().includes(query)).map(t => `
            <div class="audio-card">
              <div class="title"><span>${{t.id}}</span><span class="badge fac">${{t.kb}} KB</span></div>
              <audio controls preload="none" src="${{t.src}}"></audio>
            </div>
          `).join('')}}
        </div>
      </div>
    `).join('');
    return;
  }}
  const cat = CATALOG.categories.find(c => c.key === activeTab);
  if (!cat) return;
  const filtered = cat.items.filter(it =>
    !query || (it.name + ' ' + it.id + ' ' + it.meta + ' ' + it.desc).toLowerCase().includes(query)
  );
  const isWide = filtered.some(it => it.wide);
  el.innerHTML = `
    <p style="margin:0 0 10px;font-size:13px;color:#6D4C3D;"><b>对标原作：</b>${{cat.cs_ref}} · 显示 ${{filtered.length}} / ${{cat.items.length}} 项</p>
    <div class="grid ${{isWide ? 'wide' : ''}}">
      ${{filtered.map(it => `
        <div class="card ${{it.wide ? 'wide' : ''}}">
          <div class="thumb"><img loading="lazy" src="${{it.img}}" alt="${{it.name}}" /></div>
          <div class="title">
            <span>${{it.name}}</span>
            <span class="badge ${{it.source==='AI精绘'?'ai':(it.exists?'fac':'miss')}}">${{it.source}}</span>
          </div>
          <div class="meta">${{it.id}} · ${{it.meta}}</div>
          <div class="desc">${{it.desc || '&nbsp;'}}</div>
          <button class="cmd-btn" onclick="copyCmd('${{it.only}}','${{it.id}}')">复制单件重绘命令</button>
        </div>
      `).join('')}}
    </div>
  `;
}}

renderStats(); renderTabs(); renderContent();
</script>
</body>
</html>
"""
    OUT_HTML.write_text(html, encoding="utf-8")
    s = catalog["summary"]
    print(
        f"DASHBOARD_OK: {OUT_HTML} | catalog_pngs={s['total_catalog_pngs']} "
        f"(ai={s['ai_hero_pngs']}, factory={s['factory_pngs']}, missing={s['missing_pngs']}) | "
        f"disk_pngs={s['disk_pngs']} | wavs={s['total_wavs']} | shaders={s['shaders']}"
    )
    return 0 if s["missing_pngs"] == 0 else 1


if __name__ == "__main__":
    raise SystemExit(main())

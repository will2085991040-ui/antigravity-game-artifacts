# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""
Candy Bunny Tower — Unified Content Studio Master CLI (tools/studio_build.py)
Manage 1:1 Cats & Soup + Potions & Spells parity data, 4x Kawaii Crayon Art Factory,
Physical-Model ASMR & Felt-Piano Audio Studio, Godot Mipmaps, Economy Simulator,
and Interactive HTML5 Asset Manager Dashboard from ONE single command!

Usage examples:
  python tools/studio_build.py --validate --dashboard
  python tools/studio_build.py --art --only bunnies --id caramel_pudding
  python tools/studio_build.py --art --mipmaps --dashboard
  python tools/studio_build.py --audio
  python tools/studio_build.py --sim
  python tools/studio_build.py --all
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"
ART_DIR = ROOT / "assets" / "art"
AUDIO_DIR = ROOT / "assets" / "audio"
TOOLS_DIR = ROOT / "tools"

GODOT_BIN = Path(r"C:\Users\mine\AppData\Local\Programs\Godot\Godot_v4.7.2-stable_win64_console.exe")
UV_BIN = Path(r"C:\Users\mine\.local\bin\uv.exe")


def _env_with_proxy() -> dict[str, str]:
    env = os.environ.copy()
    env.setdefault("HTTP_PROXY", "http://127.0.0.1:7890")
    env.setdefault("HTTPS_PROXY", "http://127.0.0.1:7890")
    return env


def validate_data() -> bool:
    print("=== [1] Validating 18 JSON Data Tables & 1:1 Parity Counts ===")
    json_files = sorted(DATA_DIR.glob("*.json"))
    if len(json_files) != 18:
        print(f"WARN: Expected 18 JSON files, found {len(json_files)}")

    loaded: dict[str, dict] = {}
    ok = True
    for jf in json_files:
        try:
            loaded[jf.name] = json.loads(jf.read_text(encoding="utf-8"))
        except Exception as exc:
            print(f"ERROR: Invalid JSON in {jf.name}: {exc}")
            ok = False

    if not ok:
        return False

    st = loaded["stations.json"]
    n_master = len(st.get("master_stations", []))
    n_ing = len(st.get("ingredient_stations", []))
    n_floors = len(st.get("floors", []))
    n_candies = sum(len(s.get("candies", [])) for s in st.get("master_stations", []) + st.get("ingredient_stations", []))
    n_rest = len(loaded["rest_stations.json"].get("rest_stations", []))
    n_breeds = len(loaded["bunnies.json"].get("breeds", []))
    n_fish = len(loaded["fish_aquarium.json"].get("fish", []))
    n_pets = len(loaded["pets_friends.json"].get("pets", []))
    n_costumes = len(loaded["costumes.json"].get("pieces", []))
    n_sets = len(loaded["costumes.json"].get("sets", []))
    n_furn = len(loaded["furniture.json"].get("items", []))
    n_coll = len(loaded["collectibles.json"].get("items", []))
    n_events = len(loaded["events.json"].get("events", []))
    n_tarot = len(loaded["tarot_22.json"].get("cards", []))

    n_pngs = len(list(ART_DIR.rglob("*.png")))
    n_wavs = len(list(AUDIO_DIR.rglob("*.wav")))

    # Uniqueness checks on primary IDs
    checks = [
        ("stations", [x["id"] for x in st.get("master_stations", []) + st.get("ingredient_stations", [])]),
        ("rest_stations", [x["id"] for x in loaded["rest_stations.json"].get("rest_stations", [])]),
        ("breeds", [x["id"] for x in loaded["bunnies.json"].get("breeds", [])]),
        ("fish", [x["id"] for x in loaded["fish_aquarium.json"].get("fish", [])]),
        ("pets", [x["id"] for x in loaded["pets_friends.json"].get("pets", [])]),
        ("costumes", [x["id"] for x in loaded["costumes.json"].get("pieces", [])]),
    ]
    for label, ids in checks:
        if len(ids) != len(set(ids)):
            print(f"ERROR: Duplicate IDs detected in {label}!")
            ok = False

    print(
        f"  JSONs={len(json_files)} | Stations={n_master}+{n_ing} ({n_master + n_ing}) | "
        f"Candies={n_candies} | Floors={n_floors} | Rest={n_rest}"
    )
    print(
        f"  Breeds={n_breeds} | Fish={n_fish} | Pets={n_pets} | "
        f"Costumes={n_costumes} ({n_sets} sets) | Furniture={n_furn} | Collectibles={n_coll} | Events={n_events} | Tarot={n_tarot}"
    )
    print(f"  Assets on Disk: {n_pngs} PNG sprites | {n_wavs} Stereo WAV audio tracks")
    return ok


def run_art(only: str, item_id: str | None, force_ai: bool) -> bool:
    print(f"=== [2] Running 4x Kawaii Crayon Art Factory (only={only}, id={item_id or 'ALL'}) ===")
    cmd = [str(UV_BIN), "run", str(TOOLS_DIR / "kawaii_art_factory.py"), "--only", only]
    if item_id:
        cmd.extend(["--id", item_id])
    if force_ai:
        cmd.append("--force-overwrite-ai")
    res = subprocess.run(cmd, env=_env_with_proxy(), cwd=str(ROOT))
    return res.returncode == 0


def run_audio() -> bool:
    print("=== [3] Running Physical-Model ASMR & Felt-Piano Audio Studio ===")
    cmd = [str(UV_BIN), "run", str(TOOLS_DIR / "asmr_audio_studio.py")]
    res = subprocess.run(cmd, env=_env_with_proxy(), cwd=str(ROOT))
    return res.returncode == 0


def run_sim() -> bool:
    print("=== [4] Running 30-Day Economy Progression Simulator ===")
    cmd = [sys.executable, "-B", str(TOOLS_DIR / "economy_simulator.py")]
    res = subprocess.run(cmd, cwd=str(ROOT))
    return res.returncode == 0


def run_mipmaps_and_import() -> bool:
    print("=== [5] Enabling Mipmaps & Importing All Assets in Godot 4.7.2 ===")
    if not GODOT_BIN.exists():
        print(f"ERROR: Godot console executable not found at {GODOT_BIN}")
        return False
    r1 = subprocess.run([str(GODOT_BIN), "--headless", "--path", str(ROOT), "--import", "--quit"])
    if r1.returncode != 0:
        return False
    updated = 0
    for imp in ART_DIR.rglob("*.png.import"):
        txt = imp.read_text(encoding="utf-8", errors="ignore")
        if "mipmaps/generate=false" in txt:
            imp.write_text(txt.replace("mipmaps/generate=false", "mipmaps/generate=true"), encoding="utf-8")
            updated += 1
    print(f"  Updated mipmaps/generate=true on {updated} .png.import files")
    if updated > 0:
        r2 = subprocess.run([str(GODOT_BIN), "--headless", "--path", str(ROOT), "--import", "--quit"])
        return r2.returncode == 0
    return True


def run_dashboard() -> bool:
    print("=== [6] Generating Interactive Content Studio Dashboard ===")
    cmd = [sys.executable, "-B", str(TOOLS_DIR / "studio_dashboard_gen.py")]
    res = subprocess.run(cmd, cwd=str(ROOT))
    return res.returncode == 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Candy Bunny Tower Unified Content Studio CLI")
    parser.add_argument("--validate", action="store_true", help="Validate all 18 data JSONs & asset counts")
    parser.add_argument("--art", action="store_true", help="Run kawaii_art_factory.py")
    parser.add_argument("--only", default="all", help="Subset for --art (bunnies|stations|rest|candies|floors|fish|pets|costumes|furniture|collectibles|events|frames|ui|all)")
    parser.add_argument("--id", default=None, help="Single item ID to regenerate cleanly in <1s")
    parser.add_argument("--force-overwrite-ai", action="store_true", help="Allow overwriting protected AI hero PNGs")
    parser.add_argument("--audio", action="store_true", help="Run asmr_audio_studio.py")
    parser.add_argument("--sim", action="store_true", help="Run 30-day economy_simulator.py")
    parser.add_argument("--mipmaps", action="store_true", help="Enable mipmaps on all art .png.import & reimport in Godot")
    parser.add_argument("--dashboard", action="store_true", help="Regenerate tools/studio_dashboard.html")
    parser.add_argument("--all", action="store_true", help="Run validate + art + mipmaps + sim + dashboard")
    args = parser.parse_args()

    if not any([args.validate, args.art, args.audio, args.sim, args.mipmaps, args.dashboard, args.all]):
        args.validate = True
        args.dashboard = True

    steps_ok = True
    if args.validate or args.all:
        steps_ok = validate_data() and steps_ok
    if args.art or args.all:
        steps_ok = run_art(args.only, args.id, args.force_overwrite_ai) and steps_ok
    if args.audio:
        steps_ok = run_audio() and steps_ok
    if args.mipmaps or args.all:
        steps_ok = run_mipmaps_and_import() and steps_ok
    if args.sim or args.all:
        steps_ok = run_sim() and steps_ok
    if args.dashboard or args.all:
        steps_ok = run_dashboard() and steps_ok

    print("STUDIO_BUILD_RESULT:", "OK" if steps_ok else "FAILED")
    return 0 if steps_ok else 1


if __name__ == "__main__":
    raise SystemExit(main())

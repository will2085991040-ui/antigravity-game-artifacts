# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow>=10.0.0"]
# ///
"""
Flood-fill Chroma-Key Sprite Processor & Sticker Resizer for Candy Bunny Tower.
Removes ONLY border-connected vivid chroma green (#00FF00) so interior mint/pastel greens
(e.g., Cinnamoroll mint ribbons, mint gummy molds) remain 100% untouched!
Also applies gentle edge despill and tight-crops with clean square padding.
"""
from __future__ import annotations

from collections import deque
from pathlib import Path
from PIL import Image, ImageFilter


def is_chroma_green(r: int, g: int, b: int) -> bool:
    # Vivid chroma-key green: strong green dominance over red and blue
    return g > 115 and (g - max(r, b)) > 48 and r < 175 and b < 175


def is_soft_green_edge(r: int, g: int, b: int) -> bool:
    return g > 90 and (g - max(r, b)) > 22


def is_interior_neon_chroma(r: int, g: int, b: int) -> bool:
    # Unmistakable trapped neon chroma-key #00FF00 interior hole (safe for pastel mint & foliage)
    return g > 195 and (g - max(r, b)) > 105 and r < 135 and b < 135


def is_interior_chroma_grow(r: int, g: int, b: int) -> bool:
    return g > 140 and (g - max(r, b)) > 62 and r < 155 and b < 155


def remove_chroma_bg(img: Image.Image, target_size: int = 384) -> tuple[Image.Image, int]:
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()

    visited = bytearray(w * h)
    mask = bytearray(w * h)  # 1 = background
    q: deque[tuple[int, int]] = deque()

    # Seed flood-fill strictly from image perimeter
    for x in range(w):
        for y in (0, h - 1):
            idx = y * w + x
            if not visited[idx]:
                r, g, b, _ = px[x, y]
                if is_chroma_green(r, g, b):
                    visited[idx] = 1
                    mask[idx] = 1
                    q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            idx = y * w + x
            if not visited[idx]:
                r, g, b, _ = px[x, y]
                if is_chroma_green(r, g, b):
                    visited[idx] = 1
                    mask[idx] = 1
                    q.append((x, y))

    # BFS 4-connected flood fill through perimeter chroma green region
    while q:
        cx, cy = q.popleft()
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                nidx = ny * w + nx
                if not visited[nidx]:
                    r, g, b, _ = px[nx, ny]
                    if is_chroma_green(r, g, b):
                        visited[nidx] = 1
                        mask[nidx] = 1
                        q.append((nx, ny))

    # Pass 2: Catch trapped interior neon chroma-key holes (e.g. under awnings or handles)
    interior_q: deque[tuple[int, int]] = deque()
    interior_keyed = 0
    for y in range(1, h - 1):
        row = y * w
        for x in range(1, w - 1):
            idx = row + x
            if not visited[idx]:
                r, g, b, _ = px[x, y]
                if is_interior_neon_chroma(r, g, b):
                    visited[idx] = 1
                    mask[idx] = 1
                    interior_keyed += 1
                    interior_q.append((x, y))

    while interior_q:
        cx, cy = interior_q.popleft()
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                nidx = ny * w + nx
                if not visited[nidx]:
                    r, g, b, _ = px[nx, ny]
                    if is_interior_chroma_grow(r, g, b):
                        visited[nidx] = 1
                        mask[nidx] = 1
                        interior_keyed += 1
                        interior_q.append((nx, ny))

    # Soft 2-pixel fringe removal + green despill around cut boundary
    fringe = bytearray(w * h)
    for y in range(h):
        row = y * w
        for x in range(w):
            idx = row + x
            if mask[idx]:
                px[x, y] = (0, 0, 0, 0)
                continue
            # Check if adjacent to background
            near_bg = False
            for dx in (-2, -1, 0, 1, 2):
                for dy in (-2, -1, 0, 1, 2):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and mask[ny * w + nx]:
                        near_bg = True
                        break
                if near_bg:
                    break
            if near_bg:
                fringe[idx] = 1

    for y in range(h):
        row = y * w
        for x in range(w):
            if fringe[row + x]:
                r, g, b, a = px[x, y]
                if is_soft_green_edge(r, g, b):
                    # Attenuate green spill & feather alpha cleanly
                    excess = g - max(r, b)
                    new_g = min(g, max(r, b) + 6)
                    new_a = max(0, min(255, int(255 - excess * 5.2)))
                    if new_a < 28:
                        px[x, y] = (0, 0, 0, 0)
                    else:
                        px[x, y] = (r, new_g, b, new_a)

    # Tight crop to non-transparent bounding box with 6% clean margin
    bbox = rgba.getbbox()
    if bbox:
        cropped = rgba.crop(bbox)
    else:
        cropped = rgba

    cw, ch = cropped.size
    side = int(max(cw, ch) * 1.08)
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    canvas.paste(cropped, ((side - cw) // 2, (side - ch) // 2), cropped)
    return canvas.resize((target_size, target_size), Image.Resampling.LANCZOS), interior_keyed


def process_background(img: Image.Image, target_w: int, target_h: int) -> Image.Image:
    rgb = img.convert("RGB")
    iw, ih = rgb.size
    target_ratio = target_w / target_h
    cur_ratio = iw / ih
    if cur_ratio > target_ratio:
        new_w = int(ih * target_ratio)
        left = (iw - new_w) // 2
        rgb = rgb.crop((left, 0, left + new_w, ih))
    else:
        new_h = int(iw / target_ratio)
        top = (ih - new_h) // 2
        rgb = rgb.crop((0, top, iw, top + new_h))
    return rgb.resize((target_w, target_h), Image.Resampling.LANCZOS)


def main() -> None:
    brain = Path(r"C:\Users\mine\.gemini\antigravity\brain\54e31417-27b6-497d-a777-46cab5e92abf")
    art = Path(r"C:\Users\mine\.gemini\antigravity\scratch\candy-bunny-tower\assets\art")

    sprite_jobs = [
        ("lop_cinnamoroll_*.jpg", art / "bunnies" / "lop_cinnamoroll.png", 384),
        ("lop_cream_*.jpg", art / "bunnies" / "lop_cream.png", 384),
        ("strawberry_cream_*.jpg", art / "bunnies" / "strawberry_cream.png", 384),
        ("master_hard_candy_*.jpg", art / "stations" / "master_hard_candy.png", 384),
        ("master_gummy_*.jpg", art / "stations" / "master_gummy.png", 384),
        ("master_chocolate_*.jpg", art / "stations" / "master_chocolate.png", 384),
        ("ing_apple_*.jpg", art / "stations" / "ing_apple.png", 384),
        ("sugar_jar_fairy_*.jpg", art / "events" / "sugar_jar_fairy.png", 320),
        ("cloud_balloon_bunny_*.jpg", art / "events" / "cloud_balloon_bunny.png", 320),
        ("piggy_bank_*.jpg", art / "tower" / "piggy_bank.png", 320),
        ("arcade_candy_console_1796526136804.jpg", art / "furniture" / "arcade_candy_console.png", 384),
        # v3.0 Cats & Soup Parity Art Pack (Rest Facilities, Mini-Pets, Helpers, Rain Sprite)
        ("rest_cotton_tree_*.jpg", art / "rest" / "rest_cotton_tree.png", 384),
        ("rest_trampoline_*.jpg", art / "rest" / "rest_trampoline.png", 384),
        ("rest_hot_spring_*.jpg", art / "rest" / "rest_hot_spring.png", 384),
        ("rest_piano_*.jpg", art / "rest" / "rest_piano.png", 384),
        ("pet_sugar_hedgehog_*.jpg", art / "pets" / "pet_sugar_hedgehog.png", 256),
        ("pet_mochi_duckling_*.jpg", art / "pets" / "pet_mochi_duckling.png", 256),
        ("helper_choco_mole_*.jpg", art / "helpers" / "helper_choco_mole.png", 320),
        ("event_rain_dew_frog_*.jpg", art / "events" / "event_rain_dew_frog.png", 320),
    ]

    bg_jobs = [
        ("floor_1_candy_room_*.jpg", art / "floors" / "floor_1.png", 720, 360),
        ("ground_garden_meadow_*.jpg", art / "tower" / "ground_garden.png", 720, 300),
    ]

    for pattern, dest, size in sprite_jobs:
        matches = sorted(brain.glob(pattern))
        if not matches:
            print(f"SKIP missing: {pattern}")
            continue
        src = matches[-1]
        dest.parent.mkdir(parents=True, exist_ok=True)
        out_img, interior_n = remove_chroma_bg(Image.open(src), size)
        out_img.save(dest, "PNG", optimize=True)
        print(f"OK sprite: {src.name} -> {dest.relative_to(art)} ({dest.stat().st_size // 1024} KB, interior_keyed={interior_n})")

    for pattern, dest, tw, th in bg_jobs:
        matches = sorted(brain.glob(pattern))
        if not matches:
            print(f"SKIP missing: {pattern}")
            continue
        src = matches[-1]
        dest.parent.mkdir(parents=True, exist_ok=True)
        out_img = process_background(Image.open(src), tw, th)
        out_img.save(dest, "PNG", optimize=True)
        print(f"OK bg:     {src.name} -> {dest.relative_to(art)} ({dest.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()

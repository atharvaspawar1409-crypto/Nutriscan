"""OCR accuracy benchmark on synthetic label photos.

Renders realistic ingredient lists with Windows fonts, applies camera-like damage (small
print, blur, tilt, perspective, uneven light, glare, noise, JPEG, curved packs, light text
on dark), runs the real OCR pipeline and reports word accuracy and time.

    .venv\\Scripts\\python.exe tools\\ocr_benchmark.py            # full run
    .venv\\Scripts\\python.exe tools\\ocr_benchmark.py --quick    # every 3rd case
"""

from __future__ import annotations

import argparse
import os
import difflib
import random
import re
import statistics
import sys
import textwrap
import time
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

os.environ.setdefault("OMP_THREAD_LIMIT", "1")  # time it like a small one-core server
sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

from app.services.image_preprocessing import preprocess  # noqa: E402
from app.services.ingredient_parser import normalize_text  # noqa: E402
from app.services.ocr_service import configure_tesseract, detect_orientation, extract_text  # noqa: E402

FONTS = Path("C:/Windows/Fonts")
FONT_FILES = ["arial.ttf", "ARIALN.TTF", "calibri.ttf", "FRAMDCN.TTF", "bahnschrift.ttf", "arialbd.ttf", "tahoma.ttf"]

TEXTS = [
    "INGREDIENTS: Wheat Flour (Atta) (62%), Sugar, Edible Vegetable Oil (Palm), Invert Syrup, Milk Solids (2%), "
    "Leavening Agents [INS 503(ii), INS 500(ii)], Iodised Salt, Emulsifier (INS 322 from Soya), Dough Conditioner "
    "(INS 223). CONTAINS WHEAT, MILK AND SOY. MAY CONTAIN TRACES OF NUTS.",
    "Ingredients: Corn Grits (90%), Sugar, Malt Extract, Iodised Salt, Vitamins, Minerals, Antioxidant (INS 320). "
    "Allergen information: Contains Barley. May contain Wheat, Milk and Soy.",
    "INGREDIENTS: Potato, Edible Vegetable Oil (Palmolein, Rice Bran Oil), Seasoning (Sugar, Iodised Salt, Spices "
    "and Condiments (Onion Powder, Chilli Powder, Garlic Powder), Tomato Powder, Milk Solids, Flavour Enhancers "
    "(INS 627, INS 631), Acidity Regulator (INS 330)).",
    "Ingredients: Refined Wheat Flour (Maida), Edible Vegetable Oil (Palm Oil), Salt, Wheat Gluten, Mineral "
    "(Calcium Carbonate), Guar Gum, Thickener (INS 412), Tastemaker: Mixed Spices (Coriander, Chilli, Turmeric, "
    "Cumin, Aniseed, Black Pepper), Sugar, Hydrolysed Groundnut Protein, Onion Powder, Garlic Powder.",
    "INGREDIENTS: Sugar, Cocoa Butter, Milk Solids (21%), Cocoa Solids, Emulsifiers (Soya Lecithin, INS 476), "
    "Hazelnuts (5%), Artificial Flavouring Substances (Vanilla). Contains milk, soy and tree nuts.",
    "Ingredients: Gram Flour (Besan), Edible Vegetable Oil (Cottonseed Oil), Peanuts (12%), Moth Bean Flour, "
    "Iodised Salt, Red Chilli Powder, Black Salt, Turmeric Powder, Mango Powder, Asafoetida, Citric Acid.",
    "INGREDIENTS: Toned Milk, Sugar, Cocoa Powder (1.5%), Stabilizers (INS 407, INS 415), Permitted Synthetic "
    "Food Colour (INS 150d). Allergen: Contains Milk. Manufactured in a facility that also processes Egg and Sesame.",
    "Ingredients: Rolled Oats (85%), Almonds (5%), Raisins, Honey, Sunflower Seeds, Pumpkin Seeds, Flax Seeds, "
    "Cinnamon Powder, Natural Vanilla Extract. May contain traces of peanuts, sesame and gluten.",
]

# Held-out labels: never used while tuning. They include brand names and uncommon words that
# are not in the correction vocabulary, to check the spell-checker doesn't damage them.
HOLDOUT_TEXTS = [
    "Ingredients: Tepary Bean Flour (40%), Edible Vegetable Oil (Rice Bran Oil), Gram Flour, Iodised Salt, "
    "Kachri Powder, Black Pepper, Ajwain, Nutmeg. Marketed by Bikanervala Foods. Contains: May contain Peanuts.",
    "INGREDIENTS: Quinoa Puffs (35%), Jowar, Ragi Flour, Jaggery Syrup, Cold Pressed Groundnut Oil, Pink Himalayan "
    "Salt, Moringa Leaf Powder, Rosemary Extract (Antioxidant). Allergen Advice: Contains Groundnut.",
    "Ingredients: Carbonated Water, Sugar, Acidity Regulator (338), Caffeine, Natural Colour (150d), Flavours "
    "(Natural Flavouring Substances). Not recommended for children, pregnant or lactating women.",
    "INGREDIENTS: Semolina (Durum Wheat), Water, Free Range Egg (12%), Spinach Puree, Sea Salt, Turmeric. "
    "Allergy Advice: For allergens, see ingredients in bold. Made in a factory that handles Mustard and Celery.",
    "Ingredients: Basmati Rice (55%), Dehydrated Vegetables (Carrot, Beans, Peas), Ghee (Milk), Cashew Nuts, "
    "Whole Spices (Bay Leaf, Star Anise, Mace), Kasuri Methi, Saffron. Best before 9 months from manufacture.",
    "INGREDIENTS: Whey Protein Concentrate (Milk), Maltodextrin, Cocoa Powder, Inulin, Xanthan Gum, Sucralose, "
    "Acesulfame Potassium, Ashwagandha Extract, Digestive Enzyme Blend (Papain, Bromelain), Shilajit.",
    "Ingredients: Sorghum, Pearl Millet, Finger Millet, Foxtail Millet, Barnyard Millet, Kodo Millet, Little "
    "Millet, Proso Millet. Processed in a unit that also handles Sesame, Soybean and Tree Nuts.",
    "INGREDIENTS: Coconut Milk (60%), Water, Thickener (Guar Gum), Emulsifier (Polysorbate 60), Stabiliser "
    "(Sodium Carboxymethyl Cellulose). Product of Sri Lanka. Imported and packed by Tropicana Traders.",
]


def words(text: str) -> list[str]:
    return re.findall(r"[a-z0-9]+", text.lower())


def word_accuracy(truth: str, got: str) -> float:
    t, g = words(truth), words(got)
    if not t:
        return 0.0
    sm = difflib.SequenceMatcher(a=t, b=g, autojunk=False)
    matched = sum(b.size for b in sm.get_matching_blocks())
    # Penalise garbage too: F1 of matched words
    precision = matched / len(g) if g else 0.0
    recall = matched / len(t)
    return 0.0 if matched == 0 else 2 * precision * recall / (precision + recall)


def render(text: str, font_file: str, cap_px: int, rng: random.Random, dark: bool) -> np.ndarray:
    font = ImageFont.truetype(str(FONTS / font_file), size=int(cap_px * 1.45))
    chars = rng.choice([38, 48, 60])
    lines = textwrap.wrap(text, chars)
    asc, desc = font.getmetrics()
    lh = int((asc + desc) * rng.uniform(1.05, 1.25))
    width = int(max(font.getlength(line) for line in lines)) + 2 * cap_px * 2
    height = lh * len(lines) + 4 * cap_px
    if dark:
        bg, fg = (rng.randint(20, 70), rng.randint(20, 70), rng.randint(60, 120)), (245, 245, 235)
    else:
        bg = rng.choice([(255, 255, 255), (250, 245, 225), (235, 245, 250), (255, 236, 200), (230, 240, 225)])
        fg = rng.choice([(0, 0, 0), (30, 30, 30), (60, 40, 30), (20, 30, 90)])
    img = Image.new("RGB", (width, height), bg)
    draw = ImageDraw.Draw(img)
    y = 2 * cap_px
    for line in lines:
        draw.text((2 * cap_px, y), line, font=font, fill=fg)
        y += lh
    return cv2.cvtColor(np.array(img), cv2.COLOR_RGB2BGR)


def place_in_photo(label: np.ndarray, rng: random.Random, fill: float) -> np.ndarray:
    """Put the label on a bigger busy background so it fills `fill` of the photo width."""
    h, w = label.shape[:2]
    W = int(w / fill)
    H = max(int(h / fill), int(W * 1.33))
    bg = np.full((H, W, 3), rng.choice([(40, 120, 200), (200, 60, 40), (240, 240, 240), (30, 160, 90)]), np.uint8)
    noise = np.random.default_rng(rng.randint(0, 10**6)).integers(0, 40, (H, W, 1), dtype=np.uint8)
    bg = cv2.add(bg, np.repeat(noise, 3, axis=2))
    for _ in range(6):  # decorative clutter: shapes and big words
        cv2.circle(bg, (rng.randint(0, W), rng.randint(0, H)), rng.randint(W // 20, W // 6),
                   (rng.randint(0, 255), rng.randint(0, 255), rng.randint(0, 255)), -1)
    cv2.putText(bg, rng.choice(["CRUNCHY", "NEW!", "Classic", "FAMILY PACK"]), (W // 10, H // 8),
                cv2.FONT_HERSHEY_DUPLEX, W / 500, (255, 255, 255), max(2, W // 300))
    x, y = (W - w) // 2, (H - h) // 2
    bg[y:y + h, x:x + w] = label
    return bg


def rotate(img: np.ndarray, angle: float) -> np.ndarray:
    h, w = img.shape[:2]
    m = cv2.getRotationMatrix2D((w / 2, h / 2), angle, 1.0)
    return cv2.warpAffine(img, m, (w, h), flags=cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)


def perspective(img: np.ndarray, rng: random.Random, amt: float) -> np.ndarray:
    h, w = img.shape[:2]
    d = lambda: rng.uniform(0, amt)  # noqa: E731
    src = np.float32([[0, 0], [w, 0], [w, h], [0, h]])
    dst = np.float32([[w * d(), h * d()], [w * (1 - d()), h * d()], [w * (1 - d()), h * (1 - d())], [w * d(), h * (1 - d())]])
    return cv2.warpPerspective(img, cv2.getPerspectiveTransform(src, dst), (w, h), borderMode=cv2.BORDER_REPLICATE)


def curve(img: np.ndarray, strength: float) -> np.ndarray:
    """Cylinder-like warp: lines bend, like a label on a bottle or a crinkled pouch."""
    h, w = img.shape[:2]
    xs = np.tile(np.arange(w, dtype=np.float32), (h, 1))
    ys = np.tile(np.arange(h, dtype=np.float32)[:, None], (1, w))
    ys = ys + strength * h * np.sin(np.pi * xs / w)[...] * 0.06
    return cv2.remap(img, xs, ys, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)


def lighting(img: np.ndarray, rng: random.Random, glare: bool) -> np.ndarray:
    h, w = img.shape[:2]
    gx = np.linspace(rng.uniform(0.55, 0.8), rng.uniform(1.0, 1.15), w, dtype=np.float32)
    gy = np.linspace(rng.uniform(0.7, 1.0), rng.uniform(0.9, 1.1), h, dtype=np.float32)
    shade = np.outer(gy, gx)
    out = img.astype(np.float32) * shade[..., None]
    if glare:
        cx, cy, r = rng.uniform(0.3, 0.7) * w, rng.uniform(0.3, 0.7) * h, rng.uniform(0.12, 0.25) * w
        yy, xx = np.mgrid[0:h, 0:w]
        spot = np.exp(-(((xx - cx) ** 2 + (yy - cy) ** 2) / (2 * r * r))).astype(np.float32) * 150
        out += spot[..., None]
    return np.clip(out, 0, 255).astype(np.uint8)


def camera(img: np.ndarray, rng: random.Random, blur: float, noise: float, low_contrast: bool) -> np.ndarray:
    out = img
    if low_contrast:
        out = cv2.addWeighted(out, 0.45, np.full_like(out, 140), 0.55, 0)
    if blur > 0:
        out = cv2.GaussianBlur(out, (0, 0), blur)
    if noise > 0:
        n = np.random.default_rng(rng.randint(0, 10**6)).normal(0, noise, out.shape)
        out = np.clip(out.astype(np.float32) + n, 0, 255).astype(np.uint8)
    ok, enc = cv2.imencode(".jpg", out, [cv2.IMWRITE_JPEG_QUALITY, rng.choice([70, 85, 92])])
    return cv2.imdecode(enc, cv2.IMREAD_COLOR)


SCENARIOS = {
    # name: (cap_px range, photo fill or None=cropped, blur, rotation, perspective, curve, light, glare, noise, lowc, dark)
    "clean_crop":     ((14, 22), None, 0.6, 0, 0, 0, False, False, 3, False, False),
    "tiny_print":     ((7, 10), None, 0.7, 0, 0, 0, False, False, 4, False, False),
    "whole_photo":    ((9, 14), 0.45, 1.0, 1.5, 0.03, 0, True, False, 5, False, False),
    "blurry":         ((13, 18), None, 1.8, 0, 0, 0, False, False, 4, False, False),
    "tilted":         ((12, 18), None, 0.8, 5.5, 0.05, 0, True, False, 4, False, False),
    "curved_pack":    ((12, 18), None, 0.9, 1.0, 0.02, 1.0, True, False, 5, False, False),
    "glare":          ((12, 18), None, 0.8, 0, 0, 0, True, True, 4, False, False),
    "low_contrast":   ((12, 18), None, 1.0, 0, 0, 0, True, False, 6, True, False),
    "light_on_dark":  ((12, 18), None, 0.8, 1.0, 0, 0, True, False, 5, False, True),
    "big_crop_4k":    ((40, 60), None, 1.6, 1.0, 0.02, 0, True, False, 5, False, False),
}


def make_case(name: str, idx: int, holdout: bool = False) -> tuple[np.ndarray, str]:
    rng = random.Random(f"{name}-{idx}{'-holdout' if holdout else ''}")
    caps, fill, blur, rot, persp, curv, light, glare, noise, lowc, dark = SCENARIOS[name]
    text = (HOLDOUT_TEXTS if holdout else TEXTS)[idx % len(TEXTS)]
    img = render(text, rng.choice(FONT_FILES), rng.randint(*caps), rng, dark)
    if fill:
        img = place_in_photo(img, rng, fill)
    if rot:
        img = rotate(img, rng.uniform(-rot, rot))
    if persp:
        img = perspective(img, rng, persp)
    if curv:
        img = curve(img, rng.choice([-1, 1]) * curv)
    if light:
        img = lighting(img, rng, glare)
    img = camera(img, rng, blur * rng.uniform(0.8, 1.2), noise, lowc)
    return img, text


def run_pipeline(img: np.ndarray) -> str:
    pre = preprocess(img, orientation_detector=detect_orientation)
    return extract_text(pre).text


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--quick", action="store_true")
    ap.add_argument("--per", type=int, default=8, help="cases per scenario")
    ap.add_argument("--save", help="folder to save the generated images")
    ap.add_argument("--only", help="comma-separated scenario names")
    ap.add_argument("--holdout", action="store_true", help="use the held-out labels")
    args = ap.parse_args()
    configure_tesseract()
    names = args.only.split(",") if args.only else list(SCENARIOS)
    rows = []
    total_t = 0.0
    for name in names:
        accs, norm_accs, times = [], [], []
        for i in range(args.per):
            if args.quick and i % 2:
                continue
            img, truth = make_case(name, i, args.holdout)
            if args.save:
                Path(args.save).mkdir(parents=True, exist_ok=True)
                cv2.imwrite(str(Path(args.save) / f"{name}_{i}.jpg"), img)
            t0 = time.perf_counter()
            try:
                got = run_pipeline(img)
            except Exception as exc:  # noqa: BLE001
                got = ""
                print(f"  {name}_{i}: {type(exc).__name__}: {exc}")
            dt = time.perf_counter() - t0
            accs.append(word_accuracy(truth, got))
            norm_accs.append(word_accuracy(normalize_text(truth), normalize_text(got)))
            times.append(dt)
        total_t += sum(times)
        rows.append((name, statistics.mean(accs), statistics.mean(norm_accs), statistics.mean(times)))
        print(f"{name:14s} raw {rows[-1][1]*100:5.1f}%  cleaned {rows[-1][2]*100:5.1f}%  {rows[-1][3]:5.2f}s", flush=True)
    print(f"{'OVERALL':14s} raw {statistics.mean(r[1] for r in rows)*100:5.1f}%  cleaned "
          f"{statistics.mean(r[2] for r in rows)*100:5.1f}%  total {total_t:.1f}s")


if __name__ == "__main__":
    main()

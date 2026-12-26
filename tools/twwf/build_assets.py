"""Build Tier 3 (MS-ADPCM WAV music) and Tiers 2/4 (archival JPG screens & popups).

Zero AI media. Converts only verified CC BY 4.0 music and PD / standalone CC BY-SA
archival photographs from reel/work/media/raw/ into game-ready outputs under
reel/work/media/out/ and writes out/SHIP_MANIFEST.csv.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import subprocess
from pathlib import Path

from PIL import Image, ImageEnhance, ImageOps

DEFAULT_MEDIA_DIR = Path.home() / "Tali/AI/GreatWar/reel/work/media"

MUSIC_SPECS = (
    ("out/Data/Audio/Music/V2_Menu_Desperation.wav", "raw/audio/ScottBuckley_Desperation.mp3", 0.0, 130.9, 3.5, -17.0),
    ("out/Data/Audio/Music/V2_Strat_Katabasis_I.wav", "raw/audio/ScottBuckley_Katabasis_I.mp3", 0.0, 165.0, 5.0, -17.5),
    (
        "out/Data/Audio/Music/V2_PreBattle_Prepare_for_War.wav",
        "raw/audio/AlexanderNakarada_Prepare_for_War.mp3",
        0.0,
        150.0,
        4.5,
        -16.5,
    ),
    ("out/Data/Audio/Music/V2_Battle_Juggernaut.wav", "raw/audio/ScottBuckley_Juggernaut.mp3", 0.0, 165.0, 4.5, -16.0),
    (
        "out/Data/Audio/Music/V2_Battle_The_Cold_Battle.wav",
        "raw/audio/AlexanderNakarada_The_Cold_Battle.mp3",
        0.0,
        124.5,
        3.5,
        -16.0,
    ),
)

IMAGE_SPECS = (
    (
        "out/Data/Art/Textures/V2_Load_Allies_1916.jpg",
        "raw/photos/IWM_Q1_Somme_Ration_Party_1916.jpg",
        1920,
        1080,
        (0.5, 0.45),
    ),
    (
        "out/Data/Art/Textures/V2_Load_Central_1916.jpg",
        "raw/photos/Bundesarchiv_183-R29825_Stosstrupp_1917.jpg",
        1920,
        1080,
        (0.5, 0.40),
    ),
    (
        "out/Data/Art/Textures/V2_Load_01_Somme_Ration_Party.jpg",
        "raw/photos/IWM_Q1_Somme_Ration_Party_1916.jpg",
        1920,
        1080,
        (0.5, 0.45),
    ),
    (
        "out/Data/Art/Textures/V2_Load_02_Verdun_164e.jpg",
        "raw/photos/Gallica_btv1b6951876f_Verdun_164e_1916.jpg",
        1920,
        1080,
        (0.5, 0.45),
        (0.14, 0.05, 0.18, 0.05),
    ),
    (
        "out/Data/Art/Textures/V2_Load_03_Ypres_Mud.jpg",
        "raw/photos/IWM_Ypres_18pdr_Mud_1917.jpg",
        1920,
        1080,
        (0.5, 0.42),
        (0.0, 0.0, 0.0, 0.08),
    ),
    (
        "out/Data/Art/Textures/V2_Load_04_Cambrai_Tank.jpg",
        "raw/photos/IWM_Q6433_Cambrai_Tank_1917.jpg",
        1920,
        1080,
        (0.5, 0.50),
    ),
    (
        "out/Data/Art/Textures/V2_Load_05_Chateau_Wood.jpg",
        "raw/photos/AWM_E01220_Chateau_Wood_1917.jpg",
        1920,
        1080,
        (0.5, 0.55),
    ),
    (
        "out/Data/Art/Textures/V2_Load_06_Bazentin_Piper.jpg",
        "raw/photos/IWM_Q4012_Bazentin_Bagpiper_1916.jpg",
        1920,
        1080,
        (0.5, 0.35),
    ),
    (
        "out/Data/Art/Textures/V2_Load_07_Douaumont.jpg",
        "raw/photos/BUFA_Fort_Douaumont_1916.jpg",
        1920,
        1080,
        (0.5, 0.50),
    ),
    (
        "out/Data/Art/Textures/V2_Load_08_RFC_SE5a.jpg",
        "raw/photos/IWM_RFC_Albert_Ball_SE5a_1917.jpg",
        1920,
        1080,
        (0.5, 0.35),
    ),
    (
        "out/Data/Art/Textures/V2_Load_09_Stosstrupp.jpg",
        "raw/photos/Bundesarchiv_183-R29825_Stosstrupp_1917.jpg",
        1920,
        1080,
        (0.5, 0.40),
    ),
    (
        "out/Data/Art/Textures/V2_Load_10_German_Soldier.jpg",
        "raw/photos/Bundesarchiv_183-R05148_Soldat_1916.jpg",
        1920,
        1080,
        (0.5, 0.10),
    ),
    (
        "out/Data/Art/Textures/V2_Intro_Allies_1916.jpg",
        "raw/photos/Gallica_btv1b6951876f_Verdun_164e_1916.jpg",
        1024,
        768,
        (0.5, 0.45),
        (0.14, 0.05, 0.18, 0.05),
    ),
    (
        "out/Data/Art/Textures/V2_Intro_Central_1916.jpg",
        "raw/photos/BUFA_Fort_Douaumont_1916.jpg",
        1024,
        768,
        (0.5, 0.50),
    ),
)


def sha256(path: Path) -> str:
    """Compute the hex SHA-256 digest of a file."""
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def build_music(media_dir: Path, *, cpu: int = 0) -> None:
    """Convert CC BY 4.0 music tracks to 44.1 kHz stereo MS-ADPCM WAVs on one CPU core."""
    for out_rel, raw_rel, start_s, dur_s, fade_out, lufs in MUSIC_SPECS:
        src = media_dir / raw_rel
        dst = media_dir / out_rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        af = (
            f"atrim=start={start_s:.2f}:duration={dur_s:.2f},asetpts=PTS-STARTPTS,"
            f"afade=t=in:st=0:d=0.6,afade=t=out:st={max(0.0, dur_s - fade_out):.2f}:d={fade_out:.2f},"
            f"loudnorm=I={lufs:.1f}:TP=-1.5:LRA=11"
        )
        subprocess.run(
            [
                "taskset",
                "-c",
                str(cpu),
                "nice",
                "-n",
                "19",
                "ffmpeg",
                "-y",
                "-v",
                "warning",
                "-threads",
                "1",
                "-filter_threads",
                "1",
                "-filter_complex_threads",
                "1",
                "-i",
                str(src),
                "-af",
                af,
                "-ar",
                "44100",
                "-ac",
                "2",
                "-c:a",
                "adpcm_ms",
                str(dst),
            ],
            check=True,
        )


def apply_archival_plate_grade(img: Image.Image) -> Image.Image:
    """Apply silver-gelatin monochrome framing with subtle ash tint and edge vignette."""
    gray = ImageEnhance.Brightness(ImageEnhance.Contrast(ImageOps.grayscale(img)).enhance(1.10)).enhance(0.94)
    rgb = ImageOps.colorize(gray, black=(14, 13, 12), white=(234, 228, 216))
    gw, gh = 160, 90
    grad = Image.new("L", (gw, gh), 255)
    px = grad.load()
    for y in range(gh):
        ny = (y / (gh - 1) - 0.5) * 2.0
        for x in range(gw):
            nx = (x / (gw - 1) - 0.5) * 2.0
            r2 = nx * nx * 0.72 + ny * ny * 0.95
            px[x, y] = max(115, min(255, int(255 * (1.0 - 0.36 * (r2**1.35)))))
    vign = grad.resize(rgb.size, Image.Resampling.BICUBIC)
    return Image.composite(rgb, Image.new("RGB", rgb.size, (10, 9, 8)), vign)


def build_images(media_dir: Path) -> None:
    """Crop, grade, and save archival loading screens (1920x1080) and Turn-1 popups (1024x768)."""
    for spec in IMAGE_SPECS:
        out_rel, raw_rel, width, height, centering, *rest = spec
        trim = rest[0] if rest else None
        src = media_dir / raw_rel
        dst = media_dir / out_rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        with Image.open(src) as im:
            rgb = im.convert("RGB")
            if trim is not None:
                left, top, right, bottom = trim
                iw, ih = rgb.size
                rgb = rgb.crop((int(iw * left), int(ih * top), int(iw * (1.0 - right)), int(ih * (1.0 - bottom))))
            fitted = ImageOps.fit(rgb, (width, height), method=Image.Resampling.LANCZOS, centering=centering)
            apply_archival_plate_grade(fitted).save(dst, "JPEG", quality=88, optimize=True)


def write_output_manifest(media_dir: Path) -> Path:
    """Write out/SHIP_MANIFEST.csv pinning exact mod paths, byte sizes, and SHA-256 digests."""
    out_root = media_dir / "out"
    ship_csv = out_root / "SHIP_MANIFEST.csv"
    rows = [
        (p.relative_to(out_root).as_posix(), p.stat().st_size, sha256(p))
        for p in sorted(out_root.rglob("*"))
        if p.is_file() and p != ship_csv and p.relative_to(out_root).as_posix().startswith("Data/")
    ]
    with ship_csv.open("w", newline="", encoding="utf-8") as stream:
        writer = csv.writer(stream)
        writer.writerow(["mod_path", "bytes", "sha256"])
        writer.writerows(rows)
    return ship_csv


def main() -> None:
    """CLI entry point for converting Tier 3 music and Tier 2/4 archival images."""
    parser = argparse.ArgumentParser(description="Build Tier 3 WAVs and Tier 2/4 archival JPGs.")
    parser.add_argument("--media-dir", type=Path, default=DEFAULT_MEDIA_DIR)
    parser.add_argument("--cpu", type=int, default=0)
    parser.add_argument("--skip-music", action="store_true")
    parser.add_argument("--skip-images", action="store_true")
    args = parser.parse_args()
    if not args.skip_music:
        build_music(args.media_dir, cpu=args.cpu)
    if not args.skip_images:
        build_images(args.media_dir)
    write_output_manifest(args.media_dir)


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Render every platform icon from scripts/app_icon.svg and app_glyph.svg.

Regenerate after changing the brand mark:

    python3 scripts/generate_app_icons.py

Requires cairosvg and Pillow (already used by scripts/install_linux.sh).
"""

from pathlib import Path
import re

import cairosvg
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
ICON = ROOT / 'scripts/app_icon.svg'
GLYPH = ROOT / 'scripts/app_glyph.svg'


def render(svg: Path, size: int) -> Image.Image:
    import io

    png = cairosvg.svg2png(url=str(svg), output_width=size, output_height=size)
    return Image.open(io.BytesIO(png)).convert('RGBA')


def save(svg: Path, relative: str, size: int) -> None:
    target = ROOT / relative
    target.parent.mkdir(parents=True, exist_ok=True)
    render(svg, size).save(target)
    print(f'{relative} ({size}px)')


def main() -> None:
    save(ICON, 'assets/app_icon.png', 1024)
    save(GLYPH, 'assets/app_glyph.png', 1024)

    for size, folder in [
        (48, 'mipmap-mdpi'),
        (72, 'mipmap-hdpi'),
        (96, 'mipmap-xhdpi'),
        (144, 'mipmap-xxhdpi'),
        (192, 'mipmap-xxxhdpi'),
    ]:
        save(ICON, f'android/app/src/main/res/{folder}/ic_launcher.png', size)

    ios = ROOT / 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
    for path in sorted(ios.glob('Icon-App-*.png')):
        match = re.search(r'Icon-App-(\d+)x\d+@(\d+)x\.png$', path.name)
        if not match:
            continue
        save(ICON, str(path.relative_to(ROOT)), int(match.group(1)) * int(match.group(2)))

    macos = ROOT / 'macos/Runner/Assets.xcassets/AppIcon.appiconset'
    for path in sorted(macos.glob('app_icon_*.png')):
        match = re.search(r'app_icon_(\d+)\.png$', path.name)
        if match:
            save(ICON, str(path.relative_to(ROOT)), int(match.group(1)))

    save(ICON, 'web/favicon.png', 16)
    for name, size in [('Icon-192.png', 192), ('Icon-maskable-192.png', 192),
                       ('Icon-512.png', 512), ('Icon-maskable-512.png', 512)]:
        save(ICON, f'web/icons/{name}', size)

    ico = ROOT / 'windows/runner/resources/app_icon.ico'
    render(ICON, 256).save(ico, sizes=[(16, 16), (32, 32), (48, 48),
                                      (64, 64), (128, 128), (256, 256)])
    print(f'{ico.relative_to(ROOT)} (multi-size)')


if __name__ == '__main__':
    main()

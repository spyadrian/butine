"""Screenshots of the main state of four mockups, used by the README (docs/screens/).

    uv run --no-project --with playwright python design/mockups/screenshot.py design/mockups docs/screens
"""

import sys, pathlib
from playwright.sync_api import sync_playwright
src, out = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2])
with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_page(viewport={"width": 1400, "height": 1000}, device_scale_factor=2)
    for name in ["feed", "paper", "drawer", "new-drawer"]:
        pg.goto((src / f"{name}.html").as_uri(), wait_until="networkidle")
        pg.evaluate("document.fonts.ready")
        pg.wait_for_timeout(500)
        pg.locator(".phone").first.screenshot(path=str(out / f"{name}.png"))
    b.close()

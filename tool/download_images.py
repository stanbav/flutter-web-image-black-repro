#!/usr/bin/env python3
"""Downloads the real, multi-megapixel photos this repro loads.

Realistic decode cost matters: synthetic gradients decode almost instantly and
compress to a few KB, while a real photograph costs a genuine decode. At 640x480
each image holds ~1.2 MB once decoded, so 172 of them overrun the default
ImageCache byte budget - which is what makes the engine dispose image sources.

Source: Lorem Picsum (https://picsum.photos), which serves Unsplash photos.
The files are deliberately NOT committed - `web/images/` is git-ignored, and
this script recreates them:

    python3 tool/download_images.py

Writes web/images/img_000.jpg ... img_171.jpg (640x480 each), matching the
count and dimensions of the image lists in which this failure shows up.
"""

import concurrent.futures
import os
import sys
import urllib.error
import urllib.request

COUNT = 172
WIDTH = 640
HEIGHT = 480
OUT_DIR = os.path.join(os.path.dirname(__file__), "..", "web", "images")
URL = "https://picsum.photos/seed/flutterblack{i}/{w}/{h}"
ATTEMPTS = 3


def fetch(index: int) -> tuple[int, int | None, str | None]:
    path = os.path.join(os.path.abspath(OUT_DIR), f"img_{index:03d}.jpg")
    if os.path.exists(path) and os.path.getsize(path) > 0:
        return index, os.path.getsize(path), None

    url = URL.format(i=index, w=WIDTH, h=HEIGHT)
    last_error = None
    for _ in range(ATTEMPTS):
        try:
            request = urllib.request.Request(url, headers={"User-Agent": "flutter-repro/1.0"})
            with urllib.request.urlopen(request, timeout=60) as response:
                data = response.read()
            if not data:
                last_error = "empty response"
                continue
            with open(path, "wb") as f:
                f.write(data)
            return index, len(data), None
        except (urllib.error.URLError, TimeoutError, OSError) as error:
            last_error = str(error)
    return index, None, last_error


def main() -> None:
    os.makedirs(os.path.abspath(OUT_DIR), exist_ok=True)
    total = 0
    failures = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        for index, size, error in pool.map(fetch, range(COUNT)):
            if size is None:
                failures.append((index, error))
                print(f"  FAILED img_{index:03d}: {error}")
            else:
                total += size
                print(f"  img_{index:03d}.jpg  {size / 1024:.0f} KB")

    print(f"\n{COUNT - len(failures)}/{COUNT} images, {total / (1024 * 1024):.1f} MB total")
    if failures:
        print("Re-run to retry the failures; existing files are skipped.")
        sys.exit(1)


if __name__ == "__main__":
    main()

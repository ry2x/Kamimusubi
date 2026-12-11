import base64
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


WORKER = Path(__file__).resolve().parents[1] / "scripts" / "wallpaper-scan.py"
PNG = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOof/ABAAQx"
    "AlD3n6zXAAAAAElFTkSuQmCC"
)


class WallpaperScanTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.images = Path(temp.name) / "images"
        self.cache = Path(temp.name) / "thumbs-520"
        self.images.mkdir()
        self.cache.mkdir()

    def scan(self):
        output = subprocess.check_output(
            [sys.executable, WORKER, self.images, self.cache], timeout=5
        )
        return [json.loads(line) for line in output.splitlines()]

    def thumbnail(self, image):
        return self.cache / (hashlib.sha1(os.fsencode(image)).hexdigest() + ".webp")

    def test_legacy_path_keys_and_order(self):
        image = self.images / "壁 紙#%\t\n.PNG"
        image.write_bytes(PNG)
        alias = self.images / "alias.jpg"
        alias.symlink_to(image)
        (self.images / "loop").symlink_to(self.images, target_is_directory=True)
        os.utime(image, (1, 1))
        expected = []
        for path in (alias, image):
            cache_file = self.thumbnail(path)
            cache_file.write_bytes(b"old cache")
            expected.append([str(path), str(cache_file)])
        self.assertEqual(self.scan(), [expected])
        self.assertEqual(self.thumbnail(image).read_bytes(), b"old cache")

    @unittest.skipUnless(shutil.which("vipsthumbnail"), "requires libvips")
    def test_failed_conversion_stops_and_repaired_source_recovers(self):
        image = self.images / "wall.png"
        image.write_bytes(b"broken")
        fallback = [[str(image), ""]]
        cached = [[str(image), str(self.thumbnail(image))]]
        self.assertEqual(self.scan(), [fallback])
        self.assertFalse(self.thumbnail(image).exists())

        image.write_bytes(PNG)
        self.assertEqual(self.scan(), [fallback, cached])
        self.assertEqual(self.thumbnail(image).read_bytes()[8:12], b"WEBP")
        self.assertEqual(self.scan(), [cached])

        # A newer broken source must not publish or destroy the previous thumbnail.
        before = self.thumbnail(image).read_bytes()
        image.write_bytes(b"broken again")
        stamp = self.thumbnail(image).stat().st_mtime_ns + 1
        os.utime(image, ns=(stamp, stamp))
        self.assertEqual(self.scan(), [fallback])
        self.assertEqual(self.thumbnail(image).read_bytes(), before)


if __name__ == "__main__":
    unittest.main()

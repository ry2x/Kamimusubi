from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest


WRITER = Path(__file__).resolve().parents[1] / "scripts" / "config-patch.py"


class ConfigPatchTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.config = Path(temp.name) / "config.json"

    def run_patch(self, payload, path=None):
        return subprocess.run(
            [sys.executable, WRITER, path or self.config, payload],
            capture_output=True,
            text=True,
            timeout=10,
        )

    def read_config(self):
        return json.loads(self.config.read_text(encoding="utf-8"))

    def test_merges_sections_and_follows_symlink(self):
        original = {
            "wallpaper": {"directory": "~/壁紙", "intervalMinutes": 10},
            "externalApps": {"terminal": "kitty"},
            "futureSetting": [1, 2],
        }
        self.config.write_text(json.dumps(original), encoding="utf-8")
        self.config.chmod(0o640)
        alias = self.config.with_name("link.json")
        alias.symlink_to(self.config.name)

        result = self.run_patch(
            '{"wallpaper":{"intervalMinutes":30},"notifications":{"mutedApps":["Demo"]}}',
            alias,
        )

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(alias.is_symlink())
        self.assertEqual(stat.S_IMODE(self.config.stat().st_mode), 0o640)
        original["wallpaper"]["intervalMinutes"] = 30
        original["notifications"] = {"mutedApps": ["Demo"]}
        self.assertEqual(self.read_config(), original)
        self.assertEqual(set(self.config.parent.iterdir()), {self.config, alias})

    def test_creates_missing_referent_and_directories(self):
        alias = self.config.with_name("link.json")
        self.config = self.config.parent / "nested" / "config.json"
        alias.symlink_to(Path("nested") / "config.json")

        result = self.run_patch('{"wallpaper":{"autoRandom":true}}', alias)

        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue(alias.is_symlink())
        self.assertEqual(self.read_config(), {"wallpaper": {"autoRandom": True}})
        self.assertEqual(stat.S_IMODE(self.config.stat().st_mode), 0o600)

    def test_invalid_config_is_preserved(self):
        for source, message in [
            (b'', "invalid config JSON"),
            (b'{"broken":', "invalid config JSON"),
            (b'{"bad":NaN}', "invalid config JSON"),
            (b'{"bad":"\xff"}', "invalid config JSON"),
            (b'[]', "config must be a JSON object"),
            (b'{"other":{"keep":1},"wallpaper":null}', "config section 'wallpaper'"),
        ]:
            with self.subTest(source=source):
                self.config.write_bytes(source)
                result = self.run_patch(
                    '{"other":{"changed":true},"wallpaper":{"autoRandom":true}}'
                )
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(message, result.stderr)
                self.assertEqual(self.config.read_bytes(), source)

    def test_invalid_patch_is_rejected_without_creating_file(self):
        for payload in [
            "[]", '{"wallpaper":[]}', '{"wallpaper":', '{"wallpaper":{"bad":Infinity}}'
        ]:
            with self.subTest(payload=payload):
                result = self.run_patch(payload)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("patch", result.stderr)
                self.assertFalse(self.config.exists())

    def test_concurrent_patches_keep_distinct_keys(self):
        alias = self.config.with_name("link.json")
        alias.symlink_to(self.config.name)
        expected = {f"key{i}": i for i in range(16)}
        jobs = [
            (json.dumps({"wallpaper": {key: value}}), self.config if value % 2 else alias)
            for key, value in expected.items()
        ]

        with ThreadPoolExecutor(max_workers=8) as pool:
            results = [pool.submit(self.run_patch, *job) for job in jobs]
            for future in results:
                result = future.result()
                self.assertEqual(result.returncode, 0, result.stderr)

        self.assertEqual(self.read_config(), {"wallpaper": expected})


if __name__ == "__main__":
    unittest.main()

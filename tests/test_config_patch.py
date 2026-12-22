from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import stat
import subprocess
import tempfile
import unittest

from cli_bin import CLI


WRITER = [CLI, "__config-patch", "--"]


class ConfigPatchTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.config = Path(temp.name) / "config.json"

    def run_patch(self, payload, path=None):
        return subprocess.run(
            [*WRITER, path or self.config, payload],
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
        self.assertEqual(list(self.read_config()), list(original))
        self.assertEqual(list(self.read_config()["wallpaper"]), ["directory", "intervalMinutes"])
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
            (br'{"\ud800":1,"\ufffd":2}', "invalid config JSON"),
            (br'{"wallpaper":{"\udfff":1}}', "invalid config JSON"),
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
            "[]", '{"wallpaper":[]}', '{"wallpaper":', '{"wallpaper":{"bad":Infinity}}',
            r'{"wallpaper":{"bad":"\ud800"}}', r'{"\udfff":{}}',
            r'{"wallpaper":{"bad":"\uD800\u0041"}}',
        ]:
            with self.subTest(payload=payload):
                result = self.run_patch(payload)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn("patch", result.stderr)
                self.assertFalse(self.config.exists())

    def test_escaped_pairs_and_literal_backslashes_are_preserved(self):
        payload = r'{"\uD83D\uDE0A":{"literal":"\\ud800","label":"\ufffd"}}'
        result = self.run_patch(payload)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.read_config(), {"😊": {"literal": r"\ud800", "label": "�"}})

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

    def test_preserves_large_integers_in_existing_and_new_fields(self):
        huge = 2**80 + 1
        self.config.write_text(json.dumps({"other": huge, "wallpaper": {"old": huge}}))
        result = self.run_patch(json.dumps({"wallpaper": {"new": huge}}))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.read_config(), {"other": huge, "wallpaper": {"old": huge, "new": huge}})

    def test_rejects_symlink_loop_and_fifo_without_blocking(self):
        loop = self.config.with_name("loop")
        loop.symlink_to(loop.name)
        os.mkfifo(self.config)
        for path in (loop, self.config):
            self.assertNotEqual(self.run_patch("{}", path).returncode, 0)
        self.assertTrue(loop.is_symlink())
        self.assertTrue(self.config.is_fifo())


if __name__ == "__main__":
    unittest.main()

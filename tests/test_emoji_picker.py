"""Tests for Kamimusubi Emoji Picker catalog, recent history persistence, and QML service."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from cli_bin import CLI

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "modules/emoji/emoji-data.json"
RECENT_CMD = [CLI, "__emoji-recent", "--"]


class EmojiCatalogAndRecentTest(unittest.TestCase):
    def test_catalog_integrity(self):
        data = json.loads(CATALOG.read_text(encoding="utf-8"))
        self.assertGreater(len(data), 1500)

        categories = set()
        by_glyph = {}
        skin_tones = set(range(0x1F3FB, 0x1F400))

        for entry in data:
            glyph = entry["e"]
            self.assertTrue(glyph)
            self.assertNotIn(glyph, by_glyph)
            self.assertFalse(any(ord(ch) in skin_tones for ch in glyph), f"Unexpected skin tone placeholder in {entry}")
            self.assertTrue(entry["n"] and not entry["n"][0].islower(), f"Expected sentence-cased name: {entry}")
            self.assertTrue(entry["u"].startswith("U+"), f"Expected formatted Unicode codepoint: {entry}")
            self.assertIn(entry["c"], range(1, 10))
            categories.add(entry["c"])
            by_glyph[glyph] = entry

        self.assertEqual(categories, set(range(1, 10)))
        self.assertEqual(by_glyph["🥰"]["n"], "Smiling face with hearts")
        self.assertEqual(by_glyph["🥰"]["u"], "U+1F970")
        self.assertEqual(by_glyph["💖"]["n"], "Sparkling heart")
        self.assertEqual(by_glyph["🦊"]["n"], "Fox")
        self.assertEqual(by_glyph["🦊"]["c"], 3)
        self.assertIn("ハート", by_glyph["💖"]["j"])
        self.assertIn("キツネ", by_glyph["🦊"]["j"])

    def test_emoji_recent_mru_limit_and_invalid_preservation(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "emoji-recent.json"

            res = subprocess.run([*RECENT_CMD, str(path), "🦊", "💖"], check=True)
            self.assertEqual(res.returncode, 0)
            saved = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(saved, {"version": 1, "recent": ["💖", "🦊"]})

            # Re-recording an existing emoji promotes it to front without duplicates
            subprocess.run([*RECENT_CMD, str(path), "🦊"], check=True)
            saved = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(saved["recent"], ["🦊", "💖"])

            # Recording > 20 unique emojis caps list at 20
            many = [chr(0x1F600 + i) for i in range(25)]
            subprocess.run([*RECENT_CMD, str(path), *many], check=True)
            saved = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(len(saved["recent"]), 20)
            self.assertEqual(saved["recent"][0], many[-1])

            # Invalid JSON on disk is never overwritten
            path.write_text("{corrupt", encoding="utf-8")
            bad = subprocess.run(
                [*RECENT_CMD, str(path), "🔥"],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
            )
            self.assertNotEqual(bad.returncode, 0)
            self.assertEqual(path.read_text(encoding="utf-8"), "{corrupt")

    def test_recent_preserves_sequences_and_rejects_unknown_schema(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "emoji-recent.json"
            subprocess.run([*RECENT_CMD, path, "👩🏽‍💻", "🇯🇵", "👩🏽‍💻"], check=True)
            self.assertEqual(json.loads(path.read_text())["recent"], ["👩🏽‍💻", "🇯🇵"])
            for raw in ('{"version":2,"recent":[]}', '{"recent":null}', '{"other":1}'):
                path.write_text(raw)
                result = subprocess.run([*RECENT_CMD, path, "🦊"], capture_output=True)
                self.assertNotEqual(result.returncode, 0)
                self.assertEqual(path.read_text(), raw)


@unittest.skipUnless(shutil.which("qs") and shutil.which("dbus-run-session"), "requires qs and dbus")
class EmojiServiceQmlTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        for folder in ("core", "modules", "services", "scripts"):
            shutil.copytree(ROOT / folder, self.base / folder)
        shutil.copy2(ROOT / "modal-emoji.qml", self.base / "modal-emoji.qml")
        self.copied_file = self.base / "copied.txt"

    def stub(self, name, body):
        path = self.base / name
        path.write_text("#!/bin/bash\n" + body + "\n", encoding="utf-8")
        path.chmod(0o755)

    def test_service_search_copy_recents_and_picker_component(self):
        self.stub("wl-copy", f'cat > "{self.copied_file}"')
        (self.base / "shell.qml").write_text("""
import QtQuick
import Quickshell
import "core"
import "services"

ShellRoot {
    function finish(ok, detail) {
        console.log(ok ? "TEST_OK" : ("TEST_FAILED: " + (detail || "")));
        Qt.quit();
    }

    Timer { interval: 6000; running: true; onTriggered: finish(false, "timeout") }

    property bool copied: false

    Connections {
        target: EmojiService
        function onCopySucceeded(glyph) {
            copied = (glyph === "🦊");
        }
    }

    Timer {
        interval: 80
        running: true
        repeat: true
        property int phase: 0
        onTriggered: {
            if (!EmojiService.loaded)
                return;
            if (phase === 0) {
                if (EmojiService.allEmojis.length < 1500)
                    return finish(false, "catalog too small");

                const heartEn = EmojiService.search("heart");
                if (heartEn.length < 10)
                    return finish(false, "expected heart matches, got " + heartEn.length);

                const foxJa = EmojiService.search("キツネ");
                if (!foxJa.some(e => e.emoji === "🦊"))
                    return finish(false, "Japanese search failed for キツネ");

                const none = EmojiService.search("heartt");
                if (none.length !== 0)
                    return finish(false, "expected 0 matches for heartt");

                const animals = EmojiService.entriesForCategory(3);
                if (!animals.some(e => e.emoji === "🦊"))
                    return finish(false, "Fox missing from Animals & nature");

                const fox = animals.find(e => e.emoji === "🦊");
                EmojiService.copyEmoji(fox);
                phase = 1;
            } else if (phase === 1) {
                if (copied && !EmojiService.busy) {
                    if (EmojiService.recentGlyphs[0] !== "🦊")
                        return finish(false, "recentGlyphs not updated");
                    finish(true);
                }
            }
        }
    }
}
""", encoding="utf-8")

        result = subprocess.run(
            ["dbus-run-session", "--", "qs", "--no-color", "-p", str(self.base)],
            env=dict(
                KAMIMUSUBI_CLI=str(CLI),
                HOME=str(self.base),
                XDG_STATE_HOME=str(self.base / "state"),
                XDG_RUNTIME_DIR=str(self.base),
                QT_QPA_PLATFORM="offscreen",
                DBUS_SYSTEM_BUS_ADDRESS="unix:path=/nonexistent",
                LANG="C.UTF-8",
                PATH=str(self.base) + os.pathsep + os.defpath,
            ),
            cwd=self.base,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=10,
        )
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("TEST_OK", result.stdout)
        # Verify exact bytes copied with zero trailing newline
        self.assertEqual(self.copied_file.read_text(encoding="utf-8"), "🦊")
        # Verify persisted recent history file
        recent_file = self.base / "state/kamimusubi/emoji-recent.json"
        self.assertTrue(recent_file.exists())
        saved = json.loads(recent_file.read_text(encoding="utf-8"))
        self.assertEqual(saved["recent"][0], "🦊")


if __name__ == "__main__":
    unittest.main()

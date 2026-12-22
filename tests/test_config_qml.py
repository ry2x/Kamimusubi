"""Exercise the real Quickshell singletons without starting the desktop shell."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from cli_bin import CLI


ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("qs"), "Quickshell is required")
class ConfigQmlTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.config = self.base / "custom settings.json"
        self.theme = self.base / "kamimusubi" / "theme.json"
        self.theme.parent.mkdir()
        self.theme.write_text('{"accent":"#abcdef"}')
        for directory in ("core", "modules", "services", "scripts"):
            shutil.copytree(ROOT / directory, self.base / directory)

    def run_qml(self, steps, **overrides):
        shell = self.base / "shell.qml"
        shell.write_text('''
import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "modules/controlcenter"

ShellRoot {
    Component.onCompleted: ShellState.standaloneModal = true
    SettingsPage { id: page; width: 360 }
    FileView {
        id: editor
        path: Config.configPath
        printErrors: false
        property bool written: false
        onSaved: written = true
    }
    Timer {
        running: true
        repeat: true
        interval: 20
        property int stage: 0
        function check(ok, message) {
            if (!ok) throw new Error(message);
        }
        onTriggered: {
            try {
                switch (stage) {
''' + steps + '''
                default:
                    console.log("CONFIG_TEST_OK");
                    Qt.quit();
                    return;
                }
                stage++;
            } catch (error) {
                console.error("Stage", stage, error);
                Qt.quit();
            }
        }
    }
}
''')
        result = subprocess.run(
            ["qs", "--no-color", "-p", shell],
            cwd=self.base,
            env={
                "KAMIMUSUBI_CLI": str(CLI),
                "PATH": os.environ["PATH"],
                "HOME": str(self.base),
                "XDG_RUNTIME_DIR": str(self.base),
                "XDG_CACHE_HOME": str(self.base),
                "QT_QPA_PLATFORM": "offscreen",
                "KAMIMUSUBI_CONFIG": str(self.config),
            } | overrides,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=10,
        )
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("CONFIG_TEST_OK", result.stdout)

    def test_invalid_reload_keeps_snapshot_then_resets_removed_keys(self):
        self.config.write_text('{"notifications":{"showBanners":false},"wallpaper":{"autoRandom":true}}')
        self.run_qml('''
                case 0:
                    if (!Config.configRevision) return;
                    const revision = Config.configRevision;
                    for (const bad of ["{", "", "null", "[]", "42"]) {
                        check(!Config.applyConfigJson(bad), "accepted " + bad);
                        check(Config.configRevision === revision, "revision advanced");
                        check(!Config.notificationsShowBanners && Config.wallpaperAutoRandom, "lost settings");
                    }
                    check(Config.applyConfigJson("{}"), "valid config rejected");
                    check(Config.notificationsShowBanners && !Config.wallpaperAutoRandom, "defaults missing");
                    check(Config.wallpaperDir === Config.homeDir + "/Pictures/Wallpapers", "default directory");
                    break;
''')

    def test_live_wallpaper_reload(self):
        self.config.write_text('{"lock":{"liveWallpaper":false,"liveWallpaperIdleSeconds":0}}')
        self.run_qml('''
                case 0:
                    if (!Config.initialLoadFinished) return;
                    check(!Config.lockLiveWallpaper, "opt out ignored");
                    check(Config.lockLiveWallpaperIdleSeconds === 0, "continuous playback ignored");
                    editor.setText('{"lock":{"liveWallpaper":true,"liveWallpaperIdleSeconds":12}}');
                    break;
                case 1:
                    if (!editor.written || !Config.lockLiveWallpaper) return;
                    check(Config.lockLiveWallpaperIdleSeconds === 12, "timeout change ignored");
                    for (const seconds of [-1, 0.5, "12", false, null, 4294968]) {
                        Config.applyConfigJson(JSON.stringify({lock:{liveWallpaperIdleSeconds: seconds}}));
                        check(Config.lockLiveWallpaperIdleSeconds === 30, "invalid timeout accepted");
                    }
                    Config.applyConfigJson('{"lock":{"liveWallpaper":false}}');
                    Config.applyConfigJson('{"lock":{"liveWallpaper":"false"}}');
                    check(Config.lockLiveWallpaper, "accepted string instead of boolean");
                    Config.applyConfigJson('{"lock":{"liveWallpaper":false}}');
                    Config.applyConfigJson('{}');
                    check(Config.lockLiveWallpaper, "missing key did not reset to true");
                    check(Config.lockLiveWallpaperIdleSeconds === 30, "wrong default timeout");
                    break;
''')

    def test_failed_save_then_retry_and_rapid_edits(self):
        self.config.write_text('{')
        self.run_qml('''
                case 0:
                    page.reloadSettings();
                    break;
                case 1:
                    if (page.reloading) return;
                    check(page.feedbackText === "Failed to load config.json", page.feedbackText);
                    Config.saveNotificationSettings({showBanners: false});
                    Config.saveNotificationSettings({mutedApps: ["Example"]});
                    break;
                case 2:
                    if (Config.saving) return;
                    check(Config.saveFailed, "missing save error");
                    editor.setText('{"wallpaper":{"directory":"/from-file"},"other":123}');
                    break;
                case 3:
                    if (!editor.written) return;
                    Config.retrySave();
                    Config.saveWallpaperSettings({autoRandom:true, intervalMinutes:10});
                    Config.saveWallpaperSettings({intervalMinutes:25});
                    break;
                case 4:
                    if (Config.saving) return;
                    check(!Config.saveFailed, "retry failed");
                    page.reloadSettings();
                    break;
                case 5:
                    if (page.reloading) return;
                    check(page.feedbackText === "Configuration reloaded", page.feedbackText);
                    check(!Config.notificationsShowBanners && Config.notificationsMutedApps[0] === "Example", "notifications");
                    check(Config.wallpaperDir === "/from-file" && Config.wallpaperIntervalMinutes === 25, "wallpaper");
                    break;
''')
        self.assertEqual(json.loads(self.config.read_text()), {
            "notifications": {"mutedApps": ["Example"], "showBanners": False},
            "wallpaper": {"directory": "/from-file", "autoRandom": True, "intervalMinutes": 25},
            "other": 123,
        })

    def test_watch_recovers_after_invalid_edit(self):
        self.config.write_text('{"wallpaper":{"intervalMinutes":17}}')
        self.run_qml('''
                case 0:
                    if (!Config.configRevision) return;
                    check(Config.wallpaperIntervalMinutes === 17, "initial load");
                    editor.setText("{");
                    break;
                case 1:
                    if (!editor.written) return;
                    page.reloadSettings();
                    break;
                case 2:
                    if (page.reloading) return;
                    check(Config.wallpaperIntervalMinutes === 17, "bad reload reset interval");
                    check(page.feedbackText === "Failed to load config.json", page.feedbackText);
                    editor.setText('{"wallpaper":{"intervalMinutes":37}}');
                    break;
                case 3:
                    if (Config.wallpaperIntervalMinutes !== 37) return;
                    break;
''')

    def test_missing_files_and_first_save(self):
        self.theme.unlink()
        self.run_qml('''
                case 0:
                    page.reloadSettings();
                    break;
                case 1:
                    if (page.reloading) return;
                    check(page.feedbackText === "Failed to load config and theme", page.feedbackText);
                    check(Config.notificationsShowBanners && !Config.wallpaperAutoRandom, "missing defaults");
                    Config.saveWallpaperSettings({directory: Config.homeDir + "/壁紙"});
                    break;
                case 2:
                    if (Config.saving) return;
                    check(!Config.saveFailed, "initial creation failed");
                    break;
''')
        self.assertEqual(json.loads(self.config.read_text()), {"wallpaper": {"directory": "~/壁紙"}})

    def test_bad_theme_and_wallpaper_override(self):
        self.config.write_text('{"wallpaper":{"directory":"/from-file"}}')
        self.theme.write_text('{"accent":"#112233","fg":"bad-color"}')
        self.run_qml('''
                case 0:
                    page.reloadSettings();
                    break;
                case 1:
                    if (page.reloading) return;
                    check(page.feedbackText === "Failed to load theme.json", page.feedbackText);
                    check(Theme.accent.toString() === "#567cab", "partial palette update");
                    Config.saveWallpaperSettings({autoRandom:true, directory:"/ignored"});
                    break;
                case 2:
                    if (Config.saving) return;
                    check(Config.wallpaperDir === Config.homeDir + "/override", "wrong directory");
                    break;
''', MIKAHAYAHI_WALLPAPER_DIR="~/override")
        self.assertEqual(json.loads(self.config.read_text())["wallpaper"], {
            "directory": "/from-file", "autoRandom": True,
        })

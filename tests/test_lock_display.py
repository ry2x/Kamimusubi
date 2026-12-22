"""Run lock display components offscreen, without acquiring a session lock."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


@unittest.skipUnless(shutil.which("qs") and shutil.which("dbus-run-session"), "requires qs and dbus")
class LockDisplayTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        for folder in ("core", "modules", "services"):
            shutil.copytree(ROOT / folder, self.base / folder)

    def run_qml(self, body):
        (self.base / "shell.qml").write_text("""
import QtQuick
import Quickshell
import "core"
import "modules/controlcenter"
import "modules/lock"
import "services"

ShellRoot {
    Component { id: lockDefinition; LockScreen {} }
    Component { id: cardDefinition; MediaCard {} }
    Component { id: pageDefinition; MediaPage {} }
    Component { id: popupDefinition; MediaSourcePopup {} }
    function finish(ok) {
        console.log(ok ? "DISPLAY_OK" : "DISPLAY_FAILED");
        Qt.quit();
    }
    Timer { interval: 5000; running: true; onTriggered: finish(false) }
""" + body + "\n}\n")
        result = subprocess.run(
            ["dbus-run-session", "--", "qs", "--no-color", "-p", str(self.base)],
            env=dict(HOME=str(self.base), XDG_RUNTIME_DIR=str(self.base), QT_QPA_PLATFORM="offscreen",
                     QML_IMPORT_PATH=str(self.base / "imports"), LANG="C.UTF-8",
                     PATH=str(self.base) + os.pathsep + os.defpath),
            cwd=self.base, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=8,
        )
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("DISPLAY_OK", result.stdout)
        return result.stdout

    def test_live_wallpaper_selection_and_lifetime(self):
        config = self.base / ".config/kamimusubi/config.json"
        config.parent.mkdir(parents=True)
        config.write_text('{"lock":{"liveWallpaper":false}}')
        stub = self.base / "skwd-paper-v2"
        stub.write_text("""#!/bin/sh
echo "$*" >> calls
cat <<'JSON'
{"result":{"assignments":[
  {"outputs":["*"],"source":{"kind":"we","path":"/wall/main"},"mute":false},
  {"outputs":["DP-1"],"source":{"kind":"video","path":"/wall/a video.mp4"},"fill_mode":"fit"},
  {"outputs":["HDMI-1"],"source":{"kind":"static","path":"/wall/a.png"}},
  {"outputs":["DP-2"],"source":{"kind":"we","path":"/other"},"layer":"overlay"}
]}}
JSON
""")
        stub.chmod(0o755)
        # No window, GPU, real wallpaper daemon or session lock.
        (self.base / "modules/lock/skwd/Player.qml").write_text("""
import QtQuick
Item {
    property bool frameReady: true
    property bool failed: false
    Component.onCompleted: console.log("START_PLAYER", outputName, streamAssignment)
    Component.onDestruction: console.log("STOP_PLAYER")
}
""")
        log = self.run_qml("""
    LockWallpaperStatus { id: status; secure: true }
    LockWallpaper {
        id: bg
        monitor: "DP-1"
        poster: ""
        entry: status.forOutput(monitor)
    }
    Timer {
        interval: 30; running: true; repeat: true
        property int stage: 0
        onTriggered: {
            switch (stage) {
            case 0:
                if (!Config.initialLoadFinished) return;
                if (status.active || bg.motion) return finish(false);
                status.secure = false;
                Config.lockLiveWallpaper = true;
                break;
            case 1:
                if (status.active) return finish(false);
                status.secure = true;
                break;
            case 2:
                if (!bg.frameReady) return;
                const a = JSON.parse(bg.motion);
                if (!a.mute || a.volume !== 0 || a.fill_mode !== "fit" ||
                    a.outputs.join() !== "DP-1" || a.source.path !== "/wall/a video.mp4" ||
                    status.forOutput("DP-2").source.path !== "/wall/main") return finish(false);
                bg.monitor = "HDMI-1";
                break;
            case 3:
                if (bg.frameReady || bg.motion || bg.entry.source.kind !== "static") return finish(false);
                bg.monitor = "DP-2";
                break;
            case 4:
                if (!bg.frameReady) return;
                Config.lockLiveWallpaper = false;
                break;
            case 5:
                if (bg.frameReady || bg.motion || status.assignments.length) return finish(false);
                Config.lockLiveWallpaper = true;
                break;
            case 6:
                if (!bg.frameReady) return;
                status.secure = false;
                break;
            case 7:
                return finish(!bg.frameReady && !status.active);
            }
            stage++;
        }
    }
""")
        self.assertEqual((self.base / "calls").read_text().splitlines(), ["status", "status"])
        self.assertEqual(log.count("START_PLAYER"), 3, log)
        self.assertEqual(log.count("STOP_PLAYER"), 3, log)

    def test_idle_holds_frame_and_resumes_same_player(self):
        # Load the real Player.qml against a fake renderer with a delayed frame.
        module = self.base / "imports/Kamimusubi/Skwd"
        module.mkdir(parents=True)
        (module / "qmldir").write_text("module Kamimusubi.Skwd\nSkwdVideoItem 1.0 SkwdVideoItem.qml\n")
        (module / "SkwdVideoItem.qml").write_text("""
import QtQuick
Item {
    property string paper
    property string output
    property string assignment
    property int streamWidth
    property int streamHeight
    property int streamFps
    property bool frameReady: false
    property bool failed: false
    property bool paused: false
    Component.onCompleted: console.log("PLAYER_CREATED")
    onPausedChanged: console.log("PAUSE_STATE", paused)
    Timer { interval: 30; running: !parent.paused; onTriggered: parent.frameReady = true }
}
""")
        log = self.run_qml("""
    LockWallpaper {
        id: bg
        monitor: "DP-1"
        poster: ""
        paused: true
        entry: ({source: {kind: "we", path: "/scene"}})
    }
    Timer {
        interval: 40; running: true; repeat: true
        property int step: 0
        onTriggered: {
            if (step === 0 && !bg.frameReady) return;
            if (!bg.frameReady) return finish(false);
            if (step === 3) return finish(true);
            bg.paused = step === 1;
            step++;
        }
    }
""")
        self.assertEqual(log.count("PLAYER_CREATED"), 1, log)
        states = [line.split("PAUSE_STATE ")[1] for line in log.splitlines() if "PAUSE_STATE " in line]
        self.assertEqual(states, ["true", "false", "true", "false"], log)

    def test_wallpaper_error_removes_player(self):
        (self.base / "modules/lock/skwd/Player.qml").write_text("""
import QtQuick
Item {
    property bool frameReady: false
    property bool failed: true
    Component.onDestruction: console.log("FAILED_PLAYER_RELEASED")
}
""")
        log = self.run_qml("""
    LockWallpaper {
        id: bg
        monitor: "DP-1"
        poster: ""
        entry: ({source: {kind: "we", path: "/missing"}})
    }
    Timer { interval: 300; running: true; onTriggered: finish(!bg.frameReady) }
""")
        self.assertLess(log.index("FAILED_PLAYER_RELEASED"), log.index("DISPLAY_OK"))

    def test_failed_status_clears_previous_assignment(self):
        stub = self.base / "skwd-paper-v2"
        stub.write_text("""#!/bin/sh
if [ -e queried ]; then
    echo 'invalid status'
else
    touch queried
    echo '{"result":{"assignments":[{"outputs":["*"],"source":{"kind":"we","path":"/scene"}}]}}'
fi
""")
        stub.chmod(0o755)
        self.run_qml("""
    LockWallpaperStatus { id: status; secure: true }
    Timer {
        interval: 20; running: true; repeat: true
        property bool refreshing: false
        onTriggered: {
            if (!refreshing && status.forOutput("DP-1")) {
                refreshing = true;
                status.refresh();
            } else if (refreshing && !status.forOutput("DP-1")) {
                finish(status.active && !status.assignments.length);
            }
        }
    }
""")

    def test_keyboard_hotplug(self):
        jp = dict(main=False, active_keymap="Japanese", capsLock=True)
        uk = dict(main=True, active_keymap="English (UK)", capsLock=False)
        for i, keyboards in enumerate(([jp, uk], [jp], [], [jp], None, [uk])):
            raw = json.dumps(dict(keyboards=keyboards)) if keyboards is not None else "invalid"
            (self.base / f"devices{i}").write_text(raw)
        stub = self.base / "hyprctl"
        stub.write_text("""#!/bin/sh
test "$*" = "devices -j" || exit 1
for file in devices*; do
    cat "$file"
    rm "$file"
    break
done
""")
        stub.chmod(0o755)
        log = self.run_qml("""
    LockKeyboard {
        active: true
        property int count: 0
        onLabelChanged: {
            console.log("LAYOUT", JSON.stringify(label));
            if (++count === 6) finish(true);
        }
    }
""")
        labels = [json.loads(line.split("LAYOUT ")[1]) for line in log.splitlines() if "LAYOUT " in line]
        self.assertEqual(labels, ["UK   ·   Caps Lock off", "JP   ·   Caps Lock on", "",
                                  "JP   ·   Caps Lock on", "", "UK   ·   Caps Lock off"])

    def test_selection_crosses_processes_and_falls_back(self):
        # Use equal identities to exercise multiple instances of the same app.
        players = """
    property var a: ({identity: "Browser", dbusName: "org.mpris.MediaPlayer2.a", isPlaying: true})
    property var b: ({identity: "Browser", dbusName: "org.mpris.MediaPlayer2.b", isPlaying: false})
"""
        self.run_qml(players + """
    Timer {
        interval: 100; running: true
        onTriggered: {
            if (MediaService.resolvePlayer([b, a]) !== a) return finish(false);
            MediaService.select(a);
            MediaService.select(b);
            finish(MediaService.resolvePlayer([a, b]) === b);
        }
    }
""")
        path = self.base / "kamimusubi/media-player"
        self.assertEqual(path.read_text(), "org.mpris.MediaPlayer2.b")
        self.run_qml(players + """
    Timer {
        interval: 20; running: true; repeat: true
        onTriggered: {
            if (MediaService.resolvePlayer([a, b]) !== b) return;
            finish(MediaService.resolvePlayer([a]) === a &&
                   MediaService.resolvePlayer([]) === null);
        }
    }
""")

    def test_paused_seek_track_change_and_resume(self):
        self.run_qml("""
    QtObject {
        id: source
        property bool isPlaying: false
        property real position: 12
        signal postTrackChanged()
    }
    LockMediaPosition {
        id: playhead
        active: true
        player: source
    }
    Timer {
        interval: 50; running: true; repeat: true
        property int step: 0
        onTriggered: {
            if (step === 0) {
                if (playhead.position !== 12) return finish(false);
                source.position = 41;
                if (playhead.position !== 41) return finish(false);
            } else if (step === 24) {
                if (playhead.position !== 41) return finish(false);
                source.position = 0;
                source.postTrackChanged();
                if (playhead.position !== 0) return finish(false);
                source.position = 8;
                source.isPlaying = true;
                if (playhead.position !== 8) return finish(false);
                source.position = 9;
                source.isPlaying = false;
                if (playhead.position !== 9) return finish(false);
                playhead.player = null;
                source.position = 50;
                if (playhead.position !== 0) return finish(false);
                playhead.player = source;
                finish(playhead.position === 50);
            }
            step++;
        }
    }
""")

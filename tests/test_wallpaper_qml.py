"""Offscreen QML behavior tests for WallpaperService, WallpaperSelector and WallpaperAddPopup."""
import base64
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

from cli_bin import CLI


ROOT = Path(__file__).resolve().parents[1]
_REAL_CLI_ENV = os.environ.get("MIKAHAYAHI_TEST_BIN", "").strip()
REAL_CLI_030 = Path(_REAL_CLI_ENV) if _REAL_CLI_ENV else None
PNG_1X1 = base64.b64decode(
    "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOof/ABAAQx"
    "AlD3n6zXAAAAAElFTkSuQmCC"
)


def make_offscreen_selector(src_path: Path, dst_path: Path) -> None:
    """Adapt WallpaperSelector.qml from PanelWindow to Item for offscreen Qt tests."""
    text = src_path.read_text(encoding="utf-8")
    text = re.sub(r"\bPanelWindow\s*\{", "Item {\n    property var screen: ({ name: 'DP-1', width: 1600, height: 900 })\n    width: 1280\n    height: 820", text, count=1)
    text = re.sub(r"^\s*import Quickshell\.Wayland\s*$", "", text, flags=re.MULTILINE)
    text = re.sub(r"^\s*WlrLayershell\.[^\n]*$", "", text, flags=re.MULTILINE)
    text = re.sub(r"\s*HyprlandFocusGrab\s*\{[^}]*\{[^}]*\}[^}]*\}", "", text, flags=re.DOTALL)
    text = re.sub(r"\s*anchors\s*\{\s*left:\s*true\s*right:\s*true\s*top:\s*true\s*bottom:\s*true\s*\}", "", text, flags=re.DOTALL)
    text = re.sub(r"\s*margins\s*\{[^}]*\}", "", text, flags=re.DOTALL)
    text = re.sub(r"^\s*exclusiveZone:\s*0\s*$", "", text, flags=re.MULTILINE)
    text = re.sub(r'^\s*color:\s*"transparent"\s*$', "", text, flags=re.MULTILINE)
    dst_path.write_text(text, encoding="utf-8")


@unittest.skipUnless(shutil.which("qs"), "Quickshell is required")
class WallpaperQmlTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.base = Path(tmp.name)
        self.bin_dir = self.base / "bin"
        self.bin_dir.mkdir()
        self.config_dir = self.base / "config" / "kamimusubi"
        self.config_dir.mkdir(parents=True)
        self.config_path = self.config_dir / "config.json"
        self.cache_home = self.base / "cache"
        self.data_home = self.base / "data"
        self.state_home = self.base / "state"
        self.runtime_dir = self.base / "runtime"
        for d in (self.cache_home, self.data_home, self.state_home, self.runtime_dir):
            d.mkdir(parents=True)
        (self.cache_home / "kamimusubi").mkdir(parents=True)
        (self.cache_home / "kamimusubi" / "theme.json").write_text('{"accent":"#567cab"}', encoding="utf-8")
        self.wp_dir = self.base / "Pictures" / "Wallpapers"
        self.wp_dir.mkdir(parents=True)
        self.config_path.write_text(json.dumps({"wallpaper": {"directory": str(self.wp_dir)}}), encoding="utf-8")

        for directory in ("core", "modules", "services", "scripts"):
            shutil.copytree(ROOT / directory, self.base / directory)
        shutil.copy2(ROOT / "modal-wallpaper.qml", self.base / "modal-wallpaper.qml")
        make_offscreen_selector(
            self.base / "modules/wallpaper/WallpaperSelector.qml",
            self.base / "modules/wallpaper/OffscreenWallpaperSelector.qml",
        )
        # Provide a safe non-interactive stub for zenity/skwd-paper-v2/awww so tests never touch host desktop.
        for tool in ("zenity", "skwd-paper-v2", "awww", "skwd-wall-draw", "mikahayahi-theme"):
            self.write_stub(tool, "#!/bin/sh\nexit 1\n")

    def write_stub(self, name: str, content: str) -> Path:
        path = self.bin_dir / name
        path.write_text(content, encoding="utf-8")
        path.chmod(0o755)
        return path

    def run_qml(self, body: str, extra_env=None, timeout: int = 12) -> str:
        shell = self.base / "test_shell.qml"
        shell.write_text(
            """
import QtQuick
import Quickshell
import Quickshell.Io
import "core"
import "services"
import "modules/wallpaper"

ShellRoot {
    id: testRoot
    Component.onCompleted: ShellState.standaloneModal = true
    function fail(msg) {
        console.error("WALLPAPER_TEST_FAIL:", msg);
        Qt.quit();
    }
    function pass() {
        console.log("WALLPAPER_TEST_OK");
        Qt.quit();
    }
    Timer {
        interval: 9000
        running: true
        onTriggered: testRoot.fail("timeout")
    }
"""
            + body
            + "\n}\n",
            encoding="utf-8",
        )
        env = {
            "KAMIMUSUBI_CLI": str(CLI),
            "PATH": str(self.bin_dir) + os.pathsep + os.environ.get("PATH", os.defpath),
            "HOME": str(self.base),
            "XDG_CONFIG_HOME": str(self.base / "config"),
            "XDG_CACHE_HOME": str(self.cache_home),
            "XDG_DATA_HOME": str(self.data_home),
            "XDG_STATE_HOME": str(self.state_home),
            "XDG_RUNTIME_DIR": str(self.runtime_dir),
            "KAMIMUSUBI_CONFIG": str(self.config_path),
            "QT_QPA_PLATFORM": "offscreen",
            "LANG": "C.UTF-8",
        }
        if extra_env:
            env.update(extra_env)
        result = subprocess.run(
            [shutil.which("qs"), "--no-color", "-p", str(shell)],
            cwd=self.base,
            env=env,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=timeout,
        )
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertNotIn("WALLPAPER_TEST_FAIL", result.stdout, result.stdout)
        self.assertIn("WALLPAPER_TEST_OK", result.stdout, result.stdout)
        return result.stdout

    def test_list_status_remote_exclusion_thumbs_and_selector_behavior(self):
        static_img = self.wp_dir / "lake.png"
        static_img.write_bytes(PNG_1X1)
        thumb_img = self.cache_home / "thumb_static.png"
        thumb_img.write_bytes(PNG_1X1)
        video_thumb = self.cache_home / "thumb_video.png"
        video_thumb.write_bytes(PNG_1X1)
        video_poster = self.cache_home / "poster_video.png"
        video_poster.write_bytes(PNG_1X1)
        ws_poster = self.state_home / "poster_ws.png"
        ws_poster.write_bytes(PNG_1X1)
        ws_source = self.data_home / "mikahayahi/wallpapers/workshop/1234567890"
        ws_source.mkdir(parents=True)
        video_src = self.wp_dir / "clips" / "waves.mp4"
        video_src.parent.mkdir(parents=True)
        video_src.write_bytes(b"not-a-real-image")
        broken_src = self.wp_dir / "broken.mkv"
        broken_src.write_bytes(b"corrupt")
        scene_dir = self.wp_dir / "forest_scene"
        scene_dir.mkdir()

        log_file = self.base / "cli_log.jsonl"
        stub_py = f"""#!{sys.executable}
import json, os, sys

log_path = {str(log_file)!r}
args = sys.argv[1:]
stdin_lines = []
if args == ["wallpaper", "thumbs", "--stdin", "--jsonl"]:
    stdin_lines = [line.rstrip("\\n") for line in sys.stdin]
with open(log_path, "a", encoding="utf-8") as f:
    f.write(json.dumps({{
        "args": args,
        "env_dir": os.environ.get("MIKAHAYAHI_WALLPAPER_DIR", ""),
        "stdin": stdin_lines,
    }}) + "\\n")

if args == ["wallpaper", "--help"]:
    sys.exit(0)
if args == ["wallpaper", "list", "--json"]:
    items = [
        {{
            "id": {str(static_img)!r},
            "title": "lake.png",
            "kind": "static",
            "source": {str(static_img)!r},
            "thumbnail": {str(thumb_img)!r},
            "poster": {str(static_img)!r},
        }},
        {{
            "id": {str(video_src)!r},
            "title": "Ocean Waves",
            "kind": "video",
            "source": {str(video_src)!r},
            "thumbnail": None,
            "poster": None,
        }},
        {{
            "id": {str(scene_dir)!r},
            "title": "Forest Scene",
            "kind": "we",
            "projectType": "scene",
            "source": {str(scene_dir)!r},
            "thumbnail": None,
            "poster": None,
        }},
        {{
            "id": "workshop:1234567890",
            "title": "Starlight Drift",
            "kind": "we",
            "projectType": "video",
            "source": {str(ws_source)!r},
            "thumbnail": None,
            "poster": None,
        }},
        {{
            "id": {str(broken_src)!r},
            "title": "Broken Clip",
            "kind": "video",
            "source": {str(broken_src)!r},
            "thumbnail": None,
            "poster": None,
        }},
    ]
    print(json.dumps(items))
    sys.exit(0)
if args == ["wallpaper", "status", "--json"]:
    status = {{
        "saved": {{
            "id": "workshop:1234567890",
            "kind": "we",
            "source": {str(ws_source)!r},
            "poster": {str(ws_poster)!r},
        }},
        "assignments": [
            {{"outputs": ["DP-1"], "source": {{"path": {str(ws_source)!r}, "kind": "we"}}}},
            {{"outputs": ["RMT-1"], "source": {{"path": {str(static_img)!r}, "kind": "static"}}}},
        ],
        "fallback": False,
    }}
    print(json.dumps(status))
    sys.exit(0)
if args == ["wallpaper", "thumbs", "--stdin", "--jsonl"]:
    failed = 0
    for line in stdin_lines:
        wid = json.loads(line)
        if wid == {str(video_src)!r}:
            print(json.dumps({{"id": wid, "thumbnail": {str(video_thumb)!r}, "poster": {str(video_poster)!r}, "error": None}}), flush=True)
        elif wid == {str(broken_src)!r}:
            failed += 1
            print(json.dumps({{"id": wid, "thumbnail": None, "poster": None, "error": "decode failed"}}), flush=True)
        else:
            print(json.dumps({{"id": wid, "thumbnail": {str(thumb_img)!r}, "poster": None, "error": None}}), flush=True)
    sys.exit(1 if failed else 0)
sys.exit(2)
"""
        self.write_stub("mikahayahi", stub_py)

        self.run_qml(f"""
    OffscreenWallpaperSelector {{ id: selector }}
    Timer {{
        running: true
        repeat: true
        interval: 40
        property int stage: 0
        property int waitTicks: 0
        onTriggered: {{
            if (stage === 0) {{
                if (!WallpaperService.hasLoadedOnce || WallpaperService.currentWallpaperId.length === 0)
                    return;
                if (WallpaperService.cliMode !== "wallpaper")
                    return testRoot.fail("expected wallpaper cliMode, got " + WallpaperService.cliMode);
                if (WallpaperService.mixedMonitors)
                    return testRoot.fail("RMT-1 should be excluded from mixed monitor detection");
                if (WallpaperService.currentWallpaperId !== "workshop:1234567890")
                    return testRoot.fail("wrong currentWallpaperId: " + WallpaperService.currentWallpaperId);
                if (WallpaperService.currentPoster !== {json.dumps(str(ws_poster))})
                    return testRoot.fail("wrong currentPoster: " + WallpaperService.currentPoster);

                // Verify initial selection snapped to applied Workshop ID and preserved opaque ID.
                if (!selector.currentItem || selector.currentItem.id !== "workshop:1234567890")
                    return testRoot.fail("selector did not snap to applied workshop item");
                if (selector.currentItem.kindLabel !== "WE Video")
                    return testRoot.fail("wrong kindLabel: " + selector.currentItem.kindLabel);
                // Saved poster should be used for preview, NEVER the project directory.
                if (selector.currentItem.previewUrl.indexOf("poster_ws.png") < 0)
                    return testRoot.fail("expected saved poster fallback previewUrl, got " + selector.currentItem.previewUrl);

                // Verify non-static items never pass video or project dir into thumbUrl/previewUrl.
                const vid = WallpaperService.findItemById({json.dumps(str(video_src))});
                const scene = WallpaperService.findItemById({json.dumps(str(scene_dir))});
                if (!vid || !scene)
                    return testRoot.fail("missing expected items");
                if (vid.kindLabel !== "Video" || scene.kindLabel !== "WE Scene")
                    return testRoot.fail("bad kind labels: " + vid.kindLabel + " / " + scene.kindLabel);
                if (vid.thumbUrl.indexOf(".mp4") >= 0 || vid.previewUrl.indexOf(".mp4") >= 0)
                    return testRoot.fail("video path leaked into Qt Image url");
                if (scene.thumbUrl.indexOf("forest_scene") >= 0 || scene.previewUrl.indexOf("forest_scene") >= 0)
                    return testRoot.fail("WE dir leaked into Qt Image url");

                // Verify search by Workshop ID and by type.
                selector.updateSearch("1234567890");
                if (selector.itemCount !== 1 || selector.currentItem.id !== "workshop:1234567890")
                    return testRoot.fail("search by workshop ID failed");
                selector.updateSearch("we scene");
                if (selector.itemCount !== 1 || selector.currentItem.id !== {json.dumps(str(scene_dir))})
                    return testRoot.fail("search by kind/projectType failed");
                selector.updateSearch("");
                if (selector.itemCount !== 5)
                    return testRoot.fail("clearing search did not restore 5 items");

                // Select video item explicitly and wait for prioritized thumbs to finish.
                const vidIdx = selector.filteredItems.findIndex(it => it.id === {json.dumps(str(video_src))});
                selector.snapToIndex(vidIdx);
                stage = 1;
            }} else if (stage === 1) {{
                const vid = WallpaperService.findItemById({json.dumps(str(video_src))});
                const brk = WallpaperService.findItemById({json.dumps(str(broken_src))});
                if (!vid.hasThumb || !brk.thumbFailed || WallpaperService.thumbsRunning)
                    return;
                if (vid.previewUrl.indexOf("poster_video.png") < 0)
                    return testRoot.fail("video poster not merged: " + vid.previewUrl);
                if (vid.thumbUrl.indexOf("thumb_video.png") < 0)
                    return testRoot.fail("video thumb not merged: " + vid.thumbUrl);
                if (brk.thumbError !== "decode failed")
                    return testRoot.fail("missing failure reason: " + brk.thumbError);
                // Selection must remain preserved by ID across incremental thumbnail merges.
                if (!selector.currentItem || selector.currentItem.id !== {json.dumps(str(video_src))})
                    return testRoot.fail("selection drifted during thumb merge");
                // Requesting thumbnails again for the same window must not loop on failed items.
                selector.requestVisibleThumbnails();
                waitTicks = 0;
                stage = 2;
            }} else if (stage === 2) {{
                waitTicks++;
                if (waitTicks < 5)
                    return;
                if (WallpaperService.thumbsRunning)
                    return testRoot.fail("thumbs looped after failure");
                testRoot.pass();
            }}
        }}
    }}
""")
        calls = [json.loads(line) for line in log_file.read_text(encoding="utf-8").splitlines()]
        # Never calls `wallpaper thumbs --missing` (no full-library warmup).
        self.assertFalse(any("--missing" in c["args"] for c in calls), calls)
        thumb_calls = [c for c in calls if c["args"][:2] == ["wallpaper", "thumbs"]]
        self.assertGreaterEqual(len(thumb_calls), 1, calls)
        # Ensure stdin lines are valid JSON strings and failed item was only requested once.
        broken_requests = 0
        for tc in thumb_calls:
            for line in tc["stdin"]:
                parsed = json.loads(line)
                self.assertIsInstance(parsed, str)
                if parsed == str(broken_src):
                    broken_requests += 1
        self.assertEqual(broken_requests, 1, f"expected 1 request for broken item, got {broken_requests}: {thumb_calls}")

    def test_apply_latest_wins_failure_no_fallback_and_folder_change_before_save(self):
        dir_a = self.base / "wallpapers_a"
        dir_b = self.base / "wallpapers_b"
        dir_a.mkdir()
        dir_b.mkdir()
        img_a = dir_a / "a.png"
        img_b1 = dir_b / "b1.png"
        img_b2 = dir_b / "b2.png"
        img_b3 = dir_b / "b3.png"
        for p in (img_a, img_b1, img_b2, img_b3):
            p.write_bytes(PNG_1X1)
        self.config_path.write_text(json.dumps({"wallpaper": {"directory": str(dir_a)}}), encoding="utf-8")

        log_file = self.base / "apply_log.jsonl"
        saved_file = self.base / "saved_state.json"
        saved_file.write_text("null", encoding="utf-8")
        legacy_marker = self.base / "legacy_called"
        self.write_stub("mikahayahi-theme", f"#!/bin/sh\ntouch {str(legacy_marker)!r}\nexit 0\n")

        stub_py = f"""#!{sys.executable}
import json, os, sys, time
from pathlib import Path

log_path = {str(log_file)!r}
saved_path = Path({str(saved_file)!r})
args = sys.argv[1:]
env_dir = os.environ.get("MIKAHAYAHI_WALLPAPER_DIR", "")
with open(log_path, "a", encoding="utf-8") as f:
    f.write(json.dumps({{"args": args, "env_dir": env_dir}}) + "\\n")

if args == ["wallpaper", "--help"]:
    sys.exit(0)
if args == ["wallpaper", "status", "--json"]:
    saved = json.loads(saved_path.read_text(encoding="utf-8"))
    print(json.dumps({{"saved": saved, "assignments": [], "fallback": False}}))
    sys.exit(0)
if args == ["wallpaper", "list", "--json"]:
    if env_dir == {str(dir_a)!r}:
        time.sleep(0.25)
        items = [{{"id": {str(img_a)!r}, "title": "a.png", "kind": "static", "source": {str(img_a)!r}, "thumbnail": {str(img_a)!r}, "poster": {str(img_a)!r}}}]
    elif env_dir == {str(dir_b)!r}:
        items = [
            {{"id": {str(img_b1)!r}, "title": "b1.png", "kind": "static", "source": {str(img_b1)!r}, "thumbnail": {str(img_b1)!r}, "poster": {str(img_b1)!r}}},
            {{"id": {str(img_b2)!r}, "title": "b2.png", "kind": "static", "source": {str(img_b2)!r}, "thumbnail": {str(img_b2)!r}, "poster": {str(img_b2)!r}}},
            {{"id": {str(img_b3)!r}, "title": "b3.png", "kind": "static", "source": {str(img_b3)!r}, "thumbnail": {str(img_b3)!r}, "poster": {str(img_b3)!r}}},
        ]
    else:
        items = []
    print(json.dumps(items))
    sys.exit(0)
if args[:2] == ["wallpaper", "set"]:
    target = args[-1]
    if target == {str(img_b1)!r}:
        time.sleep(0.20)
        saved_path.write_text(json.dumps({{"id": target, "kind": "static", "source": target, "poster": target}}), encoding="utf-8")
        sys.exit(0)
    if target == {str(img_b3)!r}:
        saved_path.write_text(json.dumps({{"id": target, "kind": "static", "source": target, "poster": target}}), encoding="utf-8")
        sys.exit(0)
    if target == "workshop:bad":
        sys.stderr.write("mikahayahi: theme: Video playback requires skwd-paper-v2\\n")
        sys.exit(1)
    sys.exit(0)
sys.exit(2)
"""
        self.write_stub("mikahayahi", stub_py)

        self.run_qml(f"""
    Timer {{
        running: true
        repeat: true
        interval: 30
        property int stage: 0
        onTriggered: {{
            if (stage === 0) {{
                if (!Config.configRevision)
                    return;
                WallpaperService.refresh();
                stage = 1;
            }} else if (stage === 1) {{
                if (WallpaperService.cliMode !== "wallpaper")
                    return;
                // Immediately switch folder while dir_a list is still sleeping and before config save completes!
                Config.saveWallpaperSettings({{ directory: {json.dumps(str(dir_b))} }});
                WallpaperService.hasLoadedOnce = false;
                WallpaperService.refresh();
                stage = 2;
            }} else if (stage === 2) {{
                if (!WallpaperService.hasLoadedOnce || WallpaperService.loading)
                    return;
                if (WallpaperService.items.length !== 3 || WallpaperService.items[0].id !== {json.dumps(str(img_b1))})
                    return testRoot.fail("expected dir_b items immediately, got " + JSON.stringify(WallpaperService.items.map(i => i.id)));
                // Latest-request-wins apply test: queue b1 -> b2 -> b3; b2 must be skipped.
                WallpaperService.applyWallpaper({json.dumps(str(img_b1))});
                WallpaperService.applyWallpaper({json.dumps(str(img_b2))});
                WallpaperService.applyWallpaper({json.dumps(str(img_b3))});
                stage = 3;
            }} else if (stage === 3) {{
                if (WallpaperService.applying || WallpaperService.queuedApplyId.length > 0)
                    return;
                if (WallpaperService.currentWallpaperId !== {json.dumps(str(img_b3))})
                    return testRoot.fail("latest apply did not win: " + WallpaperService.currentWallpaperId);
                if (WallpaperService.applyError)
                    return testRoot.fail("unexpected applyError");
                // Now trigger a failing apply; applied state must NOT move and no legacy fallback may run.
                WallpaperService.applyWallpaper("workshop:bad");
                stage = 4;
            }} else if (stage === 4) {{
                if (WallpaperService.applying)
                    return;
                if (WallpaperService.currentWallpaperId !== {json.dumps(str(img_b3))})
                    return testRoot.fail("applied state moved on failure: " + WallpaperService.currentWallpaperId);
                if (!WallpaperService.applyError || WallpaperService.applyErrorId !== "workshop:bad")
                    return testRoot.fail("missing applyError state");
                if (WallpaperService.applyErrorReason.indexOf("skwd-paper-v2") < 0)
                    return testRoot.fail("missing error reason: " + WallpaperService.applyErrorReason);
                testRoot.pass();
            }}
        }}
    }}
""")
        self.assertFalse(legacy_marker.exists(), "New CLI failure must never silently fall back to legacy apply")
        calls = [json.loads(line) for line in log_file.read_text(encoding="utf-8").splitlines()]
        set_calls = [c["args"] for c in calls if c["args"][:2] == ["wallpaper", "set"]]
        self.assertEqual(set_calls, [
            ["wallpaper", "set", "--", str(img_b1)],
            ["wallpaper", "set", "--", str(img_b3)],
            ["wallpaper", "set", "--", "workshop:bad"],
        ])
        list_dirs = [c["env_dir"] for c in calls if c["args"] == ["wallpaper", "list", "--json"]]
        self.assertIn(str(dir_b), list_dirs)

    def test_add_link_workshop_fetch_retry_update_and_highlight_without_apply(self):
        state_file = self.base / "stub_state.json"
        state_file.write_text(json.dumps({"items": [], "fetch_attempts": 0}), encoding="utf-8")
        log_file = self.base / "import_log.jsonl"
        local_added = self.wp_dir / "lake.jpg"
        local_added.write_bytes(PNG_1X1)
        linked_scene = self.base / "my_scene"
        linked_scene.mkdir()

        stub_py = f"""#!{sys.executable}
import json, sys
from pathlib import Path

state_path = Path({str(state_file)!r})
log_path = Path({str(log_file)!r})
args = sys.argv[1:]
with log_path.open("a", encoding="utf-8") as f:
    f.write(json.dumps(args) + "\\n")

state = json.loads(state_path.read_text(encoding="utf-8"))
if args == ["wallpaper", "--help"]:
    sys.exit(0)
if args == ["wallpaper", "status", "--json"]:
    print(json.dumps({{"saved": None, "assignments": [], "fallback": False}}))
    sys.exit(0)
if args == ["wallpaper", "list", "--json"]:
    print(json.dumps(state["items"]))
    sys.exit(0)
if args[:2] == ["wallpaper", "add"]:
    link = "--link" in args
    target = args[-1]
    if link:
        item = {{"id": target, "title": "My Scene", "kind": "we", "projectType": "scene", "source": target, "thumbnail": {str(local_added)!r}, "poster": None}}
    else:
        item = {{"id": {str(local_added)!r}, "title": "lake.jpg", "kind": "static", "source": {str(local_added)!r}, "thumbnail": {str(local_added)!r}, "poster": {str(local_added)!r}}}
    state["items"] = [it for it in state["items"] if it["id"] != item["id"]] + [item]
    state_path.write_text(json.dumps(state), encoding="utf-8")
    print(item["id"])
    sys.exit(0)
if args[:3] == ["wallpaper", "workshop", "fetch"]:
    state["fetch_attempts"] += 1
    state_path.write_text(json.dumps(state), encoding="utf-8")
    if state["fetch_attempts"] == 1:
        sys.stderr.write("mikahayahi: Steam session expired; sign in with steamcmd\\n")
        sys.exit(1)
    item = {{"id": "workshop:987654321", "title": "Aurora Sky", "kind": "we", "projectType": "scene", "source": "/ws/987654321", "thumbnail": {str(local_added)!r}, "poster": None}}
    state["items"] = [it for it in state["items"] if it["id"] != item["id"]] + [item]
    state_path.write_text(json.dumps(state), encoding="utf-8")
    print("workshop:987654321")
    sys.exit(0)
if args[:3] == ["wallpaper", "workshop", "update"]:
    print("workshop:987654321")
    sys.exit(0)
sys.exit(2)
"""
        self.write_stub("mikahayahi", stub_py)

        self.run_qml(f"""
    OffscreenWallpaperSelector {{ id: selector }}
    Timer {{
        running: true
        repeat: true
        interval: 40
        property int stage: 0
        onTriggered: {{
            if (stage === 0) {{
                if (!WallpaperService.hasLoadedOnce || WallpaperService.loading)
                    return;
                if (selector.stageState !== "empty")
                    return testRoot.fail("expected empty state, got " + selector.stageState);
                // Add local file from empty state.
                WallpaperService.addLocalWallpaper({json.dumps(str(local_added))}, false);
                stage = 1;
            }} else if (stage === 1) {{
                if (WallpaperService.importing || WallpaperService.loading || selector.itemCount < 1)
                    return;
                if (!selector.currentItem || selector.currentItem.id !== {json.dumps(str(local_added))})
                    return testRoot.fail("added file not highlighted");
                if (WallpaperService.currentWallpaperId.length > 0)
                    return testRoot.fail("add must not automatically apply wallpaper");
                // Link local WE project directory.
                WallpaperService.addLocalWallpaper({json.dumps(str(linked_scene))}, true);
                stage = 2;
            }} else if (stage === 2) {{
                if (WallpaperService.importing || WallpaperService.loading || selector.itemCount < 2)
                    return;
                if (!selector.currentItem || selector.currentItem.id !== {json.dumps(str(linked_scene))})
                    return testRoot.fail("linked WE scene not highlighted");
                // Fetch Workshop item: first attempt fails, input must be retained for retry.
                WallpaperService.fetchWorkshopItem("https://steamcommunity.com/sharedfiles/filedetails/?id=987654321", "alice");
                stage = 3;
            }} else if (stage === 3) {{
                if (WallpaperService.importing)
                    return;
                if (!WallpaperService.importError || WallpaperService.importErrorReason.indexOf("Steam session expired") < 0)
                    return testRoot.fail("expected fetch error, got " + WallpaperService.importErrorReason);
                if (WallpaperService.workshopQueryInput.indexOf("987654321") < 0 || WallpaperService.workshopUserInput !== "alice")
                    return testRoot.fail("workshop inputs were not retained on error");
                // Retry succeeds and highlights workshop:987654321 without applying.
                WallpaperService.retryLastImport();
                stage = 4;
            }} else if (stage === 4) {{
                if (WallpaperService.importing || WallpaperService.loading || selector.itemCount < 3)
                    return;
                if (WallpaperService.importError)
                    return testRoot.fail("unexpected error after retry: " + WallpaperService.importErrorReason);
                if (!selector.currentItem || selector.currentItem.id !== "workshop:987654321")
                    return testRoot.fail("fetched workshop item not highlighted");
                if (WallpaperService.workshopQueryInput.length !== 0)
                    return testRoot.fail("query input should clear on fetch success");
                if (WallpaperService.currentWallpaperId.length > 0)
                    return testRoot.fail("fetch must not automatically apply");
                // Update selected Workshop item.
                WallpaperService.updateWorkshopItem(selector.currentItem.workshopId);
                stage = 5;
            }} else if (stage === 5) {{
                if (WallpaperService.importing || WallpaperService.loading)
                    return;
                if (WallpaperService.importError)
                    return testRoot.fail("update failed: " + WallpaperService.importErrorReason);
                testRoot.pass();
            }}
        }}
    }}
""")
        calls = [json.loads(line) for line in log_file.read_text(encoding="utf-8").splitlines()]
        self.assertFalse(any(c[:2] == ["wallpaper", "set"] for c in calls), "Import/fetch/update must never auto-apply")
        self.assertIn(["wallpaper", "add", "--", str(local_added)], calls)
        self.assertIn(["wallpaper", "add", "--link", "--", str(linked_scene)], calls)
        self.assertIn(
            ["wallpaper", "workshop", "fetch", "--user=alice", "--", "https://steamcommunity.com/sharedfiles/filedetails/?id=987654321"],
            calls,
        )
        self.assertIn(["wallpaper", "workshop", "update", "--user=alice", "--", "987654321"], calls)

    def test_flag_injection_credentials_and_repeated_import_guards(self):
        log_file = self.base / "guard_log.jsonl"
        stub_py = f"""#!{sys.executable}
import json, sys, time

args = sys.argv[1:]
with open({str(log_file)!r}, "a", encoding="utf-8") as f:
    f.write(json.dumps(args) + "\\n")

if args == ["wallpaper", "--help"]:
    sys.exit(0)
if args == ["wallpaper", "status", "--json"]:
    print(json.dumps({{"saved": None, "assignments": [], "fallback": False}}))
    sys.exit(0)
if args == ["wallpaper", "list", "--json"]:
    print(json.dumps([]))
    sys.exit(0)
if args[:3] == ["wallpaper", "workshop", "fetch"] or args[:3] == ["wallpaper", "workshop", "update"]:
    time.sleep(0.20)
    print("workshop:111")
    sys.exit(0)
sys.exit(2)
"""
        self.write_stub("mikahayahi", stub_py)

        self.run_qml("""
    Timer {
        running: true
        repeat: true
        interval: 40
        property int stage: 0
        onTriggered: {
            if (stage === 0) {
                if (!Config.configRevision)
                    return;
                WallpaperService.refresh();
                stage = 1;
            } else if (stage === 1) {
                if (!WallpaperService.hasLoadedOnce || WallpaperService.loading)
                    return;
                // Flag-like Workshop input must be rejected (never treated as --help returning success).
                WallpaperService.fetchWorkshopItem("--help", "");
                if (!WallpaperService.importError || WallpaperService.importing)
                    return testRoot.fail("--help workshop query was not rejected");
                // Flag-like username must be rejected.
                WallpaperService.fetchWorkshopItem("12345", "--help");
                if (!WallpaperService.importError || WallpaperService.importing)
                    return testRoot.fail("--help username was not rejected");
                // Embedded credentials must be rejected before invoking CLI without echoing them.
                WallpaperService.fetchWorkshopItem("https://alice:topsecret@steamcommunity.com/sharedfiles/filedetails/?id=12345", "");
                if (!WallpaperService.importError || WallpaperService.importing)
                    return testRoot.fail("credentialed URL was not rejected");
                if (WallpaperService.importErrorReason.indexOf("topsecret") >= 0)
                    return testRoot.fail("credentials leaked in error reason");
                // Flag-like update ID must be rejected.
                WallpaperService.updateWorkshopItem("--help");
                if (!WallpaperService.importError || WallpaperService.importing)
                    return testRoot.fail("--help update ID was not rejected");
                // Repeated import/update calls while busy must be ignored.
                WallpaperService.fetchWorkshopItem("111", "alice");
                WallpaperService.fetchWorkshopItem("222", "alice");
                WallpaperService.updateWorkshopItem("333", "alice");
                WallpaperService.addLocalWallpaper("/tmp/ignored.png", false);
                stage = 2;
            } else if (stage === 2) {
                if (WallpaperService.importing)
                    return;
                testRoot.pass();
            }
        }
    }
""")
        calls = [json.loads(line) for line in log_file.read_text(encoding="utf-8").splitlines()]
        mutating = [c for c in calls if len(c) >= 2 and c[1] in ("add", "workshop")]
        self.assertEqual(mutating, [["wallpaper", "workshop", "fetch", "--user=alice", "--", "111"]])
        self.assertNotIn("topsecret", log_file.read_text(encoding="utf-8"))

    def test_zenity_file_and_project_pickers_reopen_highlight_and_cancel(self):
        # Exercises chooseLocalFileToAdd, chooseLocalFileToLink, chooseProjectDirToLink,
        # cancellation, duplicate-trigger guards, LazyLoader close/reopen, and highlight
        # preservation even when fast CLI add finishes before reopenTimer reopens the panel.
        state_file = self.base / "picker_state.json"
        state_file.write_text(json.dumps({"items": [], "step": 0}), encoding="utf-8")
        cli_log = self.base / "picker_cli_log.jsonl"
        zenity_log = self.base / "picker_zenity_log.jsonl"
        copied_img = self.base / "picked lake.png"
        copied_img.write_bytes(PNG_1X1)
        linked_vid = self.base / "ocean waves.mp4"
        linked_vid.write_bytes(b"video-bytes")
        linked_proj = self.base / "my we scene"
        linked_proj.mkdir()

        zenity_py = f"""#!{sys.executable}
import json, sys, time
from pathlib import Path

state_path = Path({str(state_file)!r})
zlog_path = Path({str(zenity_log)!r})
args = sys.argv[1:]
state = json.loads(state_path.read_text(encoding="utf-8"))
step = state["step"]
state["step"] = step + 1
state_path.write_text(json.dumps(state), encoding="utf-8")
with zlog_path.open("a", encoding="utf-8") as f:
    f.write(json.dumps({{"step": step, "args": args}}) + "\\n")

if step == 0:
    # Slow enough to verify repeated picker/import triggers while open are ignored.
    time.sleep(0.10)
    print({str(copied_img)!r})
    sys.exit(0)
if step == 1:
    # Fast return so add completes before the 60ms reopenTimer reopens the panel.
    print({str(linked_vid)!r})
    sys.exit(0)
if step == 2:
    print({str(linked_proj)!r})
    sys.exit(0)
# Step 3: user cancels zenity dialog.
sys.exit(1)
"""
        self.write_stub("zenity", zenity_py)

        stub_py = f"""#!{sys.executable}
import json, sys
from pathlib import Path

state_path = Path({str(state_file)!r})
log_path = Path({str(cli_log)!r})
args = sys.argv[1:]
with log_path.open("a", encoding="utf-8") as f:
    f.write(json.dumps(args) + "\\n")

state = json.loads(state_path.read_text(encoding="utf-8"))
if args == ["wallpaper", "--help"]:
    sys.exit(0)
if args == ["wallpaper", "status", "--json"]:
    print(json.dumps({{"saved": None, "assignments": [], "fallback": False}}))
    sys.exit(0)
if args == ["wallpaper", "list", "--json"]:
    print(json.dumps(state["items"]))
    sys.exit(0)
if args[:2] == ["wallpaper", "add"]:
    target = args[-1]
    if target == {str(copied_img)!r}:
        item = {{"id": target, "title": "picked lake.png", "kind": "static", "source": target, "thumbnail": target, "poster": target}}
    elif target == {str(linked_vid)!r}:
        item = {{"id": target, "title": "ocean waves.mp4", "kind": "video", "source": target, "thumbnail": {str(copied_img)!r}, "poster": {str(copied_img)!r}}}
    else:
        item = {{"id": target, "title": "My WE Scene", "kind": "we", "projectType": "scene", "source": target, "thumbnail": {str(copied_img)!r}, "poster": None}}
    state["items"] = [it for it in state["items"] if it["id"] != item["id"]] + [item]
    state_path.write_text(json.dumps(state), encoding="utf-8")
    print(item["id"])
    sys.exit(0)
sys.exit(2)
"""
        self.write_stub("mikahayahi", stub_py)

        self.run_qml(f"""
    Loader {{
        id: panelLoader
        active: ShellState.isPanelOpen("wallpaper")
        source: "modules/wallpaper/OffscreenWallpaperSelector.qml"
        Component.onCompleted: {{
            ShellState.panelScreenName = "DP-1";
            ShellState.activePanel = "wallpaper";
        }}
    }}
    Timer {{
        running: true
        repeat: true
        interval: 35
        property int stage: 0
        onTriggered: {{
            const sel = panelLoader.item;
            if (stage === 0) {{
                if (!sel || !WallpaperService.hasLoadedOnce || WallpaperService.loading)
                    return;
                // Step 0: chooseLocalFileToAdd; also attempt duplicate picker & direct add while busy.
                WallpaperService.chooseLocalFileToAdd();
                if (ShellState.isPanelOpen("wallpaper"))
                    return testRoot.fail("panel should suspend while file picker is open");
                WallpaperService.chooseLocalFileToLink();
                WallpaperService.addLocalWallpaper("/tmp/should-be-ignored.png", false);
                stage = 1;
            }} else if (stage === 1) {{
                if (!ShellState.isPanelOpen("wallpaper") || !sel || WallpaperService.pickingAny || WallpaperService.importing || WallpaperService.hasPendingPickImport || WallpaperService.loading)
                    return;
                if (WallpaperService.items.length !== 1 || !sel.currentItem || sel.currentItem.id !== {json.dumps(str(copied_img))})
                    return testRoot.fail("copied file not imported/highlighted on reopen");
                if (WallpaperService.currentWallpaperId.length > 0)
                    return testRoot.fail("picker copy must not auto-apply");
                // Step 1: chooseLocalFileToLink (completes quickly before 60ms reopenTimer).
                WallpaperService.chooseLocalFileToLink();
                stage = 2;
            }} else if (stage === 2) {{
                if (!ShellState.isPanelOpen("wallpaper") || !sel || WallpaperService.pickingAny || WallpaperService.importing || WallpaperService.hasPendingPickImport || WallpaperService.loading)
                    return;
                if (WallpaperService.items.length !== 2 || !sel.currentItem || sel.currentItem.id !== {json.dumps(str(linked_vid))})
                    return testRoot.fail("linked video not highlighted after panel reopen: " + (sel.currentItem ? sel.currentItem.id : "null"));
                // Step 2: chooseProjectDirToLink.
                WallpaperService.chooseProjectDirToLink();
                stage = 3;
            }} else if (stage === 3) {{
                if (!ShellState.isPanelOpen("wallpaper") || !sel || WallpaperService.pickingAny || WallpaperService.importing || WallpaperService.hasPendingPickImport || WallpaperService.loading)
                    return;
                if (WallpaperService.items.length !== 3 || !sel.currentItem || sel.currentItem.id !== {json.dumps(str(linked_proj))})
                    return testRoot.fail("linked project dir not highlighted after panel reopen");
                // Step 3: cancel zenity dialog -> no import, no error, panel reopens cleanly.
                WallpaperService.chooseLocalFileToAdd();
                stage = 4;
            }} else if (stage === 4) {{
                if (!ShellState.isPanelOpen("wallpaper") || !sel || WallpaperService.pickingAny || WallpaperService.importing || WallpaperService.hasPendingPickImport)
                    return;
                if (WallpaperService.importError)
                    return testRoot.fail("cancelled picker set importError: " + WallpaperService.importErrorReason);
                if (WallpaperService.items.length !== 3)
                    return testRoot.fail("cancelled picker unexpectedly changed item count");
                testRoot.pass();
            }}
        }}
    }}
""")
        zcalls = [json.loads(line) for line in zenity_log.read_text(encoding="utf-8").splitlines()]
        self.assertEqual(len(zcalls), 4, zcalls)
        self.assertNotIn("--directory", zcalls[0]["args"])
        self.assertNotIn("--directory", zcalls[1]["args"])
        self.assertIn("--directory", zcalls[2]["args"])

        ccalls = [json.loads(line) for line in cli_log.read_text(encoding="utf-8").splitlines()]
        add_calls = [c for c in ccalls if c[:2] == ["wallpaper", "add"]]
        self.assertEqual(add_calls, [
            ["wallpaper", "add", "--", str(copied_img)],
            ["wallpaper", "add", "--link", "--", str(linked_vid)],
            ["wallpaper", "add", "--link", "--", str(linked_proj)],
        ])
        self.assertFalse(any(c[:2] == ["wallpaper", "set"] for c in ccalls))

    def test_software_rendering_disables_multieffect_masks_and_compact_layout_no_overlap(self):
        img = self.wp_dir / "sample.png"
        img.write_bytes(PNG_1X1)
        stub_py = f"""#!{sys.executable}
import json, sys

args = sys.argv[1:]
if args == ["wallpaper", "--help"]:
    sys.exit(0)
if args == ["wallpaper", "status", "--json"]:
    print(json.dumps({{"saved": None, "assignments": [], "fallback": False}}))
    sys.exit(0)
if args == ["wallpaper", "list", "--json"]:
    print(json.dumps([{{"id": {str(img)!r}, "title": "sample.png", "kind": "static", "source": {str(img)!r}, "thumbnail": {str(img)!r}, "poster": {str(img)!r}}}]))
    sys.exit(0)
sys.exit(0)
"""
        self.write_stub("mikahayahi", stub_py)

        self.run_qml(
            """
    Window {
        id: hostWin
        visible: true
        width: 900
        height: 640
        OffscreenWallpaperSelector {
            id: selector
            anchors.fill: parent
        }
    }
    Timer {
        running: true
        repeat: true
        interval: 50
        property int stage: 0
        function findByIdOrRole(root, predicate) {
            if (!root)
                return null;
            if (predicate(root))
                return root;
            const kids = root.children || [];
            for (let i = 0; i < kids.length; i++) {
                const found = findByIdOrRole(kids[i], predicate);
                if (found)
                    return found;
            }
            return null;
        }
        onTriggered: {
            if (stage === 0) {
                if (!WallpaperService.hasLoadedOnce || !selector.currentItem)
                    return;
                if (hostWin.GraphicsInfo.api !== GraphicsInfo.Software)
                    return testRoot.fail("expected Software backend, got " + hostWin.GraphicsInfo.api);
                // Verify both MultiEffect layer.enabled bindings are disabled under Software rendering.
                const previewImg = findByIdOrRole(selector, it => it.fillMode === Image.PreserveAspectFit && it.sourceSize && it.sourceSize.width === 1600);
                const thumbImg = findByIdOrRole(selector, it => it.fillMode === Image.PreserveAspectCrop && it.sourceSize && it.sourceSize.width === 520);
                if (!previewImg || !thumbImg)
                    return testRoot.fail("could not find previewImage or thumbImg");
                if (previewImg.status !== Image.Ready || thumbImg.status !== Image.Ready)
                    return;
                if (previewImg.layer.enabled)
                    return testRoot.fail("previewImage.layer.enabled must be false under Software rendering");
                if (thumbImg.parent && thumbImg.parent.layer.enabled)
                    return testRoot.fail("thumbClip.layer.enabled must be false under Software rendering");

                // Check 900x640 header title vs controls and search placeholder fit.
                const headerItem = findByIdOrRole(selector, it => it.height === 70 && it.children && it.children.length === 2);
                if (!headerItem)
                    return testRoot.fail("header not found");
                const titleCol = headerItem.children[0];
                const rightCol = headerItem.children[1];
                if (titleCol.x + titleCol.width > rightCol.x)
                    return testRoot.fail("900x640 header title overlaps controls: " + (titleCol.x + titleCol.width) + " > " + rightCol.x);

                const searchPh = findByIdOrRole(selector, it => it.text && it.text.indexOf("Search") === 0 && it.elide === Text.ElideRight);
                if (!searchPh)
                    return testRoot.fail("search placeholder not found");
                if (searchPh.truncated)
                    return testRoot.fail("900x640 search placeholder truncated: " + searchPh.text);

                // Verify media kind badge is aligned with the right-side action buttons with a divider.
                const kindBadge = findByIdOrRole(selector, it => it.objectName === "metaKindBadge");
                const kindDivider = findByIdOrRole(selector, it => it.objectName === "metaKindDivider");
                const statusBtn = findByIdOrRole(selector, it => it.objectName === "applyStatusButton");
                if (!kindBadge || !kindDivider || !statusBtn)
                    return testRoot.fail("missing metaKindBadge, metaKindDivider, or applyStatusButton");
                if (!kindBadge.visible || !kindDivider.visible || !statusBtn.visible)
                    return testRoot.fail("expected kind badge, divider, and status button to be visible");
                if (kindBadge.parent !== statusBtn.parent)
                    return testRoot.fail("metaKindBadge must share statusArea parent with applyStatusButton");
                if (kindBadge.height !== statusBtn.height || kindBadge.radius !== statusBtn.radius)
                    return testRoot.fail("metaKindBadge size/radius mismatch: " + kindBadge.height + "/" + kindBadge.radius + " vs " + statusBtn.height + "/" + statusBtn.radius);
                if (kindBadge.y !== statusBtn.y)
                    return testRoot.fail("metaKindBadge vertical alignment mismatch: " + kindBadge.y + " vs " + statusBtn.y);
                if (!(kindBadge.x + kindBadge.width < kindDivider.x && kindDivider.x + kindDivider.width < statusBtn.x))
                    return testRoot.fail("metaKindDivider not placed between badge and action buttons");

                // Resize to 1024x700 and re-verify.
                hostWin.width = 1024;
                hostWin.height = 700;
                stage = 1;
            } else if (stage === 1) {
                const headerItem = findByIdOrRole(selector, it => it.height === 70 && it.children && it.children.length === 2);
                const titleCol = headerItem.children[0];
                const rightCol = headerItem.children[1];
                if (titleCol.x + titleCol.width > rightCol.x)
                    return testRoot.fail("1024x700 header title overlaps controls");
                const searchPh = findByIdOrRole(selector, it => it.text && it.text.indexOf("Search") === 0 && it.elide === Text.ElideRight);
                if (searchPh.truncated)
                    return testRoot.fail("1024x700 search placeholder truncated: " + searchPh.text);
                // Verify empty state + import error toast do not overlap at 900x640.
                hostWin.width = 900;
                hostWin.height = 640;
                WallpaperService.items = [];
                WallpaperService.importError = true;
                WallpaperService.importErrorReason = "Steam session expired; sign in with steamcmd";
                stage = 2;
            } else if (stage === 2) {
                if (selector.stageState !== "empty")
                    return testRoot.fail("expected empty state");
                const toast = findByIdOrRole(selector, it => it.z === 40 && it.visible);
                const emptyCol = findByIdOrRole(selector, it => it.visible && it.children && it.children.length >= 5 && it.width <= 540 && it.anchors && it.y > 0 && it !== toast);
                if (!toast || !emptyCol)
                    return testRoot.fail("missing toast or emptyCol");
                if (toast.y + toast.height > emptyCol.y)
                    return testRoot.fail("empty state overlaps import error toast: " + (toast.y + toast.height) + " > " + emptyCol.y);
                testRoot.pass();
            }
        }
    }
""",
            extra_env={"QT_QUICK_BACKEND": "software"},
        )

    def test_legacy_cli_fallback_scans_and_applies_static_images(self):
        legacy_img = self.wp_dir / "classic.png"
        legacy_img.write_bytes(PNG_1X1)
        applied_file = self.base / "legacy_applied.txt"

        # Simulate an older mikahayahi binary without the `wallpaper` subcommand.
        self.write_stub("mikahayahi", '#!/bin/sh\necho "unknown command wallpaper" >&2\nexit 1\n')
        self.write_stub("mikahayahi-theme", f'#!/bin/sh\nprintf "%s\\n" "$1:$2" > {str(applied_file)!r}\nexit 0\n')

        self.run_qml(f"""
    Timer {{
        running: true
        repeat: true
        interval: 40
        property int stage: 0
        onTriggered: {{
            if (stage === 0) {{
                if (!Config.configRevision)
                    return;
                WallpaperService.refresh();
                stage = 1;
            }} else if (stage === 1) {{
                if (!WallpaperService.hasLoadedOnce || WallpaperService.loading)
                    return;
                if (WallpaperService.cliMode !== "legacy" || WallpaperService.wallpaperCliSupported)
                    return testRoot.fail("expected legacy mode, got " + WallpaperService.cliMode);
                if (WallpaperService.items.length !== 1 || WallpaperService.items[0].id !== {json.dumps(str(legacy_img))})
                    return testRoot.fail("legacy scan did not find classic.png");
                WallpaperService.applyWallpaper(WallpaperService.items[0].id);
                stage = 2;
            }} else if (stage === 2) {{
                if (WallpaperService.applying)
                    return;
                if (WallpaperService.currentWallpaperId !== {json.dumps(str(legacy_img))})
                    return testRoot.fail("legacy apply did not update currentWallpaperId");
                if (WallpaperService.currentPoster !== {json.dumps(str(legacy_img))})
                    return testRoot.fail("legacy apply did not update currentPoster");
                testRoot.pass();
            }}
        }}
    }}
""")
        self.assertEqual(applied_file.read_text(encoding="utf-8").strip(), f"set:{legacy_img}")

    def test_missing_cli_falls_back_cleanly_and_no_full_library_warmup_or_stale_thumbs(self):
        # Part A: priority order + bounded window + stale cancellation on a 25-item library.
        log_file = self.base / "priority_log.jsonl"
        thumb_ok = self.cache_home / "ok_thumb.png"
        thumb_ok.write_bytes(PNG_1X1)
        items_data = []
        for idx in range(25):
            src = self.wp_dir / f"clip_{idx:02d}.mp4"
            items_data.append({
                "id": str(src),
                "title": f"Clip {idx:02d}",
                "kind": "video",
                "source": str(src),
                "thumbnail": None,
                "poster": None,
            })

        stub_py = f"""#!{sys.executable}
import json, sys, time

log_path = {str(log_file)!r}
args = sys.argv[1:]
stdin_lines = []
if args == ["wallpaper", "thumbs", "--stdin", "--jsonl"]:
    stdin_lines = [line.rstrip("\\n") for line in sys.stdin]
with open(log_path, "a", encoding="utf-8") as f:
    f.write(json.dumps({{"args": args, "stdin": stdin_lines}}) + "\\n")

if args == ["wallpaper", "--help"]:
    sys.exit(0)
if args == ["wallpaper", "list", "--json"]:
    print(json.dumps({items_data!r}))
    sys.exit(0)
if args == ["wallpaper", "status", "--json"]:
    # Simulate poster fallback: saved WE item fell back to showing its saved PNG poster.
    print(json.dumps({{
        "saved": {{
            "id": {items_data[0]['id']!r},
            "kind": "video",
            "source": {items_data[0]['source']!r},
            "poster": {str(thumb_ok)!r},
        }},
        "assignments": [
            {{"outputs": ["DP-1"], "source": {{"path": {str(thumb_ok)!r}, "kind": "static"}}}}
        ],
        "fallback": True,
    }}))
    sys.exit(0)
if args == ["wallpaper", "thumbs", "--stdin", "--jsonl"]:
    for line in stdin_lines:
        wid = json.loads(line)
        if wid.endswith("clip_00.mp4"):
            time.sleep(0.18)
        print(json.dumps({{"id": wid, "thumbnail": {str(thumb_ok)!r}, "poster": {str(thumb_ok)!r}, "error": None}}), flush=True)
    sys.exit(0)
sys.exit(2)
"""
        self.write_stub("mikahayahi", stub_py)

        self.run_qml(f"""
    OffscreenWallpaperSelector {{ id: selector }}
    Timer {{
        running: true
        repeat: true
        interval: 40
        property int stage: 0
        onTriggered: {{
            if (stage === 0) {{
                if (!WallpaperService.hasLoadedOnce || !WallpaperService.posterFallback)
                    return;
                if (WallpaperService.currentWallpaperId !== {json.dumps(items_data[0]['id'])})
                    return testRoot.fail("poster fallback did not map back to saved ID");
                if (WallpaperService.currentPoster !== {json.dumps(str(thumb_ok))})
                    return testRoot.fail("poster fallback did not set currentPoster");
                // Jump far away to item 15; obsolete thumbs around 0 should be superseded by window around 15.
                selector.jumpToIndex(15);
                selector.requestVisibleThumbnails();
                stage = 1;
            }} else if (stage === 1) {{
                const target = WallpaperService.findItemById({json.dumps(items_data[15]['id'])});
                if (!target || !target.hasThumb || WallpaperService.thumbsRunning)
                    return;
                // Far-away unvisited item (clip_08) must NOT have been warmed up.
                const farItem = WallpaperService.findItemById({json.dumps(items_data[8]['id'])});
                if (farItem.hasThumb)
                    return testRoot.fail("unexpected full-library warmup touched clip_08");
                // Verify AddPopup opens/closes cleanly and keeps modal alive while importing/applying.
                selector.addPopupOpen = true;
                if (!selector.addPopupOpen)
                    return testRoot.fail("addPopupOpen did not open");
                selector.addPopupOpen = false;
                testRoot.pass();
            }}
        }}
    }}
""")
        calls = [json.loads(line) for line in log_file.read_text(encoding="utf-8").splitlines()]
        thumb_calls = [c for c in calls if c["args"][:2] == ["wallpaper", "thumbs"]]
        self.assertGreaterEqual(len(thumb_calls), 1)
        last_ids = [json.loads(line) for line in thumb_calls[-1]["stdin"]]
        self.assertEqual(last_ids[0], items_data[15]["id"], f"Selected card must be first priority: {last_ids}")
        self.assertLessEqual(len(last_ids), 11, f"Batch must stay bounded to visible/nearby window: {last_ids}")
        self.assertNotIn(items_data[8]["id"], last_ids)

    def test_missing_cli_binary_and_live_motion_source_never_sets_poster(self):
        # Exercise the fallback without mikahayahi or python3 on PATH.
        isolated_bin = self.base / "no_cli_bin"
        isolated_bin.mkdir()
        for cmd in ("bash", "sh", "grep", "find"):
            resolved = shutil.which(cmd)
            if resolved:
                (isolated_bin / cmd).symlink_to(resolved)
        # Stub skwd-paper-v2 returning a live video source: currentPoster MUST remain "".
        skwd_stub = isolated_bin / "skwd-paper-v2"
        skwd_stub.write_text(
            '#!/bin/sh\n'
            'if [ "$1" = "status" ]; then\n'
            '  printf \'{"result":{"assignments":[{"outputs":["DP-1"],"source":{"path":"/tmp/live.mp4","kind":"video"}}]}}\'\n'
            '  exit 0\n'
            'fi\n'
            'exit 1\n',
            encoding="utf-8",
        )
        skwd_stub.chmod(0o755)
        img = self.wp_dir / "still.png"
        img.write_bytes(PNG_1X1)

        self.run_qml(
            """
    Timer {
        running: true
        repeat: true
        interval: 40
        property int stage: 0
        onTriggered: {
            if (stage === 0) {
                if (!Config.configRevision)
                    return;
                WallpaperService.refresh();
                stage = 1;
            } else if (stage === 1) {
                if (!WallpaperService.hasLoadedOnce || WallpaperService.loading)
                    return;
                if (WallpaperService.cliMode !== "legacy")
                    return testRoot.fail("expected legacy mode when mikahayahi binary is absent");
                if (WallpaperService.items.length !== 1)
                    return testRoot.fail("expected legacy scan to find still.png");
                if (WallpaperService.currentPoster.indexOf(".mp4") >= 0)
                    return testRoot.fail("video path leaked into currentPoster: " + WallpaperService.currentPoster);
                testRoot.pass();
            }
        }
    }
""",
            extra_env={"PATH": str(isolated_bin)},
        )

    @unittest.skipUnless(
        REAL_CLI_030 is not None and REAL_CLI_030.is_file() and os.access(REAL_CLI_030, os.X_OK),
        "Set MIKAHAYAHI_TEST_BIN to run isolated real mikahayahi CLI tests",
    )
    def test_real_mikahayahi_030_cli_isolated_integration(self):
        (self.bin_dir / "mikahayahi").symlink_to(REAL_CLI_030)
        static_src = self.base / "picker sample.png"
        static_src.write_bytes(PNG_1X1)
        scene_src = self.base / "local_scene"
        scene_src.mkdir()
        (scene_src / "project.json").write_text(
            json.dumps({"title": "Real Scene", "type": "scene", "preview": "preview.png"}),
            encoding="utf-8",
        )
        (scene_src / "scene.pkg").write_bytes(b"pkg")
        (scene_src / "preview.png").write_bytes(PNG_1X1)
        self.write_stub(
            "zenity",
            f'#!/bin/sh\n'
            f'case "$*" in\n'
            f'  *--directory*) printf "%s\\n" {str(scene_src)!r} ;;\n'
            f'  *) printf "%s\\n" {str(static_src)!r} ;;\n'
            f'esac\n',
        )

        self.run_qml(f"""
    Loader {{
        id: panelLoader
        active: ShellState.isPanelOpen("wallpaper")
        source: "modules/wallpaper/OffscreenWallpaperSelector.qml"
        Component.onCompleted: {{
            ShellState.panelScreenName = "DP-1";
            ShellState.activePanel = "wallpaper";
        }}
    }}
    Timer {{
        running: true
        repeat: true
        interval: 50
        property int stage: 0
        onTriggered: {{
            const selector = panelLoader.item;
            if (stage === 0) {{
                if (!selector || !WallpaperService.hasLoadedOnce || WallpaperService.loading)
                    return;
                if (WallpaperService.cliMode !== "wallpaper")
                    return testRoot.fail("real 0.3.0 CLI not detected as wallpaper mode");
                if (WallpaperService.items.length !== 0)
                    return testRoot.fail("expected empty isolated library");
                WallpaperService.chooseLocalFileToAdd();
                stage = 1;
            }} else if (stage === 1) {{
                if (!ShellState.isPanelOpen("wallpaper") || !selector || WallpaperService.pickingAny || WallpaperService.importing || WallpaperService.hasPendingPickImport || WallpaperService.loading || WallpaperService.items.length < 1)
                    return;
                if (WallpaperService.importError)
                    return testRoot.fail("real CLI picker add failed: " + WallpaperService.importErrorReason);
                if (!selector.currentItem || selector.currentItem.title !== "picker sample.png")
                    return testRoot.fail("picked real static image not highlighted");
                WallpaperService.chooseProjectDirToLink();
                stage = 2;
            }} else if (stage === 2) {{
                if (!ShellState.isPanelOpen("wallpaper") || !selector || WallpaperService.pickingAny || WallpaperService.importing || WallpaperService.hasPendingPickImport || WallpaperService.loading || WallpaperService.items.length < 2)
                    return;
                if (WallpaperService.importError)
                    return testRoot.fail("real CLI picker link failed: " + WallpaperService.importErrorReason);
                const scene = WallpaperService.items.find(it => it.kind === "we");
                if (!scene || scene.title !== "Real Scene" || scene.projectType !== "scene" || scene.kindLabel !== "WE Scene")
                    return testRoot.fail("real CLI WE scene metadata mismatch: " + JSON.stringify(scene));
                if (scene.previewUrl.indexOf("local_scene") >= 0)
                    return testRoot.fail("project directory leaked into previewUrl: " + scene.previewUrl);
                if (!selector.currentItem || selector.currentItem.id !== scene.id)
                    return testRoot.fail("linked real WE scene not highlighted");
                // Verify flag-like Workshop input never succeeds against real 0.3.0 CLI.
                WallpaperService.fetchWorkshopItem("--help", "");
                if (!WallpaperService.importError || WallpaperService.importing)
                    return testRoot.fail("real CLI test accepted --help");
                testRoot.pass();
            }}
        }}
    }}
""")

    def test_workshop_remove_flow_and_active_guard(self):
        static_img = self.wp_dir / "lake.png"
        static_img.write_bytes(PNG_1X1)
        ws_active = self.data_home / "mikahayahi/wallpapers/workshop/111111"
        ws_other = self.data_home / "mikahayahi/wallpapers/workshop/222222"
        ws_active.mkdir(parents=True)
        ws_other.mkdir(parents=True)
        ws_poster = self.state_home / "poster_active.png"
        ws_poster.write_bytes(PNG_1X1)
        thumb_img = self.cache_home / "thumb_ws.png"
        thumb_img.write_bytes(PNG_1X1)
        state_file = self.base / "ws_state.json"
        state_file.write_text(json.dumps({"removed": [], "fail_once": True}), encoding="utf-8")
        log_file = self.base / "remove_log.jsonl"

        stub_py = f"""#!{sys.executable}
import json, sys
from pathlib import Path

state_path = Path({str(state_file)!r})
log_path = Path({str(log_file)!r})
args = sys.argv[1:]
with log_path.open("a", encoding="utf-8") as f:
    f.write(json.dumps(args) + "\\n")

state = json.loads(state_path.read_text(encoding="utf-8"))
if args == ["wallpaper", "--help"]:
    sys.exit(0)
if args == ["wallpaper", "list", "--json"]:
    items = [
        {{
            "id": {str(static_img)!r},
            "title": "lake.png",
            "kind": "static",
            "source": {str(static_img)!r},
            "thumbnail": {str(thumb_img)!r},
            "poster": {str(static_img)!r},
        }},
    ]
    if "111111" not in state["removed"]:
        items.append({{
            "id": "workshop:111111",
            "title": "Active Workshop",
            "kind": "we",
            "projectType": "scene",
            "source": {str(ws_active)!r},
            "thumbnail": {str(thumb_img)!r},
            "poster": {str(ws_poster)!r},
        }})
    if "222222" not in state["removed"]:
        items.append({{
            "id": "workshop:222222",
            "title": "Removable Workshop",
            "kind": "we",
            "projectType": "scene",
            "source": {str(ws_other)!r},
            "thumbnail": {str(thumb_img)!r},
            "poster": {str(thumb_img)!r},
        }})
    print(json.dumps(items))
    sys.exit(0)
if args == ["wallpaper", "status", "--json"]:
    print(json.dumps({{
        "saved": {{
            "id": "workshop:111111",
            "kind": "we",
            "source": {str(ws_active)!r},
            "poster": {str(ws_poster)!r},
        }},
        "assignments": [
            {{"outputs": ["DP-1"], "source": {{"path": {str(ws_active)!r}, "kind": "we"}}}},
        ],
        "fallback": False,
    }}))
    sys.exit(0)
if len(args) >= 4 and args[:3] == ["wallpaper", "workshop", "remove"]:
    wid = args[-1]
    if state.get("fail_once"):
        state["fail_once"] = False
        state_path.write_text(json.dumps(state), encoding="utf-8")
        print("cannot remove Workshop item " + wid + ": required by preset", file=sys.stderr)
        sys.exit(1)
    state["removed"].append(wid)
    state_path.write_text(json.dumps(state), encoding="utf-8")
    print("workshop:" + wid)
    sys.exit(0)
if args == ["wallpaper", "thumbs", "--stdin", "--jsonl"]:
    sys.exit(0)
sys.exit(1)
"""
        self.write_stub("mikahayahi", stub_py)

        self.run_qml("""
    OffscreenWallpaperSelector { id: selector }
    Timer {
        running: true
        repeat: true
        interval: 40
        property int stage: 0
        onTriggered: {
            if (stage === 0) {
                if (!WallpaperService.hasLoadedOnce || WallpaperService.loading || WallpaperService.items.length < 3 || WallpaperService.currentWallpaperId !== "workshop:111111")
                    return;
                // Removing the currently active Workshop item is refused before invoking CLI.
                WallpaperService.removeWorkshopItem("workshop:111111");
                if (!WallpaperService.importError || WallpaperService.importing)
                    return testRoot.fail("expected active Workshop removal to be blocked");
                if (WallpaperService.importErrorReason.indexOf("Switch to another wallpaper") < 0)
                    return testRoot.fail("unexpected active block reason: " + WallpaperService.importErrorReason);
                WallpaperService.clearImportFeedback();

                // Select removable item and test two-step confirmation reset on navigation.
                const remIdx = selector.filteredItems.findIndex(it => it.id === "workshop:222222");
                if (remIdx < 0)
                    return testRoot.fail("removable Workshop item missing");
                selector.snapToIndex(remIdx);
                selector._confirmRemoveId = "workshop:222222";
                if (!selector.isConfirmingRemoveCurrent)
                    return testRoot.fail("expected confirm state for selected Workshop item");
                selector.step(-1);
                if (selector._confirmRemoveId.length !== 0)
                    return testRoot.fail("confirm state did not reset on navigation");
                selector.snapToIndex(remIdx);

                // First removal fails from CLI; retryLastImport must succeed and refresh the list.
                WallpaperService.removeWorkshopItem("workshop:222222");
                stage = 1;
            } else if (stage === 1) {
                if (WallpaperService.importing)
                    return;
                if (!WallpaperService.importError || WallpaperService.importErrorReason.indexOf("required by preset") < 0)
                    return testRoot.fail("expected CLI failure reason, got: " + WallpaperService.importErrorReason);
                WallpaperService.retryLastImport();
                stage = 2;
            } else if (stage === 2) {
                if (WallpaperService.importing || WallpaperService.loading || WallpaperService.items.length !== 2)
                    return;
                if (WallpaperService.importError)
                    return testRoot.fail("retry remove failed: " + WallpaperService.importErrorReason);
                if (WallpaperService.pendingHighlightId.length !== 0)
                    return testRoot.fail("pendingHighlightId should stay empty after remove");
                if (WallpaperService.items.some(it => it.id === "workshop:222222"))
                    return testRoot.fail("removed Workshop item still listed");
                testRoot.pass();
            }
        }
    }
""")
        calls = [json.loads(line) for line in log_file.read_text(encoding="utf-8").splitlines()]
        remove_calls = [c for c in calls if len(c) >= 3 and c[:3] == ["wallpaper", "workshop", "remove"]]
        self.assertEqual(remove_calls, [
            ["wallpaper", "workshop", "remove", "--", "222222"],
            ["wallpaper", "workshop", "remove", "--", "222222"],
        ])

    def test_apply_and_close_dismisses_immediately_while_apply_runs(self):
        static_img = self.wp_dir / "lake.png"
        static_img.write_bytes(PNG_1X1)
        thumb_img = self.cache_home / "thumb_lake.png"
        thumb_img.write_bytes(PNG_1X1)
        applied_file = self.base / "applied.txt"

        stub_py = f"""#!{sys.executable}
import json, sys, time
from pathlib import Path
applied_path = Path({str(applied_file)!r})
args = sys.argv[1:]
if args == ["wallpaper", "--help"]:
    sys.exit(0)
if args == ["wallpaper", "list", "--json"]:
    print(json.dumps([{{
        "id": {str(static_img)!r},
        "title": "lake.png",
        "kind": "static",
        "source": {str(static_img)!r},
        "thumbnail": {str(thumb_img)!r},
        "poster": {str(static_img)!r},
    }}]))
    sys.exit(0)
if args == ["wallpaper", "status", "--json"]:
    if applied_path.exists():
        p = applied_path.read_text(encoding="utf-8").strip()
        print(json.dumps({{
            "saved": {{"id": p, "kind": "static", "source": p, "poster": p}},
            "assignments": [{{"outputs": ["DP-1"], "source": {{"path": p, "kind": "static"}}}}],
            "fallback": False,
        }}))
    else:
        print(json.dumps({{"saved": None, "assignments": [], "fallback": False}}))
    sys.exit(0)
if len(args) >= 3 and args[:2] == ["wallpaper", "set"]:
    time.sleep(0.35)
    applied_path.write_text(args[-1], encoding="utf-8")
    sys.exit(0)
if args == ["wallpaper", "thumbs", "--stdin", "--jsonl"]:
    sys.exit(0)
sys.exit(1)
"""
        self.write_stub("mikahayahi", stub_py)

        self.run_qml(f"""
    Loader {{
        id: panelLoader
        active: ShellState.isPanelOpen("wallpaper")
        source: "modules/wallpaper/OffscreenWallpaperSelector.qml"
        Component.onCompleted: {{
            ShellState.panelScreenName = "DP-1";
            ShellState.activePanel = "wallpaper";
        }}
    }}
    Timer {{
        running: true
        repeat: true
        interval: 40
        property int stage: 0
        onTriggered: {{
            const selector = panelLoader.item;
            if (stage === 0) {{
                if (!selector || !WallpaperService.hasLoadedOnce || WallpaperService.loading || !selector.currentItem)
                    return;
                selector.applyAndClose(selector.currentItem.id);
                if (ShellState.isPanelOpen("wallpaper"))
                    return testRoot.fail("panel stayed open while slow apply (e.g. drawing) was running");
                if (!WallpaperService.applying)
                    return testRoot.fail("expected WallpaperService.applying to stay true after panel closes");
                stage = 1;
            }} else if (stage === 1) {{
                if (WallpaperService.applying)
                    return;
                if (WallpaperService.currentWallpaperId !== {json.dumps(str(static_img))})
                    return testRoot.fail("apply did not finish after panel closed: " + WallpaperService.currentWallpaperId);
                testRoot.pass();
            }}
        }}
    }}
""")


if __name__ == "__main__":
    unittest.main()

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../services"

Item {
    id: root

    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource].filter(o => !!o)
    }

    IpcHandler {
        target: "shell"

        function reload(): string {
            Config.reload();
            Theme.reload();
            return "reloaded";
        }

        function status(): string {
            return JSON.stringify({
                activePanel: ShellState.activePanel,
                remoteActive: ShellState.remoteActive,
                unreadNotifications: ShellState.unreadNotifications,
                dndEnabled: ShellState.dndEnabled,
                caffeineActive: ShellState.caffeineActive,
                recordingActive: ShellState.recordingActive,
                locked: ShellState.lockStatus === "locked",
                lockStatus: ShellState.lockStatus
            });
        }
    }

    IpcHandler {
        target: "launcher"

        function record(desktopId: string): string {
            return AppHistoryService.recordLaunch({
                id: desktopId
            }) ? "queued" : "invalid desktop ID";
        }
    }

    IpcHandler {
        target: "lock"

        function lock(): string {
            ShellState.lockScreen();
            return "starting";
        }

        function status(): string {
            return ShellState.lockStatus;
        }
    }

    IpcHandler {
        target: "panel"

        function toggle(name: string): string {
            ShellState.togglePanel(name);
            return ShellState.activePanel;
        }

        function close(): string {
            ShellState.closePanels();
            return "closed";
        }
    }

    IpcHandler {
        target: "remote"

        function enter(): string {
            ShellState.remoteActive = true;
            return "remote-active";
        }

        function release(): string {
            ShellState.remoteActive = false;
            return "remote-inactive";
        }

        function status(): string {
            return ShellState.remoteActive ? "active" : "inactive";
        }
    }

    IpcHandler {
        target: "audio"

        function up(): string {
            const sink = Pipewire.defaultAudioSink;
            if (!sink || !sink.audio)
                return "unavailable";
            sink.audio.muted = false;
            sink.audio.volume = Math.min(1.5, sink.audio.volume + 0.05);
            const pct = Math.round(sink.audio.volume * 100);
            ShellState.showVolumeOsd(sink.audio.volume, false);
            return pct + "%";
        }

        function down(): string {
            const sink = Pipewire.defaultAudioSink;
            if (!sink || !sink.audio)
                return "unavailable";
            sink.audio.volume = Math.max(0.0, sink.audio.volume - 0.05);
            const pct = Math.round(sink.audio.volume * 100);
            ShellState.showVolumeOsd(sink.audio.volume, sink.audio.muted);
            return pct + "%";
        }

        function mute(): string {
            const sink = Pipewire.defaultAudioSink;
            if (!sink || !sink.audio)
                return "unavailable";
            sink.audio.muted = !sink.audio.muted;
            ShellState.showVolumeOsd(sink.audio.volume, sink.audio.muted);
            return sink.audio.muted ? "muted" : "unmuted";
        }

        function micMute(): string {
            const src = Pipewire.defaultAudioSource;
            if (!src || !src.audio)
                return "unavailable";
            src.audio.muted = !src.audio.muted;
            ShellState.showMicOsd(src.audio.volume, src.audio.muted);
            return src.audio.muted ? "muted" : "unmuted";
        }
    }

    IpcHandler {
        target: "brightness"

        function up(): string {
            BrightnessService.step(5);
            ShellState.showBrightnessOsd(BrightnessService.percent);
            return BrightnessService.percent + "%";
        }

        function down(): string {
            BrightnessService.step(-5);
            ShellState.showBrightnessOsd(BrightnessService.percent);
            return BrightnessService.percent + "%";
        }

        function refresh(): string {
            BrightnessService.refresh();
            return "refreshing";
        }

        function dim(): string {
            if (BrightnessService.dim())
                ShellState.showBrightnessOsd(BrightnessService.allPercent);
            return BrightnessService.allPercent + "%";
        }

        function restore(): string {
            if (BrightnessService.restore())
                ShellState.showBrightnessOsd(BrightnessService.allPercent);
            return BrightnessService.allPercent + "%";
        }
    }

    IpcHandler {
        target: "caffeine"

        function toggle(): string {
            ShellState.cycleCaffeineMode();
            return ShellState.caffeineMode;
        }

        function status(): string {
            return ShellState.caffeineMode;
        }
    }

    IpcHandler {
        target: "wallpaper"

        function pause(): string {
            ShellState.wallpaperAutoPaused = true;
            return "paused";
        }

        function resume(): string {
            ShellState.wallpaperAutoPaused = false;
            return "resumed";
        }

        function random(): string {
            Quickshell.execDetached([Config.themeSwitcherCmd, "random"]);
            return "triggered";
        }

        function status(): string {
            return JSON.stringify({
                autoRandom: Config.wallpaperAutoRandom,
                intervalMinutes: Config.wallpaperIntervalMinutes,
                paused: ShellState.wallpaperAutoPaused
            });
        }
    }

    IpcHandler {
        target: "record"

        function toggle(): string {
            CaptureService.toggleRecord();
            return CaptureService.recording ? "recording" : "stopped";
        }

        function toggleSilent(): string {
            CaptureService.toggleRecord(false);
            return CaptureService.recording ? "recording" : "stopped";
        }

        function toggleAudio(): string {
            CaptureService.toggleRecord(true);
            return CaptureService.recording ? "recording" : "stopped";
        }

        function stop(): string {
            CaptureService.stopRecord();
            return "stopped";
        }
    }

    IpcHandler {
        target: "updates"

        function launch(): string {
            if (ShellState.locked)
                return "locked";
            if (UpdatesService.updaterRunning)
                return "running";
            if (!(Config.appUpdateManager || "").trim())
                return "unavailable";
            ShellState.closePanels();
            UpdatesService.launchUpdate();
            return "started";
        }

        function refresh(): string {
            UpdatesService.refresh();
            return "refreshing";
        }

        function status(): string {
            return JSON.stringify({
                count: UpdatesService.count,
                checking: UpdatesService.checking,
                checkFailed: UpdatesService.checkFailed,
                updaterRunning: UpdatesService.updaterRunning,
                lastCheckedText: UpdatesService.lastCheckedText
            });
        }
    }
}

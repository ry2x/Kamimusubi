pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Base palette defaults (Penpot Kamimusubi Dark reference)
    property color bgPanel: "#202631"
    property color bgCard: "#2b3340"
    property color bgElevated: "#303b4b"
    property color bgControl: "#3c4d64"
    readonly property color bgHover: bgElevated
    readonly property color bgPressed: track
    property color criticalFg: "#e3a2a8"
    property color border: "#414d60"
    property color track: "#485668"
    property color accent: "#567cab"
    property color accentSubtle: "#b5cee9"
    property color fgOnAccent: "#edf1f5"
    property color fg: "#edf1f5"
    property color fgMuted: "#b5bfce"
    property color danger: "#e06c75"
    property color fgOnDanger: "#edf1f5"

    // Penpot 10 / Background Materials opacity contract
    readonly property real panelOpacity: 0.68
    readonly property real cardOpacity: 0.42
    readonly property real standaloneOpacity: 0.8144
    readonly property real confirmOpacity: 0.82
    readonly property real searchOpacity: 0.92

    // Typography (Penpot 02 / Statusbar & Tray, 08 / Launcher)
    // Prefer the compact variable Inter font (~860KB) over the 13MB Inter.ttc collection when available.
    readonly property string fontUi: Qt.fontFamilies().indexOf("Inter Variable") >= 0 ? "Inter Variable" : "Inter"
    readonly property string fontJp: "Noto Sans JP"
    readonly property string fontMono: "JetBrainsMono Nerd Font"

    // Derived surface helpers (strictly matching Penpot 10 / Background Materials)
    // - Outer panel: bgPanel @ 68% (+ Hyprland 24px backdrop blur)
    // - Inner card: bgCard @ 42% stacked over outer panel (no extra blur)
    // - Standalone card / banner / OSD: bgCard @ 81.44% (alpha-composited equivalent: 1 - 0.32*0.58) + 24px blur
    // - Confirm dialog: bgCard @ 82% + 24px blur
    // - Search input over image: bgCard @ 92% + 24px blur
    function withAlpha(col, alpha) {
        return Qt.rgba(col.r, col.g, col.b, alpha);
    }

    function blend(a, b, t) {
        return Qt.rgba(
            a.r + (b.r - a.r) * t,
            a.g + (b.g - a.g) * t,
            a.b + (b.b - a.b) * t,
            a.a + (b.a - a.a) * t
        );
    }

    readonly property color panelSurface: withAlpha(bgPanel, panelOpacity)
    readonly property color cardSurface: withAlpha(bgCard, cardOpacity)
    readonly property color pillSurface: bgCard
    readonly property color activeSurface: bgControl
    // Monotonic alpha-safe hover/pressed colors (no bright mid-animation flash over 42% cards)
    readonly property color hoverSurface: withAlpha(blend(bgCard, fg, 0.16), 0.62)
    readonly property color pressedSurface: withAlpha(blend(bgCard, fg, 0.24), 0.74)
    readonly property color focusRing: blend(accent, accentSubtle, 0.42)
    readonly property int windowBorderWidth: 2
    readonly property color windowBorder: accent
    readonly property color cardBorder: withAlpha(blend(border, fg, 0.16), 0.72)
    readonly property color scrollTrack: withAlpha(fgMuted, 0.45)
    readonly property color standaloneSurface: withAlpha(bgCard, standaloneOpacity)
    readonly property color confirmSurface: withAlpha(bgCard, confirmOpacity)
    readonly property color searchSurface: withAlpha(bgCard, searchOpacity)

    signal loadFinished(bool success)

    function applyJson(raw) {
        try {
            const data = JSON.parse(raw);
            if (!data || typeof data !== "object" || Array.isArray(data))
                throw new Error("Expected a palette object");

            // Resolve all supplied colors before changing the live palette.
            const palette = {};
            for (const key of ["bgPanel", "bgCard", "bgElevated", "bgControl", "border", "track",
                              "accent", "accentSubtle", "fgOnAccent", "fg", "fgMuted", "danger", "fgOnDanger"]) {
                if (key in data)
                    palette[key] = Qt.color(data[key]);
            }
            if (!Object.keys(palette).length)
                throw new Error("No theme colors found");
            for (const key of Object.keys(palette))
                root[key] = palette[key];
            return true;
        } catch (err) {
            console.warn("Kamimusubi Theme: failed to parse theme.json:", err);
            return false;
        }
    }

    function reload() {
        themeFile.reload();
    }

    FileView {
        id: themeFile
        path: Config.themePath
        watchChanges: true
        printErrors: false
        onLoaded: root.loadFinished(root.applyJson(text()))
        onLoadFailed: root.loadFinished(false)
        onFileChanged: reload()
    }
}

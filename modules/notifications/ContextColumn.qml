import QtQuick
import Quickshell
import Quickshell.Io
import "../../core"
import "../../services"
import "../common"

// Penpot 07 / Notifications Left Context Column (exact 280px coordinates from NC / dark / all)
// Local time (280x148) + Calendar (280x300) + Weather (280x180) + World clocks (280x288)
Column {
    id: root

    property int monthOffset: 0

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property date viewMonthDate: new Date(clock.date.getFullYear(), clock.date.getMonth() + root.monthOffset, 1)

    readonly property var calendarCells: {
        const y = viewMonthDate.getFullYear();
        const m = viewMonthDate.getMonth();
        const firstDay = new Date(y, m, 1).getDay();
        const daysInMonth = new Date(y, m + 1, 0).getDate();
        const now = clock.date;
        const isCurrentMonth = (now.getFullYear() === y && now.getMonth() === m);
        const cells = [];
        for (let i = 0; i < firstDay; i++)
            cells.push({ label: "", isToday: false });
        for (let d = 1; d <= daysInMonth; d++)
            cells.push({ label: String(d), isToday: isCurrentMonth && d === now.getDate() });
        return cells;
    }

    readonly property int calendarRowCount: Math.max(5, Math.ceil(calendarCells.length / 7))

    property var worldClockRows: []

    function _parseOffsetMinutes(hhmm) {
        if (!hhmm || hhmm.length < 5)
            return 0;
        const sign = hhmm[0] === "-" ? -1 : 1;
        const hrs = parseInt(hhmm.slice(1, 3), 10) || 0;
        const mins = parseInt(hhmm.slice(3, 5), 10) || 0;
        return sign * (hrs * 60 + mins);
    }

    function refreshWorldClocks() {
        const list = Config.worldClocks || [];
        if (list.length === 0) {
            worldClockRows = [];
            return;
        }
        const args = [];
        for (let i = 0; i < list.length; i++)
            args.push(list[i].tz);
        if (worldClockProc.running)
            worldClockProc.running = false;
        worldClockProc.command = [
            "bash", "-c",
            "LC_TIME=C date +'LOCAL|%z'; " +
            "for tz in \"$@\"; do " +
            "  LC_TIME=C TZ=\"$tz\" date +\"ROW|$tz|%H:%M|%b %-d|%Z|%z\"; " +
            "done",
            "--"
        ].concat(args);
        worldClockProc.running = true;
    }

    Process {
        id: worldClockProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = this.text.trim().split("\n").filter(l => l.length > 0);
                let localMins = -new Date().getTimezoneOffset();
                const byTz = {};
                for (let i = 0; i < lines.length; i++) {
                    const p = lines[i].split("|");
                    if (p[0] === "LOCAL" && p.length >= 2) {
                        localMins = root._parseOffsetMinutes(p[1]);
                    } else if (p[0] === "ROW" && p.length >= 6) {
                        const tz = p[1];
                        const targetMins = root._parseOffsetMinutes(p[5]);
                        const diffMins = targetMins - localMins;
                        const sign = diffMins >= 0 ? "+" : "−";
                        const absMins = Math.abs(diffMins);
                        const dh = Math.floor(absMins / 60);
                        const dm = absMins % 60;
                        const diffStr = diffMins === 0 ? "±0h" : (dm === 0 ? (sign + dh + "h") : (sign + dh + "h" + dm + "m"));
                        byTz[tz] = {
                            time: p[2],
                            sub: p[3] + " · " + p[4],
                            offset: diffStr
                        };
                    }
                }
                const list = Config.worldClocks || [];
                const out = [];
                for (let j = 0; j < list.length; j++) {
                    const info = byTz[list[j].tz];
                    out.push({
                        city: list[j].label,
                        time: info ? info.time : "--:--",
                        sub: info ? info.sub : list[j].tz,
                        offset: info ? info.offset : ""
                    });
                }
                root.worldClockRows = out;
            }
        }
    }

    Connections {
        target: clock
        function onDateChanged() {
            root.refreshWorldClocks();
        }
    }

    Connections {
        target: Config
        function onWorldClocksChanged() {
            root.refreshWorldClocks();
        }
    }

    Component.onCompleted: refreshWorldClocks()

    width: 280
    spacing: 12

    // ============================================================
    // 1. Context / Local time (280x148, r=20)
    // ============================================================
    Rectangle {
        width: 280
        height: 148
        radius: 20
        color: Theme.panelSurface
        border.width: 1
        border.color: Theme.border

        Text {
            x: 20
            y: 14
            width: 240
            height: 60
            verticalAlignment: Text.AlignVCenter
            text: Qt.formatDateTime(clock.date, "HH:mm")
            font.family: Theme.fontUi
            font.pixelSize: 42
            font.weight: Font.Bold
            color: Theme.accent
        }

        Text {
            x: 20
            y: 82
            width: 240
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: Qt.formatDateTime(clock.date, "dddd, MMMM d")
            font.family: Theme.fontUi
            font.pixelSize: 14
            font.weight: Font.Medium
            color: Theme.fg
        }

        Text {
            x: 20
            y: 114
            width: 240
            height: 20
            verticalAlignment: Text.AlignVCenter
            text: {
                const offset = -clock.date.getTimezoneOffset() / 60;
                const sign = offset >= 0 ? "+" : "";
                const tzName = offset === 9 ? "JST" : "Local";
                return tzName + " · UTC" + sign + offset;
            }
            font.family: Theme.fontUi
            font.pixelSize: 12
            font.weight: Font.Normal
            color: Theme.fgMuted
        }
    }

    // ============================================================
    // 2. Context / Calendar (280x300 for 5 rows, 280x334 for 6 rows, r=20)
    // ============================================================
    Rectangle {
        readonly property int extraH: (root.calendarRowCount - 5) * 34

        width: 280
        height: 300 + extraH
        radius: 20
        color: Theme.panelSurface
        border.width: 1
        border.color: Theme.border

        // Header: Month + 36x36 Prev/Next buttons
        Text {
            x: 16
            y: 12
            width: 168
            height: 36
            verticalAlignment: Text.AlignVCenter
            text: Qt.formatDateTime(root.viewMonthDate, "MMMM yyyy")
            font.family: Theme.fontUi
            font.pixelSize: 16
            font.weight: Font.DemiBold
            color: Theme.fg
        }

        IconButton {
            x: 192
            y: 12
            width: 36
            height: 36
            radius: 10
            iconName: "chevron-left"
            iconSize: 18
            iconColor: Theme.fgMuted
            baseColor: "transparent"
            onClicked: root.monthOffset--
        }

        IconButton {
            x: 228
            y: 12
            width: 36
            height: 36
            radius: 10
            iconName: "chevron-right"
            iconSize: 18
            iconColor: Theme.fgMuted
            baseColor: "transparent"
            onClicked: root.monthOffset++
        }

        // Weekday row (y=54, 35x28 each, 12px fw=500)
        Row {
            x: 16
            y: 54
            width: 248
            height: 28

            Repeater {
                model: ["S", "M", "T", "W", "T", "F", "S"]
                delegate: Item {
                    required property string modelData
                    width: 248 / 7
                    height: 28

                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: Theme.fgMuted
                    }
                }
            }
        }

        // Date grid (y=84, 34x30 cells with 4px row pitch -> 34px per row)
        Grid {
            x: 16
            y: 84
            width: 248
            columns: 7
            rowSpacing: 4

            Repeater {
                model: root.calendarCells
                delegate: Item {
                    required property var modelData
                    width: 248 / 7
                    height: 30

                    Rectangle {
                        visible: modelData.isToday
                        anchors.centerIn: parent
                        width: 28
                        height: 28
                        radius: 9
                        color: Theme.activeSurface
                    }

                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        font.weight: modelData.isToday ? Font.Bold : Font.Normal
                        color: modelData.isToday ? Theme.accentSubtle : Theme.fg
                    }
                }
            }
        }

        // Divider + Scope footer
        Rectangle {
            x: 16
            y: 262 + parent.extraH
            width: 248
            height: 1
            color: Theme.border
        }

        Text {
            x: 16
            y: 270 + parent.extraH
            width: 248
            height: 20
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: "Date reference · no calendars linked"
            font.family: Theme.fontUi
            font.pixelSize: 12
            color: Theme.fgMuted
        }
    }

    // ============================================================
    // 3. Context / Weather (280x180, r=20, strict column alignment at x=172)
    // ============================================================
    Rectangle {
        width: 280
        height: 180
        radius: 20
        color: Theme.panelSurface
        border.width: 1
        border.color: Theme.border

        Text {
            x: 16
            y: 8
            width: 248
            height: 24
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: WeatherService.region
            font.family: Theme.fontUi
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: Theme.fg
        }

        LucideIcon {
            x: 18
            y: 42
            name: WeatherService.iconName
            size: 28
            color: Theme.fg
        }

        Text {
            x: 62
            y: 32
            width: 106
            height: 48
            verticalAlignment: Text.AlignVCenter
            text: WeatherService.tempText
            font.family: Theme.fontUi
            font.pixelSize: 32
            font.weight: Font.Bold
            color: Theme.accent
        }

        Text {
            x: 172
            y: 34
            width: 94
            height: 24
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: WeatherService.description
            font.family: Theme.fontUi
            font.pixelSize: 12
            font.weight: Font.Medium
            color: Theme.fgMuted
        }

        Text {
            x: 172
            y: 60
            width: 94
            height: 22
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: WeatherService.highLowText
            font.family: Theme.fontUi
            font.pixelSize: 12
            color: Theme.fgMuted
        }

        // Wind & Humidity row (droplets icon aligned cleanly at x=172 with Condition & High/Low)
        LucideIcon {
            x: 18
            y: 94
            name: "wind"
            size: 16
            color: Theme.fgMuted
        }

        Text {
            x: 40
            y: 88
            width: 120
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: WeatherService.windText
            font.family: Theme.fontUi
            font.pixelSize: 12
            color: Theme.fgMuted
        }

        LucideIcon {
            x: 172
            y: 94
            name: "droplets"
            size: 16
            color: Theme.fgMuted
        }

        Text {
            x: 194
            y: 88
            width: 72
            height: 26
            verticalAlignment: Text.AlignVCenter
            text: WeatherService.humidityText
            font.family: Theme.fontUi
            font.pixelSize: 12
            color: Theme.fgMuted
        }

        Rectangle {
            x: 16
            y: 124
            width: 248
            height: 1
            color: Theme.border
        }

        // Next two days forecast (116px left + 16px gap + 116px right = 248px)
        Row {
            x: 16
            y: 136
            width: 248
            height: 32
            spacing: 16

            Repeater {
                model: WeatherService.forecast
                delegate: Item {
                    required property var modelData
                    width: 116
                    height: 32

                    Text {
                        x: 0
                        width: 30
                        height: 32
                        verticalAlignment: Text.AlignVCenter
                        text: modelData.day
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.fg
                    }

                    LucideIcon {
                        x: 34
                        y: 8
                        name: modelData.iconName
                        size: 16
                        color: Theme.fgMuted
                    }

                    Text {
                        x: 52
                        width: 64
                        height: 32
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignRight
                        text: modelData.highLow
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        color: Theme.fgMuted
                    }
                }
            }
        }
    }

    // ============================================================
    // 4. Context / World clocks (280x288, r=20, 56px pitch per city)
    // ============================================================
    Rectangle {
        width: 280
        height: Math.max(120, 48 + Config.worldClocks.length * 56 + 16)
        radius: 20
        color: Theme.panelSurface
        border.width: 1
        border.color: Theme.border

        LucideIcon {
            x: 16
            y: 16
            name: "globe"
            size: 18
            color: Theme.fgMuted
        }

        Text {
            x: 44
            y: 10
            width: 220
            height: 30
            verticalAlignment: Text.AlignVCenter
            text: "World clocks"
            font.family: Theme.fontUi
            font.pixelSize: 13
            font.weight: Font.DemiBold
            color: Theme.fg
        }

        Repeater {
            model: root.worldClockRows

            delegate: Item {
                required property var modelData
                required property int index

                x: 16
                y: 48 + index * 56
                width: 248
                height: 50

                Text {
                    x: 0
                    y: 0
                    width: 148
                    height: 24
                    verticalAlignment: Text.AlignVCenter
                    text: modelData.city
                    font.family: Theme.fontUi
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: Theme.fg
                }

                Text {
                    x: 0
                    y: 26
                    width: 188
                    height: 22
                    verticalAlignment: Text.AlignVCenter
                    text: modelData.sub
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }

                Text {
                    anchors.right: parent.right
                    y: -2
                    width: 90
                    height: 28
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignRight
                    text: modelData.time
                    font.family: Theme.fontUi
                    font.pixelSize: 20
                    font.weight: Font.Bold
                    color: Theme.fg
                }

                Text {
                    anchors.right: parent.right
                    y: 26
                    width: 56
                    height: 22
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignRight
                    text: modelData.offset
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    color: Theme.fgMuted
                }
            }
        }
    }
}

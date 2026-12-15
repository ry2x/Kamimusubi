pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../core"

Singleton {
    id: root

    property bool loading: true
    property bool available: false
    property bool failed: false
    property double lastUpdatedMs: 0
    property bool stale: false
    property string tempText: "…"
    property string iconName: "cloud"
    property string description: "Loading"
    property string region: "--"
    property string highLowText: "--° / --°"
    property string windText: "-- km/h"
    property string humidityText: "--%"
    property var forecast: []

    function ageLabel() {
        if (lastUpdatedMs <= 0)
            return "Not updated";
        const mins = Math.max(0, Math.floor((Date.now() - lastUpdatedMs) / 60000));
        if (mins < 1) return "Updated just now";
        return "Updated " + mins + "m ago";
    }

    function _mapWeatherCode(code) {
        const c = parseInt(code, 10);
        if (c === 113) return "sun";
        if (c === 116) return "cloud-sun";
        if (c === 119 || c === 122) return "cloud";
        if (c === 143 || c === 248 || c === 260) return "cloud-fog";
        if (c === 200 || c === 386 || c === 389 || c === 392 || c === 395) return "cloud-lightning";
        if (c === 179 || c === 182 || c === 185 || c === 227 || c === 230 ||
            c === 323 || c === 326 || c === 329 || c === 332 || c === 335 ||
            c === 338 || c === 368 || c === 371 || c === 374 || c === 377) return "cloud-snow";
        return "cloud-rain";
    }

    function _shortDay(dateStr) {
        if (!dateStr) return "---";
        const d = new Date(dateStr + "T12:00:00");
        if (isNaN(d.getTime())) return "---";
        return ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"][d.getDay()];
    }

    property int _requestId: 0
    property int _activeRequestId: 0
    property string _pendingUrl: ""
    property int _pendingRequestId: 0
    property string _responseBuffer: ""

    function _refreshFailed() {
        failed = true;
        if (!available)
            tempText = "—";
        _publishLockSnapshot();
    }

    function _handleResponse(requestId, ok, responseText) {
        if (requestId !== root._requestId)
            return;
        loading = false;
        if (!ok) {
            root._refreshFailed();
            return;
        }
        try {
            const data = JSON.parse(responseText);
            const cur = data.current_condition && data.current_condition[0];
            if (!cur || cur.temp_C == null || !String(cur.temp_C).trim() || !Number.isFinite(Number(cur.temp_C)))
                return root._refreshFailed();
            tempText = cur.temp_C + "°";
            iconName = _mapWeatherCode(cur.weatherCode);
            description = (cur.weatherDesc && cur.weatherDesc[0] && cur.weatherDesc[0].value) || "--";
            windText = (cur.windspeedKmph || "--") + " km/h";
            humidityText = (cur.humidity || "--") + "%";

            const area = data.nearest_area && data.nearest_area[0];
            const rawRegion = (area && area.region && area.region[0] && area.region[0].value) ||
                              (area && area.areaName && area.areaName[0] && area.areaName[0].value) || "--";
            region = rawRegion
                .replace(/[\u0000-\u001F\u007F-\u009F]/g, "")
                .replace(/[\u014d\u00f4\u00f3\u00f2]/g, "o")
                .replace(/[\u014c\u00d4\u00d3\u00d2]/g, "O")
                .replace(/[\u016b\u00fb\u00fa\u00f9]/g, "u")
                .replace(/[\u016a\u00db\u00da\u00d9]/g, "U")
                .replace(/[\u0101\u00e2\u00e1\u00e0]/g, "a")
                .replace(/[\u0113\u00ea\u00e9\u00e8]/g, "e")
                .replace(/[\u012b\u00ee\u00ed\u00ec]/g, "i")
                .replace(/[\u0300-\u036f]/g, "");

            const days = data.weather || [];
            if (days.length > 0)
                highLowText = days[0].maxtempC + "° / " + days[0].mintempC + "°";

            const nextDays = [];
            for (let i = 1; i < Math.min(3, days.length); i++) {
                const d = days[i];
                const hourly = d.hourly || [];
                const midCode = hourly.length > 4 ? hourly[4].weatherCode : (hourly[0] ? hourly[0].weatherCode : "119");
                nextDays.push({
                    day: _shortDay(d.date),
                    iconName: _mapWeatherCode(midCode),
                    highLow: d.maxtempC + "° / " + d.mintempC + "°"
                });
            }
            forecast = nextDays;
            available = true;
            failed = false;
            stale = false;
            lastUpdatedMs = Date.now();
            _publishLockSnapshot();
        } catch (err) {
            root._refreshFailed();
            console.warn("Kamimusubi WeatherService: parse failed:", err);
        }
    }

    function _startFetch(requestId, url) {
        _activeRequestId = requestId;
        _responseBuffer = "";
        weatherFetchProc.command = ["curl", "-fsSL", "--max-time", "15", url];
        weatherFetchProc.running = true;
    }

    // Use a short-lived curl process instead of in-process Qt HTTPS requests so the resident shell
    // never loads libssl/libcrypto, the CA bundle, or a persistent QNetworkAccessManager thread.
    function refresh() {
        const requestId = ++_requestId;
        if (!available)
            loading = true;
        const loc = encodeURIComponent(Config.weatherLocation || "");
        const url = "https://wttr.in/" + loc + "?format=j1";
        if (weatherFetchProc.running) {
            _pendingRequestId = requestId;
            _pendingUrl = url;
            weatherFetchProc.running = false;
            return;
        }
        _pendingRequestId = 0;
        _pendingUrl = "";
        _startFetch(requestId, url);
    }

    Process {
        id: weatherFetchProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: root._responseBuffer = this.text
        }
        onExited: (code, status) => {
            const finishedId = root._activeRequestId;
            const body = root._responseBuffer;
            root._activeRequestId = 0;
            root._responseBuffer = "";
            if (root._pendingRequestId > 0) {
                const nextId = root._pendingRequestId;
                const nextUrl = root._pendingUrl;
                root._pendingRequestId = 0;
                root._pendingUrl = "";
                root._startFetch(nextId, nextUrl);
                return;
            }
            root._handleResponse(finishedId, code === 0 && status === 0, body);
        }
    }

    Connections {
        target: Config
        function onWeatherLocationChanged() {
            root.available = false;
            root.stale = false;
            root.failed = false;
            root.lastUpdatedMs = 0;
            root.tempText = "…";
            root.iconName = "cloud";
            root.description = "Loading";
            root.region = "--";
            root.highLowText = "--° / --°";
            root.windText = "-- km/h";
            root.humidityText = "--%";
            root.forecast = [];
            root._publishLockSnapshot();
            root.refresh();
        }
    }

    function _publishLockSnapshot() {
        if (ShellState.standaloneModal)
            return;
        const valid = available && !failed && !stale;
        weatherSnapFile.setText(JSON.stringify(valid ? {
            available: true,
            locationKey: Config.weatherLocationKey,
            updatedMs: lastUpdatedMs,
            tempText: tempText,
            iconName: iconName
        } : { available: false }));
    }

    FileView {
        id: weatherSnapFile
        path: Config.weatherLockStatePath
        preload: false
        atomicWrites: true
        blockWrites: true
        printErrors: false
    }

    Timer {
        interval: Config.weatherIntervalMs
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Timer {
        interval: 60000
        running: root.available
        repeat: true
        onTriggered: {
            if (root.lastUpdatedMs > 0)
                root.stale = (Date.now() - root.lastUpdatedMs) >= Config.weatherStaleMs;
        }
    }
}

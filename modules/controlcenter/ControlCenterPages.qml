pragma ComponentBehavior: Bound
import QtQuick

Column {
    id: pages

    required property string page
    required property string activePopup
    property string procSort: "cpu"
    signal back
    signal requestPopup(string name, real anchorY)

    // Effective visibility includes the parent's fade-out. Keep unfinished work
    // alive across navigation, but release ordinary pages after the transition.
    component PageLoader: Loader {
        property bool keepAlive: false
        width: parent.width
        active: false
        function updateActive() {
            active = visible || keepAlive;
        }
        Component.onCompleted: updateActive()
        onVisibleChanged: updateActive()
        // Let process completion handlers finish before destroying their page.
        onKeepAliveChanged: if (!keepAlive)
            Qt.callLater(updateActive)
    }

    PageLoader {
        visible: pages.page === "wifi"
        sourceComponent: WifiPage {
            onBack: pages.back()
        }
    }

    PageLoader {
        visible: pages.page === "bluetooth"
        sourceComponent: BluetoothPage {
            onBack: pages.back()
        }
    }

    PageLoader {
        visible: pages.page === "power-profile"
        sourceComponent: PowerProfilePage {
            onBack: pages.back()
        }
    }

    PageLoader {
        visible: pages.page === "caffeine"
        sourceComponent: CaffeinePage {
            onBack: pages.back()
        }
    }

    PageLoader {
        visible: pages.page === "audio"
        sourceComponent: AudioPage {
            openPopupMode: pages.activePopup === "audio-output" ? "output" : (pages.activePopup === "audio-input" ? "input" : "")
            onBack: pages.back()
            onRequestDevicePopup: (mode, y) => pages.requestPopup("audio-" + mode, y)
        }
    }

    PageLoader {
        visible: pages.page === "display"
        sourceComponent: DisplayPage {
            onBack: pages.back()
        }
    }

    PageLoader {
        visible: pages.page === "media"
        sourceComponent: MediaPage {
            sourcePopupOpen: pages.activePopup === "media-source"
            onBack: pages.back()
            onRequestSourcePopup: y => pages.requestPopup("media-source", y)
        }
    }

    PageLoader {
        visible: pages.page === "resources"
        sourceComponent: ResourcesPage {
            procSort: pages.procSort
            onProcSortChanged: pages.procSort = procSort
            onBack: pages.back()
        }
    }

    PageLoader {
        visible: pages.page === "updates"
        sourceComponent: UpdatesPage {
            onBack: pages.back()
        }
    }

    PageLoader {
        visible: pages.page === "battery"
        sourceComponent: BatteryPage {
            onBack: pages.back()
        }
    }

    PageLoader {
        visible: pages.page === "power"
        sourceComponent: PowerPage {
            onBack: pages.back()
        }
    }

    PageLoader {
        visible: pages.page === "settings"
        keepAlive: !!item && (item.themeRefreshing || item.reloading || item.feedbackText.length > 0)
        sourceComponent: SettingsPage {
            onBack: pages.back()
        }
    }
}

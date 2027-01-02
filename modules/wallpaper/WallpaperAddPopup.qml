import QtQuick
import "../../core"
import "../../services"
import "../common"

Rectangle {
    id: root

    property bool open: false
    property Item anchorTarget: null
    property Item hostContainer: null
    signal closeRequested

    property real anchorX: 16
    property real anchorY: 64

    function syncPosition() {
        if (anchorTarget && hostContainer) {
            const pt = anchorTarget.mapToItem(hostContainer, 0, anchorTarget.height + 6);
            if (pt) {
                anchorX = Math.max(16, Math.min(hostContainer.width - card.width - 16, Math.round(pt.x + anchorTarget.width - card.width)));
                anchorY = Math.max(16, Math.round(pt.y));
                return;
            }
        }
        if (hostContainer) {
            const estHeight = Math.min(hostContainer.height - 48, contentCol.implicitHeight + 24);
            anchorX = Math.max(16, Math.round((hostContainer.width - card.width) * 0.5));
            anchorY = Math.max(24, Math.round((hostContainer.height - estHeight) * 0.35));
        }
    }

    function focusWorkshopInput() {
        Qt.callLater(() => {
            if (root.open)
                workshopInput.forceActiveFocus();
        });
    }

    function focusUserInput() {
        Qt.callLater(() => {
            if (root.open)
                steamUserInput.forceActiveFocus();
        });
    }

    function submitWorkshopFetch() {
        if (WallpaperService.importing || WallpaperService.pickingAny)
            return;
        WallpaperService.fetchWorkshopItem(workshopInput.text, steamUserInput.text);
    }

    onOpenChanged: {
        if (open) {
            syncPosition();
            if (workshopInput.text !== WallpaperService.workshopQueryInput)
                workshopInput.text = WallpaperService.workshopQueryInput;
            if (steamUserInput.text !== WallpaperService.workshopUserInput)
                steamUserInput.text = WallpaperService.workshopUserInput;
            focusWorkshopInput();
        }
    }

    Connections {
        target: WallpaperService
        function onWorkshopQueryInputChanged() {
            if (workshopInput.text !== WallpaperService.workshopQueryInput)
                workshopInput.text = WallpaperService.workshopQueryInput;
        }
        function onWorkshopUserInputChanged() {
            if (steamUserInput.text !== WallpaperService.workshopUserInput)
                steamUserInput.text = WallpaperService.workshopUserInput;
        }
        function onImportSucceeded() {
            if (root.open)
                root.closeRequested();
        }
    }

    visible: open || card.opacity > 0.01
    anchors.fill: parent
    radius: 20
    color: Qt.rgba(0, 0, 0, open ? 0.30 : 0.0)
    z: 310

    Behavior on color {
        ColorAnimation {
            duration: 170
            easing.type: Easing.OutCubic
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.open
        onClicked: root.closeRequested()
    }

    Rectangle {
        id: card
        visible: opacity > 0.01
        enabled: root.open
        width: Math.min(364, Math.max(280, parent.width - 32))
        height: Math.min(parent.height - root.anchorY - 16, contentCol.implicitHeight + 24)
        x: root.anchorX
        y: root.anchorY
        radius: 14
        color: Theme.bgCard
        border.width: 1
        border.color: Theme.cardBorder
        clip: true

        opacity: root.open ? 1.0 : 0.0
        scale: root.open ? 1.0 : 0.94
        transformOrigin: Item.TopRight

        transform: Translate {
            y: root.open ? 0 : -10
            Behavior on y {
                NumberAnimation {
                    duration: 190
                    easing.type: Easing.OutCubic
                }
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: 160
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: 190
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            anchors.fill: parent
            z: -1
        }

        Flickable {
            anchors.fill: parent
            anchors.margins: 12
            contentWidth: width
            contentHeight: contentCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: contentCol
                width: parent.width
                spacing: 10

                // Header
                Item {
                    width: parent.width
                    height: 28

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 7

                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "plus"
                            size: 15
                            color: Theme.accent
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Add Wallpaper"
                            font.family: Theme.fontUi
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: Theme.fg
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24
                        height: 24
                        radius: 7
                        color: closePopMa.containsMouse ? Theme.hoverSurface : "transparent"

                        LucideIcon {
                            anchors.centerIn: parent
                            name: "x"
                            size: 13
                            color: Theme.fgMuted
                        }

                        MouseArea {
                            id: closePopMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.closeRequested()
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.cardBorder
                }

                // Local file & project actions
                Column {
                    width: parent.width
                    spacing: 6

                    Text {
                        text: "Local media"
                        font.family: Theme.fontUi
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: Theme.fgMuted
                    }

                    AddActionRow {
                        width: parent.width
                        iconName: "image"
                        title: "Add image or video"
                        subtitle: "Copy file into " + WallpaperService.folderLabel
                        enabled: !WallpaperService.importing && !WallpaperService.pickingAny
                        onClicked: {
                            root.closeRequested();
                            WallpaperService.chooseLocalFileToAdd();
                        }
                    }

                    AddActionRow {
                        width: parent.width
                        iconName: "link"
                        title: "Link video or file"
                        subtitle: "Keep large media in place via symlink"
                        enabled: !WallpaperService.importing && !WallpaperService.pickingAny
                        onClicked: {
                            root.closeRequested();
                            WallpaperService.chooseLocalFileToLink();
                        }
                    }

                    AddActionRow {
                        width: parent.width
                        iconName: "folder-plus"
                        title: "Link WE project folder"
                        subtitle: "Link local directory containing project.json"
                        enabled: !WallpaperService.importing && !WallpaperService.pickingAny
                        onClicked: {
                            root.closeRequested();
                            WallpaperService.chooseProjectDirToLink();
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Theme.cardBorder
                }

                // Steam Workshop fetch form
                Column {
                    width: parent.width
                    spacing: 8

                    Row {
                        spacing: 6
                        LucideIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "download"
                            size: 13
                            color: Theme.fgMuted
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Steam Workshop (Wallpaper Engine)"
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: Theme.fgMuted
                        }
                    }

                    // Workshop URL or ID input
                    Rectangle {
                        width: parent.width
                        height: 34
                        radius: 8
                        color: Theme.cardSurface
                        border.width: workshopInput.activeFocus ? 1.5 : 1
                        border.color: workshopInput.activeFocus ? Theme.focusRing : Theme.cardBorder

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.IBeamCursor
                            onPressed: mouse => {
                                workshopInput.forceActiveFocus();
                                mouse.accepted = false;
                            }
                        }

                        TextInput {
                            id: workshopInput
                            objectName: "workshopUrlInput"
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            color: Theme.fg
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.fgOnAccent
                            clip: true
                            selectByMouse: true
                            enabled: !WallpaperService.importing && !WallpaperService.pickingAny
                            onTextChanged: {
                                if (WallpaperService.workshopQueryInput !== text)
                                    WallpaperService.workshopQueryInput = text;
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: workshopInput.text.length === 0 && !workshopInput.inputMethodComposing
                                text: "Workshop URL or numeric ID"
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                color: Theme.fgMuted
                            }

                            Keys.onTabPressed: event => {
                                steamUserInput.forceActiveFocus();
                                event.accepted = true;
                            }
                            Keys.onBacktabPressed: event => {
                                steamUserInput.forceActiveFocus();
                                event.accepted = true;
                            }
                            Keys.onReturnPressed: event => {
                                if (workshopInput.inputMethodComposing) {
                                    event.accepted = false;
                                    return;
                                }
                                root.submitWorkshopFetch();
                                event.accepted = true;
                            }
                            Keys.onEnterPressed: event => {
                                if (workshopInput.inputMethodComposing) {
                                    event.accepted = false;
                                    return;
                                }
                                root.submitWorkshopFetch();
                                event.accepted = true;
                            }
                            Keys.onEscapePressed: event => {
                                if (workshopInput.inputMethodComposing) {
                                    event.accepted = false;
                                    return;
                                }
                                root.closeRequested();
                                event.accepted = true;
                            }
                        }
                    }

                    // Optional Steam username input (username only, never passwords)
                    Rectangle {
                        width: parent.width
                        height: 34
                        radius: 8
                        color: Theme.cardSurface
                        border.width: steamUserInput.activeFocus ? 1.5 : 1
                        border.color: steamUserInput.activeFocus ? Theme.focusRing : Theme.cardBorder

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.IBeamCursor
                            onPressed: mouse => {
                                steamUserInput.forceActiveFocus();
                                mouse.accepted = false;
                            }
                        }

                        Row {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: "user"
                                size: 13
                                color: Theme.fgMuted
                            }

                            Item {
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - 19
                                height: parent.height

                                TextInput {
                                    id: steamUserInput
                                    objectName: "workshopUserInput"
                                    anchors.fill: parent
                                    verticalAlignment: TextInput.AlignVCenter
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    color: Theme.fg
                                    selectionColor: Theme.accent
                                    selectedTextColor: Theme.fgOnAccent
                                    clip: true
                                    selectByMouse: true
                                    enabled: !WallpaperService.importing
                                    onTextChanged: {
                                        if (WallpaperService.workshopUserInput !== text)
                                            WallpaperService.workshopUserInput = text;
                                    }

                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: steamUserInput.text.length === 0 && !steamUserInput.inputMethodComposing
                                        text: "Steam username (optional)"
                                        font.family: Theme.fontUi
                                        font.pixelSize: 12
                                        color: Theme.fgMuted
                                    }

                                    Keys.onTabPressed: event => {
                                        workshopInput.forceActiveFocus();
                                        event.accepted = true;
                                    }
                                    Keys.onBacktabPressed: event => {
                                        workshopInput.forceActiveFocus();
                                        event.accepted = true;
                                    }
                                    Keys.onReturnPressed: event => {
                                        if (steamUserInput.inputMethodComposing) {
                                            event.accepted = false;
                                            return;
                                        }
                                        root.submitWorkshopFetch();
                                        event.accepted = true;
                                    }
                                    Keys.onEnterPressed: event => {
                                        if (steamUserInput.inputMethodComposing) {
                                            event.accepted = false;
                                            return;
                                        }
                                        root.submitWorkshopFetch();
                                        event.accepted = true;
                                    }
                                    Keys.onEscapePressed: event => {
                                        if (steamUserInput.inputMethodComposing) {
                                            event.accepted = false;
                                            return;
                                        }
                                        root.closeRequested();
                                        event.accepted = true;
                                    }
                                }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        wrapMode: Text.WordWrap
                        text: "Username required unless MIKAHAYAHI_STEAM_USER is set. Uses an authenticated SteamCMD session (no passwords)."
                        font.family: Theme.fontUi
                        font.pixelSize: 10
                        color: Theme.fgMuted
                    }

                    // Inline busy or error feedback
                    Rectangle {
                        visible: WallpaperService.importing || WallpaperService.importError
                        width: parent.width
                        height: feedbackRow.implicitHeight + 14
                        radius: 8
                        color: WallpaperService.importError ? "#442e35" : Theme.activeSurface
                        border.width: 1
                        border.color: WallpaperService.importError ? Theme.criticalFg : Theme.focusRing

                        Row {
                            id: feedbackRow
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: WallpaperService.importing ? "loader" : "alert-circle"
                                size: 14
                                color: WallpaperService.importing ? Theme.accentSubtle : Theme.criticalFg

                                RotationAnimator on rotation {
                                    from: 0
                                    to: 360
                                    duration: 900
                                    loops: Animation.Infinite
                                    running: WallpaperService.importing
                                }
                            }

                            Text {
                                width: parent.width - 22
                                wrapMode: Text.WordWrap
                                text: WallpaperService.importing ? (WallpaperService.importStatusText || "Working…") : WallpaperService.importErrorReason
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                color: WallpaperService.importing ? Theme.accentSubtle : Theme.criticalFg
                            }
                        }
                    }

                    // Fetch / Retry submit button
                    Rectangle {
                        id: fetchBtn
                        width: parent.width
                        height: 34
                        radius: 8
                        readonly property bool canSubmit: !WallpaperService.importing && !WallpaperService.pickingAny && workshopInput.text.trim().length > 0
                        color: !canSubmit ? Theme.pillSurface : (fetchMa.pressed ? Theme.pressedSurface : (fetchMa.containsMouse ? Theme.hoverSurface : Theme.activeSurface))
                        border.width: 1
                        border.color: canSubmit ? Theme.focusRing : Theme.border
                        opacity: canSubmit ? 1.0 : 0.55

                        Row {
                            anchors.centerIn: parent
                            spacing: 7

                            LucideIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: WallpaperService.importing ? "loader" : "download"
                                size: 14
                                color: fetchBtn.canSubmit ? Theme.accentSubtle : Theme.fgMuted

                                RotationAnimator on rotation {
                                    from: 0
                                    to: 360
                                    duration: 900
                                    loops: Animation.Infinite
                                    running: WallpaperService.importing
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: WallpaperService.importing ? "Fetching…" : (WallpaperService.importError ? "Retry Workshop fetch" : "Fetch from Workshop")
                                font.family: Theme.fontUi
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: fetchBtn.canSubmit ? Theme.accentSubtle : Theme.fgMuted
                            }
                        }

                        MouseArea {
                            id: fetchMa
                            anchors.fill: parent
                            enabled: fetchBtn.canSubmit
                            hoverEnabled: true
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.submitWorkshopFetch()
                        }
                    }
                }
            }
        }
    }

    component AddActionRow: Rectangle {
        id: actionRow
        property string iconName: "image"
        property string title: ""
        property string subtitle: ""
        signal clicked

        height: 44
        radius: 9
        color: !enabled ? Theme.cardSurface : (rowMa.pressed ? Theme.pressedSurface : (rowMa.containsMouse ? Theme.hoverSurface : Theme.cardSurface))
        border.width: 1
        border.color: rowMa.containsMouse && enabled ? Theme.focusRing : Theme.cardBorder
        opacity: enabled ? 1.0 : 0.5

        Behavior on color {
            ColorAnimation {
                duration: 110
            }
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            spacing: 10

            LucideIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: actionRow.iconName
                size: 16
                color: Theme.accentSubtle
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 26
                spacing: 1

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: actionRow.title
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    font.weight: Font.Medium
                    color: Theme.fg
                }

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: actionRow.subtitle
                    font.family: Theme.fontUi
                    font.pixelSize: 10
                    color: Theme.fgMuted
                }
            }
        }

        MouseArea {
            id: rowMa
            anchors.fill: parent
            enabled: actionRow.enabled
            hoverEnabled: true
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: actionRow.clicked()
        }
    }
}

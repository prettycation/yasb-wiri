pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Yasb
import Yasb.Bar
import Yasb.Themes

Item {
    id: root

    component AppIcons: QtObject {
        property bool enabledPopulated
        property bool enabledActive
        property var enabledFocused
        property int size
        property int maxIcons
        property bool hideLabel
        property bool hideDuplicates
        property bool hideFloating
    }

    component Settings: QtObject {
        required property Theme theme

        property bool hideEmpty: false
        property bool monitorExclusive: true
        property string outputName: ""
        property string offlineLabel: "wiri Offline"
        property bool hideIfOffline: true
        property string populatedLabel: ""
        property string emptyLabel: ""
        property string activePopulatedLabel: ""
        property string activeEmptyLabel: ""
        property string focusedPopulatedLabel: ""
        property string focusedEmptyLabel: ""
        property bool enableScrollSwitching: true
        property bool reverseScrollDirection: false
        property color focusedColor: theme.colors.selected
        property color activeColor: theme.colors.selected
        property color hoveredColor: theme.colors.hover
        property int spacing: 2
        property AppIcons appIcons: AppIcons {
            enabledPopulated: false
            enabledActive: false
            enabledFocused: null
            size: 16
            maxIcons: 3
            hideLabel: false
            hideDuplicates: false
            hideFloating: false
        }
        // Text on the bar takes the theme's colour, and labels the bar's font; parts set in font replace the bar's
        property color textColor: theme.colors.text
        property font font
    }

    required property BarBase bar
    readonly property Theme theme: bar.theme
    readonly property Settings settings: Settings {
        theme: root.theme
    }

    readonly property QtObject model: workspaceList
    readonly property bool dark: theme.dark
    readonly property bool vertical: bar.vertical
    readonly property bool shown: workspaceList.connected || (!settings.hideIfOffline && settings.offlineLabel !== "")

    implicitWidth: !shown ? 0 : workspaceList.connected ? buttons.implicitWidth : offline.implicitWidth
    implicitHeight: !shown ? 0 : workspaceList.connected ? buttons.implicitHeight : offline.implicitHeight
    visible: shown

    function label(workspace: var): string {
        const fallback = workspace.displayName || workspace.name
        const labels = {
            populated: settings.populatedLabel,
            empty: settings.emptyLabel,
            active_populated: settings.activePopulatedLabel,
            active_empty: settings.activeEmptyLabel,
            focused_populated: settings.focusedPopulatedLabel || settings.activePopulatedLabel,
            focused_empty: settings.focusedEmptyLabel || settings.activeEmptyLabel
        }
        return (labels[workspace.status] || fallback)
            .replace(/\{(name|display_name)\}/g, (_, key) => key === "name" ? workspace.name : workspace.displayName)
    }

    function scroll(delta: int): void {
        if (settings.enableScrollSwitching)
            workspaceList.switchWorkspace(settings.reverseScrollDirection ? -delta : delta)
    }

    WiriWorkspaceList {
        id: workspaceList

        hideEmpty: root.settings.hideEmpty
        screenName: root.bar.screenName
        outputName: root.settings.outputName
        monitorExclusive: root.settings.monitorExclusive
        appIcons: ({
            enabledPopulated: root.settings.appIcons.enabledPopulated,
            enabledActive: root.settings.appIcons.enabledActive,
            enabledFocused: root.settings.appIcons.enabledFocused,
            maxIcons: root.settings.appIcons.maxIcons,
            hideDuplicates: root.settings.appIcons.hideDuplicates,
            hideFloating: root.settings.appIcons.hideFloating
        })
    }

    Label {
        id: offline

        objectName: "offline"
        x: Math.max(0, Math.round((parent.width - width) / 2))
        anchors.verticalCenter: parent.verticalCenter
        visible: !workspaceList.connected && root.shown
        text: root.settings.offlineLabel
        textFormat: Text.PlainText
        color: root.settings.textColor
        font: root.settings.font
    }

    GridLayout {
        id: buttons

        x: Math.max(0, Math.round((parent.width - width) / 2))
        anchors.verticalCenter: parent.verticalCenter
        flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
        columnSpacing: root.settings.spacing
        rowSpacing: root.settings.spacing
        visible: workspaceList.connected

        Repeater {
            model: workspaceList.workspaces

            delegate: Control {
                id: button

                required property var modelData
                readonly property string status: modelData.status
                readonly property bool populated: modelData.windowCount > 0
                readonly property bool focused: modelData.focused
                readonly property bool active: root.settings.monitorExclusive && modelData.displayed

                objectName: "workspace-" + modelData.id
                Layout.alignment: Qt.AlignCenter
                leftPadding: 4
                rightPadding: 4
                topPadding: 4
                bottomPadding: 4
                Accessible.name: root.label(modelData)

                background: Rectangle {
                    radius: 4
                    color: {
                        if (button.focused) {
                            return root.settings.focusedColor;
                        }
                        if (button.active) {
                            return root.settings.activeColor;
                        }
                        if (button.hovered) {
                            return root.settings.hoveredColor;
                        }
                        return "transparent";
                    }
                }

                MouseArea {
                    id: mouseArea
                    hoverEnabled: true
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: workspaceList.activateWorkspace(button.modelData.id)
                }

                contentItem: GridLayout {
                    flow: root.vertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
                    columnSpacing: 4
                    rowSpacing: 4

                    Label {
                        objectName: "label"
                        Layout.alignment: Qt.AlignCenter
                        visible: !root.settings.appIcons.hideLabel || button.modelData.icons.length === 0
                        text: root.label(button.modelData)
                        textFormat: Text.PlainText
                        color: root.settings.textColor
                        font: root.settings.font
                        opacity: button.populated || button.focused || button.active ? 1 : 0.5
                    }

                    Repeater {
                        model: button.modelData.icons

                        delegate: Image {
                            required property var modelData

                            objectName: "app-icon"
                            Layout.alignment: Qt.AlignCenter
                            Layout.preferredWidth: Math.max(1, root.settings.appIcons.size)
                            Layout.preferredHeight: Layout.preferredWidth
                            sourceSize: Qt.size(width, height)
                            source: modelData.source
                        }
                    }
                }
            }
        }
    }

    WheelHandler {
        enabled: root.settings.enableScrollSwitching && workspaceList.connected
        onWheel: event => {
            const delta = event.angleDelta.y || event.angleDelta.x
            if (delta !== 0) {
                root.scroll(delta)
                event.accepted = true
            }
        }
    }
}


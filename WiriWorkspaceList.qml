import QtQuick
import Yasb
import "State.js" as State

QtObject {
    id: root

    property string screenName: ""
    property bool monitorExclusive: true
    property bool hideEmpty: false
    property var appIcons: ({})
    readonly property bool connected: WiriStore.connected
    readonly property string error: WiriStore.lastError

    // Reuse YASB's own native HWND -> icon provider; no private icon extractor.
    readonly property WindowList tracker: WindowList {}
    readonly property var workspaces: connected
        ? State.project(WiriStore.state, screenName, monitorExclusive, hideEmpty, appIcons, tracker.windows)
        : []

    function activateWorkspace(id: var): void {
        WiriStore.activate(id)
    }
    function switchWorkspace(delta: int): void {
        const id = State.scrollTarget(workspaces, screenName, delta)
        if (id !== null)
            activateWorkspace(id)
    }
}

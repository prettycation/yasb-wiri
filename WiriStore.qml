pragma Singleton
import QtQuick
import Yasb
import "State.js" as State

QtObject {
    id: root

    property var state: State.initial()
    readonly property bool connected: stream.running && state.gotWorkspaces && state.gotWindows
    readonly property string lastError: actionError || streamError
    property string streamError: ""
    property string actionError: ""
    property var pendingId: null

    function reset(): void {
        state = State.initial()
        pendingId = null
    }

    function activate(id: var): void {
        if (!connected || !Number.isSafeInteger(id) || !state.workspaces.some(w => w.id === id))
            return
        if (action.running) {
            pendingId = id
            return
        }
        actionError = ""
        // Unlike the index-based CLI, this typed request targets the exact output.
        action.command = ["wiri-ctl.exe", "raw-request", JSON.stringify({
            Action: {FocusWorkspace: {reference: {Id: id}}}
        })]
        action.run()
    }

    function drain(): void {
        let id = pendingId
        pendingId = null
        if (id !== null)
            activate(id)
    }

    readonly property Process stream: Process {
        command: ["wiri-ctl.exe", "events", "--stream", "--filter",
                  "workspaces_changed,windows_changed,workspace_activated,workspace_active_window_changed,workspace_urgency_changed,window_opened_or_changed,window_closed,window_focus_changed,window_urgency_changed"]
        format: "jsonLines"
        encoding: "utf-8"
        // Persistent subscription: YASB schedules another run after exit.
        interval: 2000
        onReceived: value => {
            root.streamError = ""
            root.state = State.reduce(root.state, value)
        }
        onFinished: root.reset()
        onFailed: error => {
            root.streamError = String(error || stream.errorOutput || "")
            root.reset()
        }
    }

    readonly property Process action: Process {
        format: "json"
        encoding: "utf-8"
        timeout: 7000
        onFinished: {
            root.actionError = data?.Err || (data?.success === false ? data.error : "")
            root.drain()
        }
        onFailed: error => {
            root.actionError = error
            root.drain()
        }
    }
}

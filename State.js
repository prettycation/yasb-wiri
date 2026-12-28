// Pure state reducer shared by the QML store and Node tests.
function initial() {
    return { workspaces: [], windows: [], gotWorkspaces: false, gotWindows: false }
}
// Qt converts QVariantList into an array-like sequence, not a JS Array.
function isSequence(value) {
    return value !== null && typeof value === "object"
        && Number.isSafeInteger(value.length) && value.length >= 0
}
function reduce(state, event) {
    const d = event && event.data
    if (!d) return state
    let workspaces = state.workspaces, windows = state.windows
    let gotWorkspaces = state.gotWorkspaces, gotWindows = state.gotWindows
    switch (event.type) {
    case "workspaces_changed":
        if (!isSequence(d.workspaces)) return state
        workspaces = Array.from(d.workspaces)
        gotWorkspaces = true
        break
    case "windows_changed":
        if (!isSequence(d.windows)) return state
        windows = Array.from(d.windows)
        gotWindows = true
        break
    case "workspace_activated": {
        const target = workspaces.find(w => w.id === d.id)
        if (!target) return state
        workspaces = workspaces.map(w => {
            let active = w.output === target.output ? w.id === target.id : w.is_active
            let focused = d.focused ? w.id === target.id : (active && w.is_focused)
            return Object.assign({}, w, {is_active: active, is_focused: focused})
        })
        break
    }
    case "workspace_active_window_changed":
        workspaces = workspaces.map(w => w.id === d.workspace_id
            ? Object.assign({}, w, {active_window_id: d.active_window_id}) : w)
        break
    case "workspace_urgency_changed":
        workspaces = workspaces.map(w => w.id === d.id
            ? Object.assign({}, w, {is_urgent: d.urgent}) : w)
        break
    case "window_opened_or_changed": {
        if (!d.window || !Number.isSafeInteger(d.window.id)) return state
        const updated = d.window
        windows = windows.filter(w => w.id !== updated.id).map(w =>
            updated.is_focused && w.is_focused ? Object.assign({}, w, {is_focused: false}) : w)
        windows.push(updated)
        break
    }
    case "window_closed":
        windows = windows.filter(w => w.id !== (d.id ?? d.window_hwnd))
        break
    case "window_focus_changed":
        windows = windows.map(w => Object.assign({}, w, {is_focused: w.id === d.id}))
        break
    case "window_urgency_changed":
        windows = windows.map(w => w.id === d.id
            ? Object.assign({}, w, {is_urgent: d.urgent}) : w)
        break
    default: return state
    }
    return { workspaces, windows, gotWorkspaces, gotWindows }
}
function normalizeOutput(name) {
    // Qt and Win32 may differ in case or the Win32 \\.\ prefix.
    return String(name || "").replace(/^\\\\\.\\/, "").toLowerCase()
}
// YASB can expose a friendly name while wiri uses Win32 device names.
function resolveOutput(workspaces, screen, outputName) {
    if (outputName) return normalizeOutput(outputName)
    const outputs = [...new Set(workspaces.map(w => normalizeOutput(w.output)))]
    const name = normalizeOutput(screen)
    if (outputs.includes(name)) return name
    return outputs.length === 1 ? outputs[0] : name
}
function project(state, screen, exclusive, hideEmpty, options, nativeWindows) {
    const monitor = normalizeOutput(screen)
    const native = new Map(Array.from(nativeWindows || [], w => [Number(w.hwnd), w]))
    const rows = state.workspaces.filter(w => !exclusive || normalizeOutput(w.output) === monitor)
    return rows.slice().sort((a,b) => normalizeOutput(a.output).localeCompare(normalizeOutput(b.output)) || a.idx - b.idx)
        .map(w => {
            const members = state.windows.filter(x => x.workspace_id === w.id)
            const populated = members.length > 0
            const focused = !!w.is_focused, displayed = !!w.is_active
            const status = (focused ? "focused_" : displayed ? "active_" : "") + (populated ? "populated" : "empty")
            const allowFocused = options.enabledFocused == null ? options.enabledActive : options.enabledFocused
            const showIcons = populated && (focused ? allowFocused : displayed ? options.enabledActive : options.enabledPopulated)
            let icons = [], seen = new Set()
            if (showIcons) {
                for (const x of members.slice().sort((a,b) => Number(b.id === w.active_window_id) - Number(a.id === w.active_window_id) || a.id - b.id)) {
                    if (options.hideFloating && x.is_floating) continue
                    const n = native.get(x.id)
                    const key = String(x.app_id || n?.appId || x.id).toLowerCase()
                    if (options.hideDuplicates && seen.has(key)) continue
                    if (!n || !n.icon) continue
                    seen.add(key)
                    icons.push({source: n.icon})
                    if (options.maxIcons > 0 && icons.length >= options.maxIcons) break
                }
            }
            const name = String(w.idx)
            return {id: w.id, name, displayName: w.name || name, output: w.output,
                    windowCount: members.length, status, focused, displayed, icons, urgent: !!w.is_urgent}
        }).filter(w => !hideEmpty || w.windowCount > 0 || w.displayed)
}
function scrollTarget(rows, screen, delta) {
    const same = rows.filter(w => normalizeOutput(w.output) === normalizeOutput(screen))
    const current = same.findIndex(w => w.displayed)
    if (current < 0 || same.length < 2 || !delta) return null
    // Positive wheel delta goes to the previous workspace (like YASB).
    return same[(current + (delta > 0 ? -1 : 1) + same.length) % same.length].id
}

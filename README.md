# wiri workspaces for YASB 3

A standalone, event-driven YASB 3 widget addon for the native Windows window
manager [wiri](https://github.com/jolionlands/wiri). It adapts YASB's existing
GlazeWM workspace UI to wiri without modifying YASB or running a custom daemon.

**Development preview:** nine state tests and the Windows desktop smoke test
[passed on CI](https://github.com/prettycation/yasb-wiri/actions/runs/52281622366)
with YASB 3 dev-b6b34fb6 and wiri 0.3.1 on Windows Server 2025. This is not yet
a broadly hardware-tested stable release.

## Requirements

- YASB 3 (dev). Not compatible with YASB 2.
- wiri 0.3.1 or later, with the matching `wiri-ctl.exe` on the PATH inherited
  by YASB. Both processes must run in the same Windows session.
- No external Python, PowerShell or Node runtime needed for the addon.

## Install

Once the repository is published:
```powershell
yasbc addons install https://github.com/prettycation/yasb-wiri
```

For manual testing, copy the six addon files (`wiri.qml`, `WiriStore.qml`,
`WiriWorkspaceList.qml`, `State.js`, `qmldir`, `manifest.json`) into
`%USERPROFILE%\.config\yasb\widgets\prettycation.wiri` (or your configured
YASB folder). Add the ID to your existing bar in `config.yaml`:

```yaml
bars:
  yasb-bar:
    widgets:
      left:
        - prettycation.wiri
```

Do not replace your whole config with the example. Save changes; restart YASB
after changing singleton files or PATH. Remove the ID to disable the widget.
There is no additional autostart registration.

## Behavior and design

- Reuses YASB 3's MIT-licensed GlazeWM QML controls, theme, settings and button
  styling, and the native WindowList service for icons.
- One shared long-lived CLI process across bars: `wiri-ctl events --stream
  --filter ...`. JSON Lines via YASB's Process service; no polling during a
  healthy connection. A disconnected stream is retried every 2 seconds.
- The model becomes connected only after both workspace and window snapshots.
  Disconnect discards cached state. Incremental events maintain membership.
- Dynamic workspaces, per-monitor filtering, active versus globally focused
  styling, clicks and wheel switching. Uses the exact typed workspace ID via
  `wiri-ctl raw-request`, not an ambiguous monitor-local index.
- Visual settings are the same as the original GlazeWM workspace widget except
  for serverUri (not needed), hideEmpty and outputName (added). For a multi-display
  setup where YASB uses friendly names instead of device names, set outputName
  to the correct wiri output (e.g. DISPLAY1); single-output setups resolve automatically. Enable app icons in
  `AppIcons` options. Native icon availability depends on YASB's WindowList;
  a window absent from that service still contributes to workspace population.
- The widget does not manage wiri's lifecycle or edit its config.

## Tests

```sh
node --test .tests/state.test.cjs
```

The CI workflow is designed for a disposable Windows GitHub-hosted runner.
It installs the upstream YASB 3 dev MSI and wiri 0.3.1, loads the actual QML
addon on a real desktop, creates a native WinForms window, verifies model
population/icon, exercises exact-ID activation, disconnect/reconnect and
collects screenshots plus logs. It uses an instrumented copy of the QML,
not the distributed widget. The [test evidence](https://github.com/prettycation/yasb-wiri/actions/runs/52281622366/artifacts/18045415405)
includes actual desktop screenshots showing workspace buttons, native icons and
workspace switching. Activation is exercised through the QML model method,
not physical mouse clicks or wheel input. The population assertion checks for
any managed window with an icon; screenshots also show the WinForms test
window after reconnection. A single-display virtual runner is not proof of
physical multi-display behavior; that needs separate hardware testing.

## Credits and license

MIT. The presentation layer is derived from
[GlazewmWorkspaces.qml](https://github.com/amnweb/yasb/blob/001da7c114641cda24e981e579aaa11dba980976/src/core/qml/Yasb/Widgets/GlazewmWorkspaces/GlazewmWorkspaces.qml)
by amnweb and contributors. See LICENSE for the original copyright notice.
Protocol: [wiri IPC docs](https://github.com/jolionlands/wiri/blob/main/docs/IPC_PROTOCOL.md).

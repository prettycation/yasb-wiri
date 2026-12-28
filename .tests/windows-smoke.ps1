# Run only on a disposable, interactive Windows desktop (e.g. GitHub hosted runner).
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
$artifacts = Join-Path $repo 'artifacts'
New-Item -ItemType Directory -Force $artifacts | Out-Null
$testRoot = Join-Path $env:RUNNER_TEMP 'wiri-addon-smoke'
New-Item -ItemType Directory -Force $testRoot | Out-Null
$env:YASB_CONFIG_HOME = Join-Path $testRoot 'yasb-config'
$env:WIRI_CONFIG = Join-Path $testRoot 'wiri.kdl'
@'
version "1.0"
binds {
    extend-defaults
}
'@ | Set-Content -Encoding utf8 $env:WIRI_CONFIG
$probe = Join-Path $env:LOCALAPPDATA 'YASB\data\prettycation.wiri'
$statePath = Join-Path $probe 'smoke-state.json'
$commandPath = Join-Path $probe 'smoke-command.json'

function Get-Asset($Repo, $Tag, $Pattern, $Destination) {
    $release = Invoke-RestMethod "https://api.github.com/repos/$Repo/releases/tags/$Tag"
    $asset = @($release.assets | Where-Object name -Match $Pattern)
    if ($asset.Count -ne 1) { throw "Expected one $Repo $Tag asset matching $Pattern; got $($asset.name)" }
    Write-Host "Downloading $($asset[0].name)"
    & curl.exe -fsSL --retry 3 $asset[0].browser_download_url -o $Destination
    if ($LASTEXITCODE) { throw "Download failed" }
}
function Wait-State([string]$Description, [scriptblock]$Predicate, [int]$Seconds = 45) {
    $until = (Get-Date).AddSeconds($Seconds)
    do {
        if (Test-Path $statePath) {
            try { $state = Get-Content $statePath -Raw | ConvertFrom-Json } catch { $state = $null }
            if ($state -and (& $Predicate $state)) {
                Write-Host "PASS: $Description"
                return $state
            }
        }
        Start-Sleep -Milliseconds 250
    } while ((Get-Date) -lt $until)
    throw "Timeout: $Description. Last state: $(Get-Content $statePath -Raw -ErrorAction SilentlyContinue)"
}
function Screenshot([string]$Name) {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    $bounds = [Windows.Forms.SystemInformation]::VirtualScreen
    $bmp = [Drawing.Bitmap]::new($bounds.Width,$bounds.Height)
    $graphics = [Drawing.Graphics]::FromImage($bmp)
    try {
        $graphics.CopyFromScreen($bounds.Location,[Drawing.Point]::Empty,$bounds.Size)
        $bmp.Save((Join-Path $artifacts "$Name.png"),[Drawing.Imaging.ImageFormat]::Png)
    } finally { $graphics.Dispose(); $bmp.Dispose() }
}
$yasbc = $null; $ctl = $null; $wm = $null; $testWindow = $null
try {
    if (-not [Environment]::UserInteractive) { throw 'Interactive Windows desktop required' }
    $zip = Join-Path $testRoot 'wiri.zip'
    Get-Asset 'jolionlands/wiri' 'v0.3.1' '(?i)x86_64.*\.zip$' $zip
    Expand-Archive $zip (Join-Path $testRoot 'wiri') -Force
    $ctl = (Get-ChildItem (Join-Path $testRoot 'wiri') -Recurse -Filter wiri-ctl.exe | Select-Object -First 1).FullName
    $wm = (Get-ChildItem (Join-Path $testRoot 'wiri') -Recurse -Filter wiri.exe | Select-Object -First 1).FullName
    $env:PATH = "$(Split-Path $ctl);$env:PATH"
    & $ctl --version
    $msi = Join-Path $testRoot 'yasb.msi'
    Get-Asset 'amnweb/yasb' 'dev' '(?i)^yasb-dev-x64\.msi$' $msi
    $install = Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /qn /norestart" -Wait -PassThru
    if ($install.ExitCode -notin 0,3010) { throw "YASB installer exit $($install.ExitCode)" }
    $yasbc = (Get-Command yasbc.exe -ErrorAction SilentlyContinue).Source
    if (-not $yasbc) {
        $yasbc = (Get-ChildItem @($env:ProgramFiles,$env:LOCALAPPDATA) -Filter yasbc.exe -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1).FullName
    }
    if (-not $yasbc) { throw 'yasbc.exe not found' }
    & $yasbc --version
    & $yasbc stop --force
    New-Item -ItemType Directory -Force $env:YASB_CONFIG_HOME | Out-Null
    $widgetFolder = Join-Path $env:YASB_CONFIG_HOME 'widgets\prettycation.wiri'
    New-Item -ItemType Directory -Force $widgetFolder | Out-Null
    foreach ($file in 'wiri.qml','WiriStore.qml','WiriWorkspaceList.qml','State.js','qmldir','manifest.json') { Copy-Item (Join-Path $repo $file) $widgetFolder }
    @'
update_check: false
bars:
  smoke:
    screens: [primary]
    edge: top
    thickness: 40
    reserve_space: true
    always_on_top: true
    widgets:
      left: [prettycation.wiri]
'@ | Set-Content -Encoding utf8 (Join-Path $env:YASB_CONFIG_HOME 'config.yaml')
    # Instrument ONLY the installed test copy, not the addon. Observe the actual
    # loaded QML widget's exposed model and invoke its own activation method.
    $widget = Join-Path $widgetFolder 'wiri.qml'
    $src = (Get-Content $widget -Raw).Replace('import Yasb.Bar',"import Yasb.Bar`nimport Yasb.Common")
    $src = $src.Replace('enabledActive: false','enabledActive: true')
    $instrumentation = @'
    DataFolder { id: smokeData }
    Timer {
        interval: 250
        running: true
        repeat: true
        onTriggered: {
            FileStore.write(smokeData.file("smoke-state.json"), JSON.stringify({
                connected: root.model.connected, workspaces: root.model.workspaces,
                visible: root.visible, error: root.model.error
            }))
            const path = smokeData.file("smoke-command.json")
            if (FileStore.exists(path)) {
                const command = FileStore.read(path)
                if (command) {
                    FileStore.write(path, "")
                    root.model.activateWorkspace(JSON.parse(command).id)
                }
            }
        }
    }
'@
    $i = $src.LastIndexOf('}')
    $src.Insert($i,$instrumentation) | Set-Content -Encoding utf8 $widget
    & $yasbc start
    $null = Wait-State 'widget loaded and disconnected without wiri' { param($s) -not $s.connected }
    Start-Process $wm -RedirectStandardOutput (Join-Path $artifacts 'wiri-stdout.txt') -RedirectStandardError (Join-Path $artifacts 'wiri-stderr.txt')
    Start-Sleep -Seconds 3
    Write-Host "Direct CLI workspace snapshot:"
    & $ctl workspaces
    $null = Wait-State 'widget connected and received both snapshots' { param($s) $s.connected -and $s.visible -and $s.workspaces.Count -ge 1 }
    $testWindow = Start-Process powershell.exe -ArgumentList "-NoProfile -STA -ExecutionPolicy Bypass -File `"$PSScriptRoot\test-window.ps1`" -Title WiriAddonSmokeWindow" -PassThru
    $state = Wait-State 'real Win32 window caused workspace population and native icon' { param($s) $s.connected -and @($s.workspaces | Where-Object { $_.windowCount -gt 0 -and $_.icons.Count -gt 0 }).Count -gt 0 }
    Screenshot 'connected'
    $empty = $state.workspaces | Where-Object { -not $_.displayed -and $_.windowCount -eq 0 } | Select-Object -First 1
    if (-not $empty) { throw 'Expected a dynamic empty workspace after opening a window' }
    @{id=$empty.id} | ConvertTo-Json -Compress | Set-Content $commandPath -Encoding utf8
    $null = Wait-State 'widget switched workspace using typed exact ID' { param($s) @($s.workspaces | Where-Object { $_.id -eq $empty.id -and $_.displayed }).Count -eq 1 }
    Screenshot 'switched'
    & $ctl quit
    $null = Wait-State 'daemon shutdown cleared stale widget state' { param($s) -not $s.connected -and $s.workspaces.Count -eq 0 }
    Start-Process $wm
    $null = Wait-State 'automatic reconnection after restart' { param($s) $s.connected -and $s.workspaces.Count -ge 1 }
    Screenshot 'reconnected'
    Copy-Item $statePath $artifacts
} finally {
    if (Test-Path (Join-Path $artifacts "wiri-stderr.txt")) { Get-Content (Join-Path $artifacts "wiri-stderr.txt") -Tail 40 }
    if ($ctl) { & $ctl quit 2>$null; Get-Process wiri -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue }
    if ($yasbc) { & $yasbc stop --force }
    if ($testWindow) { Stop-Process -Id $testWindow.Id -Force -ErrorAction SilentlyContinue }
    if (Test-Path (Join-Path $env:YASB_CONFIG_HOME 'yasb.log')) { Copy-Item (Join-Path $env:YASB_CONFIG_HOME 'yasb.log') $artifacts; Get-Content (Join-Path $env:YASB_CONFIG_HOME 'yasb.log') -Tail 40 }
    if (Test-Path $statePath) { Copy-Item $statePath $artifacts -Force }
}

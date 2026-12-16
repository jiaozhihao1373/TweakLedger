#Requires -Version 5.1
<#
.SYNOPSIS
    TweakLedger · 微调簿 | Review, reproduce and undo Windows 11 desktop preferences.
.DESCRIPTION
    Without arguments, opens the terminal menu. -Demo runs against sample data in
    memory. Plans and undo requests are read-only unless you add -Apply. A .reg
    backup is parsed as data and never imported. Run as your normal desktop user.
    -WhatIf prevents both registry and file writes, and shows inventory instead of a menu.
.EXAMPLE
    .\TweakLedger.ps1 -Find ExtendedUIHoverTime
.EXAMPLE
    .\TweakLedger.ps1 -Preset Quiet
.EXAMPLE
    .\TweakLedger.ps1 -Set 'explorer.extensions=show','taskbar.hover=150ms' -Apply
.EXAMPLE
    .\TweakLedger.ps1 -Snapshot .\before.tls
.EXAMPLE
    .\TweakLedger.ps1 -Compare .\before.tls -SaveProfile .\changes.tlp
.EXAMPLE
    .\TweakLedger.ps1 -Plan .\old-settings.reg -SaveProfile .\supported.tlp
.EXAMPLE
    .\TweakLedger.ps1 -Restore .\before.tls -Only explorer.extensions
.EXAMPLE
    .\TweakLedger.ps1 -Undo latest -Only taskbar.hover -Apply
#>
[CmdletBinding(DefaultParameterSetName='Menu', SupportsShouldProcess=$true)]
param(
    [Parameter(ParameterSetName='Menu')][switch]$Menu,
    [Parameter(Mandatory,ParameterSetName='List')][switch]$List,
    [Parameter(Mandatory,ParameterSetName='History')][switch]$History,
    [Parameter(Mandatory,ParameterSetName='Find')][ValidateNotNullOrEmpty()][string]$Find,
    [Parameter(Mandatory,ParameterSetName='Snapshot')][string]$Snapshot,
    [Parameter(Mandatory,ParameterSetName='Compare')][string]$Compare,
    [Parameter(ParameterSetName='Compare')][ValidateNotNullOrEmpty()][string]$Against,
    [Parameter(Mandatory,ParameterSetName='Restore')][string]$Restore,
    [Parameter(Mandatory,ParameterSetName='Undo')][string]$Undo,
    [Parameter(ParameterSetName='Plan')][ValidateSet('Quiet','Work','Lean')][string]$Preset,
    [Parameter(ParameterSetName='Plan')][ValidateNotNullOrEmpty()][string]$Plan,
    [Parameter(ParameterSetName='Plan')][ValidateNotNullOrEmpty()][string[]]$Set,
    [Parameter(ParameterSetName='List')][Parameter(ParameterSetName='Compare')]
    [Parameter(ParameterSetName='Plan')][Parameter(ParameterSetName='Restore')]
    [Parameter(ParameterSetName='Undo')][ValidateNotNullOrEmpty()][string[]]$Only,
    [Parameter(ParameterSetName='Plan')][Parameter(ParameterSetName='Restore')]
    [Parameter(ParameterSetName='Undo')][switch]$Apply,
    [Parameter(ParameterSetName='Compare')][Parameter(ParameterSetName='List')]
    [Parameter(ParameterSetName='Plan')][ValidateNotNullOrEmpty()][string]$SaveProfile,
    [Parameter(ParameterSetName='List')][Parameter(ParameterSetName='Compare')]
    [Parameter(ParameterSetName='Plan')][Parameter(ParameterSetName='History')]
    [Parameter(ParameterSetName='Undo')][Parameter(ParameterSetName='Snapshot')]
    [Parameter(ParameterSetName='Find')][Parameter(ParameterSetName='Restore')][switch]$Json,
    [ValidateSet('auto','zh','en')][string]$Language='auto',
    [switch]$Demo
)

Set-StrictMode -Version 3.0
$ErrorActionPreference = 'Stop'
$script:TLVersion = '0.2.0'
$script:TLChinese = $Language -eq 'zh' -or ($Language -eq 'auto' -and [cultureinfo]::CurrentUICulture.Name -like 'zh*')

function Get-TLText([string]$Zh, [string]$En) {
    if ($script:TLChinese) { return $Zh }
    return $En
}

#region Catalog
# Only this catalog can name a registry path. Files, menus and parameters use IDs.
function Get-TLCatalog {
    $cv = 'Software\Microsoft\Windows\CurrentVersion'
    $adv = "$cv\Explorer\Advanced"
    $theme = "$cv\Themes\Personalize"
    $content = "$cv\ContentDeliveryManager"
    $show = [ordered]@{show=1; hide=0}
    $toggle = [ordered]@{on=1; off=0}
    $mode = [ordered]@{light=1; dark=0}
    $items = [ordered]@{}

    function Add-TLSetting($Id, $Path, $Name, $Choices, $Zh, $En, $NoteZh, $NoteEn, $Kind='DWord') {
        $items.Add($Id, [pscustomobject]@{
            Id=$Id; Path=$Path; Name=$Name; Kind=$Kind; Choices=$Choices
            Title=(Get-TLText $Zh $En); Note=(Get-TLText $NoteZh $NoteEn)
            SearchTerms=@($Id,$Name,$Zh,$En)
        })
    }

    Add-TLSetting 'explorer.extensions' $adv HideFileExt ([ordered]@{show=0; hide=1}) '文件扩展名' 'File extensions' '显示完整后缀，区分同名文件。' 'Show suffixes to distinguish files with similar names.'
    Add-TLSetting 'explorer.hidden' $adv Hidden ([ordered]@{show=1; hide=2}) '隐藏项目' 'Hidden items' '仅更改普通隐藏项目，不更改受保护的系统文件。' 'Does not change the protected system files setting.'
    Add-TLSetting 'explorer.home' $adv LaunchTo ([ordered]@{pc=1; home=2; downloads=3}) '打开资源管理器时' 'Explorer landing page' '选择“此电脑”“主页”或“下载”。保留依赖设备的自定义位置。' 'Choose This PC, Home or Downloads. Device-specific targets stay protected.'
    Add-TLSetting 'explorer.fullpath' "$cv\Explorer\CabinetState" FullPath $show '标题栏完整路径' 'Full path in title bar' '便于区分同名目录。部分新版标签页会省略路径。' 'Helps distinguish folders. Some tabbed views omit the path.'
    Add-TLSetting 'explorer.compact' $adv UseCompactMode $toggle '紧凑视图' 'Compact view' '缩小行间距，触控操作时可能不方便。' 'Fits more rows on screen. Smaller targets for touch input.'
    Add-TLSetting 'explorer.checks' $adv AutoCheckSelect $show '项目复选框' 'Item check boxes' '使用复选框多选文件，触屏模式可能覆盖此项。' 'Select multiple files. Touch mode may override this.'
    Add-TLSetting 'explorer.thumbnails' $adv IconsOnly ([ordered]@{show=0; hide=1}) '文件缩略图' 'File thumbnails' '隐藏后仅显示图标，适合经常浏览大型素材目录的人。' 'Hide to show icons only in media-heavy folders.'

    Add-TLSetting 'taskbar.align' $adv TaskbarAl ([ordered]@{left=0; center=1}) '任务栏对齐' 'Taskbar alignment' '调整开始按钮和应用图标的位置。' 'Position the Start button and app icons.'
    Add-TLSetting 'taskbar.view' $adv ShowTaskViewButton $show '任务视图按钮' 'Task View button' '隐藏按钮后仍可用 Win+Tab。' 'Win+Tab still opens Task View.'
    Add-TLSetting 'taskbar.badges' $adv TaskbarBadges $show '应用角标' 'App badges' '隐藏未读计数，不关闭应用通知。' 'Hide unread counts while keeping notifications.'
    Add-TLSetting 'taskbar.search' "$cv\Search" SearchboxTaskbarMode ([ordered]@{hide=0; icon=1; box=2; label=3}) '搜索入口' 'Taskbar search' 'Win+S 仍可搜索。未知模式请通过系统设置调整。' 'Win+S still works. Use Settings for unrecognized modes.'
    Add-TLSetting 'taskbar.group' $adv TaskbarGlomLevel ([ordered]@{always=0; full=1; never=2}) '合并任务栏按钮' 'Combine taskbar buttons' '控制主屏上同一应用窗口何时合并。' 'Choose when windows of one app share a button on the main display.'
    Add-TLSetting 'taskbar.seconds' $adv ShowSecondsInSystemClock $show '时钟显示秒数' 'Seconds in the clock' '显示秒数可能增加电量消耗。' 'Showing seconds can use additional battery power.'
    Add-TLSetting 'taskbar.endtask' "$adv\TaskbarDeveloperSettings" TaskbarEndTask $show '右键菜单“结束任务”' 'End task menu item' '只添加入口。使用它会强制关闭应用，可能丢失未保存的工作。' 'Adds a shortcut only. Using it can discard unsaved work.'
    Add-TLSetting 'taskbar.hover' $adv ExtendedUIHoverTime ([ordered]@{'150ms'=150; '300ms'=300; '500ms'=500}) '缩略图悬停等待' 'Thumbnail hover delay' '时间过短容易误触。部分版本忽略此值，可输入 1–5000ms。' 'Short delays can trigger previews by accident. Some builds ignore this. 1–5000ms.'

    Add-TLSetting 'quiet.start' $adv Start_IrisRecommendations $toggle '开始菜单提示和推荐' 'Start tips and recommendations' '控制提示、快捷方式和新应用推荐。推荐区域可能仍然存在。' 'Covers tips, shortcuts and new app suggestions. The section may remain.'
    Add-TLSetting 'quiet.sync' $adv ShowSyncProviderNotifications $toggle '资源管理器同步提示' 'Sync provider notices' '减少同步服务提示，可能错过功能介绍。同步功能不变。' 'Hide provider suggestions in Explorer. File sync is unchanged.'
    Add-TLSetting 'quiet.welcome' $content 'SubscribedContent-310093Enabled' $toggle '更新后的欢迎体验' 'Windows welcome experience' '控制更新或登录后显示的功能介绍。' 'Controls feature introductions after updates or sign-in.'
    Add-TLSetting 'quiet.tips' $content 'SubscribedContent-338389Enabled' $toggle '使用 Windows 时的提示' 'Windows usage tips' '仅控制系统使用建议，保留其他应用通知。' 'Controls usage suggestions. App notifications are unchanged.'
    Add-TLSetting 'quiet.setup' "$cv\UserProfileEngagement" ScoobeSystemSettingEnabled $toggle '完成设备设置提醒' 'Finish setup suggestions' '控制登录后引导补充设备设置的提示。' 'Controls prompts to finish configuring your device.'

    Add-TLSetting 'look.transparency' $theme EnableTransparency $toggle '透明效果' 'Transparency effects' '控制支持此效果的系统界面，可能受对比度主题影响。' 'Affects supported surfaces. Contrast themes may override it.'
    Add-TLSetting 'look.system' $theme SystemUsesLightTheme $mode 'Windows 配色' 'Windows color mode' '控制开始菜单和任务栏等系统界面。' 'Changes Windows surfaces, including Start and the taskbar.'
    Add-TLSetting 'look.apps' $theme AppsUseLightTheme $mode '应用配色' 'App color mode' '仅影响跟随系统配色的应用。' 'Only apps that follow Windows will switch.'
    Add-TLSetting 'look.border' 'Software\Microsoft\Windows\DWM' ColorPrevalence $toggle '窗口强调色' 'Accent on window borders' '在支持的标题栏和窗口边框上显示强调色。' 'Show the accent color on supported title bars and window borders.'
    Add-TLSetting 'look.menu' 'Control Panel\Desktop' MenuShowDelay ([ordered]@{'20ms'=20; '100ms'=100; '200ms'=200; '400ms'=400}) '传统子菜单展开等待' 'Classic submenu delay' '仅影响传统悬停菜单。过短易误触，可输入 1–5000ms。' 'Applies to legacy hover menus. Very short delays can cause slips. 1–5000ms.' String
    return $items
}

$script:TLCatalog = Get-TLCatalog
$script:TLPresets = [ordered]@{
    Quiet = [ordered]@{
        'quiet.start'='off'; 'quiet.sync'='off'; 'quiet.welcome'='off'
        'quiet.tips'='off'; 'quiet.setup'='off'
    }
    Work = [ordered]@{
        'explorer.extensions'='show'; 'explorer.home'='pc'; 'explorer.fullpath'='show'
        'explorer.compact'='on'; 'taskbar.align'='left'; 'taskbar.hover'='150ms'
    }
    Lean = [ordered]@{
        'explorer.extensions'='show'; 'explorer.compact'='on'; 'taskbar.view'='hide'
        'taskbar.badges'='hide'; 'quiet.start'='off'; 'quiet.sync'='off'
        'quiet.welcome'='off'; 'quiet.tips'='off'; 'quiet.setup'='off'
        'look.transparency'='off'
    }
}

function Test-TLToken($Item, $Token, [switch]$AllowUnset) {
    if ($Token -isnot [string]) { return $false }
    if ($AllowUnset -and $Token -ceq 'unset') { return $true }
    if (@($Item.Choices.Keys) -ccontains $Token) { return $true }
    return ($Item.Id -in 'look.menu','taskbar.hover' -and
        $Token -cmatch '\A[1-9][0-9]{0,3}ms\z' -and [int]$Token.Substring(0,$Token.Length-2) -le 5000)
}

function ConvertFrom-TLRaw($Item, $Value, $Kind) {
    if ($Kind -ne $Item.Kind) { return 'locked' }
    $raw = [string]$Value
    foreach ($choice in $Item.Choices.Keys) {
        if ($raw -ceq [string]$Item.Choices[$choice]) { return $choice }
    }
    if ($Item.Id -in 'look.menu','taskbar.hover' -and (Test-TLToken $Item ($raw+'ms'))) { return ($raw+'ms') }
    return 'locked'
}

function ConvertTo-TLRaw($Item, [string]$Token) {
    if (!(Test-TLToken $Item $Token)) { throw "Invalid choice for $($Item.Id) / 不支持的选项" }
    if ($Token.EndsWith('ms')) { $value = [int]$Token.Substring(0, $Token.Length - 2) }
    else { $value = $Item.Choices[$Token] }
    if ($Item.Kind -eq 'String') { return [string]$value }
    return [int]$value
}
#endregion
#region Stores
function Get-TLContext([switch]$Sample) {
    if ($Sample) {
        $data = @{}
        foreach ($item in $script:TLCatalog.Values) { $data[$item.Id] = 'unset' }
        $data['explorer.extensions']='hide'
        $data['explorer.home']='home'
        $data['taskbar.hover']='150ms'
        $data['taskbar.align']='center'
        $data['taskbar.search']='locked'
        $data['quiet.start']='on'
        $data['quiet.welcome']='on'
        $data['quiet.sync']='off'
        $data['look.menu']='20ms'
        $data['look.apps']='dark'
        return [pscustomobject]@{
            Sample=$true; Root=$null; Data=$data; Receipts=@{}; Directory=$null
            Build=26100; Writable=$true; Owner='sample'
        }
    }
    if ([Environment]::OSVersion.Platform -ne 'Win32NT') {
        throw 'Windows required. Use -Demo for a simulation. / 请在 Windows 上运行，或添加 -Demo。'
    }
    $os = [Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion')
    try {
        $build = [int]$os.GetValue('CurrentBuildNumber')
        $client = $os.GetValue('InstallationType') -eq 'Client'
    } finally { if ($os) { $os.Dispose() } }
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    try { $sid = $identity.User.Value } finally { $identity.Dispose() }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes([Environment]::MachineName + '/' + $sid)
        $owner = [BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','')
    } finally { $sha.Dispose() }
    $base = [Environment]::GetFolderPath('LocalApplicationData')
    if (!$base) { throw 'LocalAppData unavailable / 无法获取本地应用数据目录' }
    return [pscustomobject]@{
        Sample=$false; Root=[Microsoft.Win32.Registry]::CurrentUser; Data=$null; Receipts=$null
        Directory=[IO.Path]::Combine($base,'TweakLedger','history')
        Build=$build; Writable=($client -and $build -ge 22631 -and [Environment]::Is64BitProcess)
        Owner=$owner
    }
}

function Get-TLState($Context, [string]$Id) {
    $item = $script:TLCatalog[$Id]
    if (!$item) { throw "Unknown ID / 未识别的设置 $Id" }
    if ($Context.Sample) { return $Context.Data[$Id] }
    $key = $null
    try {
        $key = $Context.Root.OpenSubKey($item.Path, $false)
        if ($null -eq $key) { return 'unset' }
        $value = $key.GetValue($item.Name, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        if ($null -eq $value) {
            if ($key.GetValueNames() -contains $item.Name) { return 'locked' }
            return 'unset'
        }
        return ConvertFrom-TLRaw $item $value ($key.GetValueKind($item.Name).ToString())
    } catch { return 'unreadable' }
    finally { if ($key) { $key.Dispose() } }
}

function Get-TLSnapshot($Context) {
    $map = [ordered]@{}
    foreach ($id in $script:TLCatalog.Keys) { $map[$id] = Get-TLState $Context $id }
    return $map
}

# All writes, including rollback, pass through the same typed, fixed-address guard.
function Write-TLValue($Context, [string]$Id, [string]$Expected, [string]$Target, $Tracking=$null) {
    $item = $script:TLCatalog[$Id]
    if (!$Context.Writable) { throw 'Writes require 64-bit PowerShell on Windows 11 23H2+ / 本环境仅支持预览' }
    if (!$item -or !(Test-TLToken $item $Target -AllowUnset) -or !(Test-TLToken $item $Expected -AllowUnset)) {
        throw "Unsupported transition / 不支持该变更 $Id"
    }
    if ((Get-TLState $Context $Id) -cne $Expected) { throw "State changed, review again / 设置已变化，请重新预览 $Id" }
    if ($Expected -ceq $Target) { return }
    if ($Context.Sample) { $Context.Data[$Id] = $Target }
    else {
        $key = $null
        try {
            if ($Target -ceq 'unset') {
                $key = $Context.Root.OpenSubKey($item.Path, $true)
                if (!$key) { throw "Key changed / 注册表项已变化 $Id" }
                $key.DeleteValue($item.Name, $true)
                if ($Tracking) { $Tracking.Written=$true }
            } else {
                $raw = ConvertTo-TLRaw $item $Target
                $key = $Context.Root.CreateSubKey($item.Path)
                $key.SetValue($item.Name, $raw, [Microsoft.Win32.RegistryValueKind]$item.Kind)
                if ($Tracking) { $Tracking.Written=$true }
            }
        } finally { if ($key) { $key.Dispose() } }
    }
    if ($Context.Sample -and $Tracking) { $Tracking.Written=$true }
    if ((Get-TLState $Context $Id) -cne $Target) { throw "Read-back mismatch / 回读校验失败 $Id" }
}
#endregion

#region Portable files
function Resolve-TLFile([string]$FilePath, [string[]]$Extensions) {
    if ([string]::IsNullOrWhiteSpace($FilePath)) { throw 'Empty path / 路径为空' }
    $resolved = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($FilePath)
    if ([IO.Path]::GetExtension($resolved) -notin $Extensions -or $resolved -match ':.+:') {
        throw "Expected / 请使用 $($Extensions -join ', ')"
    }
    return $resolved
}

function Read-TLTextFile([string]$Path, [int]$Limit=65536) {
    $stream = [IO.File]::OpenRead($Path)
    try {
        if ($stream.Length -gt $Limit) { throw "File larger than $Limit bytes / 文件过大" }
        $reader = [IO.StreamReader]::new($stream, [Text.UTF8Encoding]::new($false,$true), $true)
        try { return $reader.ReadToEnd() }
        finally { $reader.Dispose() }
    } finally { $stream.Dispose() }
}

# Stage a complete file next to its destination. Only internal receipts may replace a file.
function Write-TLTextFile([string]$Path, [string]$Text, [switch]$ReplaceReceipt) {
    $tmp = $Path + '.' + [guid]::NewGuid().ToString('N') + '.tmp'
    $stream = [IO.File]::Open($tmp,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
    try {
        try {
            $bytes = [Text.UTF8Encoding]::new($false).GetBytes($Text)
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush($true)
        } finally { $stream.Dispose() }
        if ($ReplaceReceipt -and [IO.File]::Exists($Path)) {
            $old = $tmp + '.previous'
            [IO.File]::Replace($tmp, $Path, $old)
            [IO.File]::Delete($old)
        } else { [IO.File]::Move($tmp, $Path) }
    } finally { if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) } }
}

function ConvertFrom-TLAssignment([string[]]$Lines, [switch]$IsSnapshot) {
    $result = [ordered]@{}
    $number = 0
    foreach ($line in $Lines) {
        $number++
        if ($line -match '^\s*(#.*)?$') { continue }
        if ($line -cnotmatch '^\s*([a-z][a-z0-9.]{0,63})\s*=\s*([a-z0-9]{1,20})\s*$') {
            throw "Expected id=choice / 格式应为 id=选项 (line $number)"
        }
        $id = $Matches[1]
        $token = $Matches[2]
        $item = $script:TLCatalog[$id]
        if (!$item) { throw "Unknown ID / 未识别的设置 $id" }
        if ($result.Contains($id)) { throw "Duplicate ID / 设置重复 $id" }
        if (!(Test-TLToken $item $token -AllowUnset:$IsSnapshot) -and
            !($IsSnapshot -and $token -cin 'locked','unreadable')) {
            throw "Invalid choice / 选项不支持 $id=$token"
        }
        $result[$id]=$token
    }
    if (!$result.Count) { throw 'No settings / 方案中没有设置' }
    return $result
}

function Read-TLPortable([string]$FilePath, [switch]$IsSnapshot) {
    if ($IsSnapshot) { $ext='.tls'; $header='[TweakLedger snapshot 1]' }
    else { $ext='.tlp'; $header='[TweakLedger profile 1]' }
    $path = Resolve-TLFile $FilePath $ext
    $lines = (Read-TLTextFile $path) -split '\r?\n'
    if ($lines.Count -lt 2 -or $lines[0] -cne $header) { throw "Invalid header / 文件首行应为 $header" }
    return ConvertFrom-TLAssignment $lines[1..($lines.Count-1)] -IsSnapshot:$IsSnapshot
}

function Write-TLPortable([string]$FilePath, $Settings, [switch]$IsSnapshot) {
    if ($IsSnapshot) { $ext='.tls'; $header='[TweakLedger snapshot 1]' }
    else { $ext='.tlp'; $header='[TweakLedger profile 1]' }
    $path = Resolve-TLFile $FilePath $ext
    $lines = @($header)
    foreach ($id in $script:TLCatalog.Keys) {
        if (!$Settings.Contains($id)) { continue }
        $token = $Settings[$id]
        if (!$IsSnapshot -and !(Test-TLToken $script:TLCatalog[$id] $token)) { continue }
        $lines += "$id=$token"
    }
    if ($lines.Count -lt 2) { throw 'Nothing exportable / 没有可导出的选项' }
    Write-TLTextFile $path (($lines -join [Environment]::NewLine) + [Environment]::NewLine)
    return ($lines.Count - 1)
}

# Read a small subset of Regedit v5 exports as plain data. Missing lines say nothing
# about previous state. Never infer a deletion from a partial .reg export.
function ConvertFrom-TLRegText([string]$Text) {
    $lines = $Text -split '\r?\n'
    if ($lines[0].Trim() -cne 'Windows Registry Editor Version 5.00') { throw 'Expected a Regedit v5 export / 仅支持注册表编辑器 5.00 导出' }
    $known = @{}
    foreach ($item in $script:TLCatalog.Values) { $known["HKEY_CURRENT_USER\$($item.Path)|$($item.Name)"] = $item }
    $result = [ordered]@{}
    $section = ''
    $continuation = $false
    $declarations = 0
    foreach ($textLine in $lines) {
        $line = $textLine.Trim()
        if ($continuation) { $continuation = $line.EndsWith('\'); continue }
        if (!$line -or $line.StartsWith(';')) { continue }
        if ($line.StartsWith('[')) {
            $section = ''
            if ($line -match '^\[(HKEY_CURRENT_USER\\[^\[\]]+)\]$') { $section = $Matches[1] }
            continue
        }
        $continuation = $line.EndsWith('\')
        if ($line -match '^(?:"(?:[^"\\]|\\.)*"|@)\s*=') { $declarations++ }
        if (!$section -or $line -notmatch '^"([A-Za-z0-9_-]{1,100})"\s*=\s*(.*)$') { continue }
        $item = $known["$section|$($Matches[1])"]
        $rhs = $Matches[2]
        if (!$item) { continue }
        if ($result.Contains($item.Id)) { throw "Ambiguous export / 文件中存在重复记录 $($item.Id)" }
        $token = 'locked'
        if ($rhs -match '^dword:([a-f0-9]{1,8})$') {
            $token = ConvertFrom-TLRaw $item ([Convert]::ToUInt32($Matches[1],16)) 'DWord'
        } elseif ($rhs -match '^"([0-9]{1,8})"$') {
            $token = ConvertFrom-TLRaw $item $Matches[1] 'String'
        }
        $result[$item.Id]=$token
    }
    $locked = @($result.Values | Where-Object { $_ -eq 'locked' }).Count
    return [pscustomobject]@{
        Values=$result
        Coverage=[pscustomobject]@{
            Assignments=$declarations; Supported=($result.Count - $locked)
            Protected=$locked; Other=($declarations - $result.Count)
        }
    }
}

function Read-TLRegExport([string]$FilePath, $Coverage=$null) {
    $path = Resolve-TLFile $FilePath '.reg'
    $parsed = ConvertFrom-TLRegText (Read-TLTextFile $path 8388608)
    if (!$parsed.Values.Count) { throw 'No supported HKCU values / 未发现支持的当前用户设置' }
    if ($null -ne $Coverage) { [void]$Coverage.Add($parsed.Coverage) }
    return $parsed.Values
}

function Read-TLBaseline([string]$FilePath, $Coverage=$null) {
    if ([IO.Path]::GetExtension($FilePath) -eq '.reg') { return Read-TLRegExport $FilePath $Coverage }
    return Read-TLPortable $FilePath -IsSnapshot
}
#endregion
#region Plans
function Get-TLSubset($Map, [string[]]$Ids) {
    if ($null -eq $Ids -or $Ids.Count -eq 0) { return $Map }
    $part = [ordered]@{}
    foreach ($entry in ($Ids -split ',')) {
        $id = $entry.Trim()
        if (!$Map.Contains($id)) { throw "ID not in this selection / 此选择中没有 $id" }
        $part[$script:TLCatalog[$id].Id] = $Map[$id]
    }
    return $part
}

function Resolve-TLSelection([string]$PresetName, [string]$PlanFile, [string[]]$Pairs, $Coverage=$null) {
    if ($PresetName -and $PlanFile) { throw 'Choose -Preset or -Plan / 预设与方案文件二选一' }
    $targets = [ordered]@{}
    if ($PresetName) {
        $defaults = $script:TLPresets[$PresetName]
        if (!$defaults) { throw 'Unknown preset / 未知预设' }
        foreach ($id in $defaults.Keys) { $targets[$id]=$defaults[$id] }
    }
    if ($PlanFile) {
        if ([IO.Path]::GetExtension($PlanFile) -eq '.reg') { $targets = Read-TLRegExport $PlanFile $Coverage }
        else { $targets = Read-TLPortable $PlanFile }
    }
    if ($Pairs) {
        $overrides = ConvertFrom-TLAssignment ($Pairs -split ',')
        foreach ($id in $overrides.Keys) { $targets[$id]=$overrides[$id] }
    }
    if (!$targets.Count) { throw 'Specify -Preset, -Plan or -Set / 请指定预设、方案或设置项' }
    return $targets
}

function Compare-TLValue($BeforeMap, $AfterMap) {
    foreach ($item in $script:TLCatalog.Values) {
        $id = $item.Id
        if (!$BeforeMap.Contains($id) -and !$AfterMap.Contains($id)) { continue }
        $beforeValue = $BeforeMap[$id]
        $afterValue = $AfterMap[$id]
        if (!$BeforeMap.Contains($id) -or !$AfterMap.Contains($id)) { $status = 'no-data' }
        elseif (!(Test-TLToken $item $beforeValue -AllowUnset) -or
                !(Test-TLToken $item $afterValue -AllowUnset)) { $status = 'blocked' }
        elseif ($beforeValue -ceq $afterValue) { $status = 'same' }
        else { $status = 'change' }
        [pscustomobject]@{
            Id=$id; Title=$item.Title; Before=$beforeValue; After=$afterValue; Status=$status
        }
    }
}

function Get-TLPlanRow($Context, $Targets) {
    $current = [ordered]@{}
    foreach ($id in $Targets.Keys) { $current[$id] = Get-TLState $Context $id }
    return Compare-TLValue $current $Targets
}

function Get-TLDifference($Baseline, $Current, [string[]]$Ids) {
    $ref = Get-TLSubset $Baseline $Ids
    $other = [ordered]@{}
    foreach ($id in $ref.Keys) {
        if ($Current.Contains($id)) { $other[$id] = $Current[$id] }
    }
    return Compare-TLValue $ref $other
}
#endregion

#region Journal
# A pending entry is durable before its registry write. An interrupted operation
# can be reconciled by comparing the live state with the two recorded endpoints.
function Enter-TLWriter($Context) {
    if (!$Context.Writable) { throw 'Writes require 64-bit PowerShell on Windows 11 23H2+ / 本环境仅支持预览' }
    if ($Context.Sample) { return $null }
    [void][IO.Directory]::CreateDirectory($Context.Directory)
    $file = [IO.Path]::Combine($Context.Directory, 'writer.lock')
    try { return [IO.File]::Open($file, 'OpenOrCreate', 'ReadWrite', 'None') }
    catch { throw 'Cannot lock history. Close other writers or check permissions. / 无法锁定历史目录，请检查占用或权限。' }
}

function Assert-TLReceipt($Context, $Record, [string]$Key) {
    if ($Key -cnotmatch '\A[0-9]{8}-[0-9]{6}-[a-f0-9]{12}\z' -or
        $Record -isnot [pscustomobject] -or $Record.Id -isnot [string] -or
        $Record.Format -isnot [string] -or $Record.Owner -isnot [string] -or
        $Record.Id -cne $Key -or $Record.Format -cne 'TweakLedger/1' -or
        $Record.Owner -cne $Context.Owner -or ($Record.Number -isnot [long] -and $Record.Number -isnot [int]) -or
        [long]$Record.Number -lt 1 -or $Record.Entries -isnot [array] -or
        $Record.Entries.Count -lt 1 -or $Record.Entries.Count -gt $script:TLCatalog.Count) {
        throw "Incompatible history / 记录不匹配 $Key"
    }
    $seen = @{}
    foreach ($entry in $Record.Entries) {
        if ($entry.Id -isnot [string] -or $entry.State -isnot [string] -or
            $entry.State -cnotin 'planned','writing','applied','undoing','undone') {
            throw "Invalid history state / 记录状态错误 $Key"
        }
        $item = $script:TLCatalog[$entry.Id]
        if (!$item -or $entry.Id -cne $item.Id -or $seen.ContainsKey($entry.Id) -or $entry.Before -ceq $entry.After -or
            !(Test-TLToken $item $entry.Before -AllowUnset) -or !(Test-TLToken $item $entry.After -AllowUnset)) {
            throw "Invalid history entry / 记录内容错误 $Key"
        }
        $seen[$entry.Id]=$true
    }
}

function Save-TLReceipt($Context, $Record, [switch]$First) {
    Assert-TLReceipt $Context $Record $Record.Id
    $text = ConvertTo-Json -InputObject $Record -Depth 5 -Compress
    if ($Context.Sample) { $Context.Receipts[$Record.Id]=$text; return }
    $path = [IO.Path]::Combine($Context.Directory, $Record.Id + '.json')
    Write-TLTextFile $path $text -ReplaceReceipt:(!$First)
}

function Get-TLReceipt($Context) {
    if ($Context.Sample) { $keys = @($Context.Receipts.Keys) }
    else {
        if (![IO.Directory]::Exists($Context.Directory)) { return }
        $keys = @([IO.Directory]::GetFiles($Context.Directory,'*.json') | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_) })
    }
    $numbers=@{}
    $records = foreach ($key in $keys) {
        if ($Context.Sample) { $text = $Context.Receipts[$key] }
        else { $text = Read-TLTextFile ([IO.Path]::Combine($Context.Directory, $key + '.json')) }
        try {
            $record = ConvertFrom-Json -InputObject $text
            Assert-TLReceipt $Context $record $key
            if ($numbers.ContainsKey([long]$record.Number)) { throw 'Duplicate order' }
            $numbers[[long]$record.Number]=$true
            $record
        } catch { throw "Cannot verify local history / 无法验证本地记录 $key.json" }
    }
    $records | Sort-Object -Property Number -Descending
}

function Get-TLOpenEntry($Record) {
    $Record.Entries | Where-Object { $_.State -in 'writing','applied','undoing' }
}

function Get-TLHistory($Context) {
    foreach ($record in (Get-TLReceipt $Context)) {
        $active = @(Get-TLOpenEntry $record)
        [pscustomobject]@{
            Id=$record.Id; Total=$record.Entries.Count; Pending=$active.Count
            ActiveIds=@($active | ForEach-Object { $_.Id })
        }
    }
}

function Get-TLUndoPlan($Context, [string]$Key, [string[]]$Ids) {
    $newer = @{}
    $chosen = $null
    foreach ($record in (Get-TLReceipt $Context)) {
        $open = @(Get-TLOpenEntry $record)
        if ($record.Id -ceq $Key -or ($Key -eq 'latest' -and $open.Count)) {
            $chosen=$record
            break
        }
        foreach ($entry in $open) { $newer[$entry.Id]=$true }
    }
    if (!$chosen) { throw 'No matching history / 未找到可撤销的记录' }
    $index = [ordered]@{}
    foreach ($entry in $chosen.Entries) { $index[$entry.Id]=$entry }
    $selected = Get-TLSubset $index $Ids
    $rows = foreach ($entry in $selected.Values) {
        $live = Get-TLState $Context $entry.Id
        if ($entry.State -in 'planned','undone') { $status='closed' }
        elseif ($newer.ContainsKey($entry.Id)) { $status='newer' }
        elseif ($live -ceq $entry.Before) { $status='restored' }
        elseif ($live -cne $entry.After) { $status='conflict' }
        else { $status='change' }
        [pscustomobject]@{
            Id=$entry.Id; Title=$script:TLCatalog[$entry.Id].Title
            Before=$live; After=$entry.Before; Expected=$entry.After; Status=$status
        }
    }
    return [pscustomobject]@{ Record=$chosen; Rows=@($rows) }
}

function Undo-TLEntry($Context, $Record, $Entry) {
    $live = Get-TLState $Context $Entry.Id
    if ($live -ceq $Entry.After) {
        $Entry.State='undoing'
        Save-TLReceipt $Context $Record
        Write-TLValue $Context $Entry.Id $Entry.After $Entry.Before
    } elseif ($live -cne $Entry.Before) {
        throw "Conflict / 已有其他修改 $($Entry.Id)"
    }
    $Entry.State='undone'
    Save-TLReceipt $Context $Record
}

function Invoke-TLUndo($Context, $Preview) {
    $lock = Enter-TLWriter $Context
    try {
        # Recheck after confirmation. Never silently switch to a new "latest".
        $ids = @($Preview.Rows | ForEach-Object { $_.Id })
        $planNow = Get-TLUndoPlan $Context $Preview.Record.Id $ids
        $record = $planNow.Record
        $byId=@{}
        foreach ($entry in $record.Entries) { $byId[$entry.Id]=$entry }
        foreach ($row in $planNow.Rows) {
            $seen = $Preview.Rows | Where-Object { $_.Id -eq $row.Id }
            if ($row.Status -notin 'change','restored') { continue }
            if ($row.Status -cne $seen.Status -or $row.Before -cne $seen.Before -or
                $row.After -cne $seen.After -or $row.Expected -cne $seen.Expected) {
                $row.Status='conflict'
                continue
            }
            Undo-TLEntry $Context $record $byId[$row.Id]
            if ($row.Status -eq 'change') { $row.Status='undone' }
        }
        return $planNow.Rows
    } finally { if ($lock) { $lock.Dispose() } }
}

function Invoke-TLChange($Context, [object[]]$Rows) {
    $targets = @()
    $seen = @{}
    foreach ($row in $Rows) {
        if ($row.Status -notin 'same','change' -or $seen.ContainsKey($row.Id)) {
            throw "Review blocked entries or use -Only / 请检查受保护项或用 -Only 选择可写项 $($row.Id)"
        }
        $seen[$row.Id]=$true
        if ($row.Status -eq 'change') {
            $targets += [pscustomobject]@{Id=$row.Id; Before=$row.Before; After=$row.After; State='planned'}
        }
    }
    if (!$targets.Count) { return }
    $lock = Enter-TLWriter $Context
    try {
        $previous = @(Get-TLReceipt $Context)
        $number = 1L
        if ($previous.Count) { $number += [long]$previous[0].Number }
        foreach ($row in $Rows) {
            if ((Get-TLState $Context $row.Id) -cne $row.Before) {
                throw "Stale preview / 预览已过期，请重新检查 $($row.Id)"
            }
        }
        $key = [datetime]::UtcNow.ToString('yyyyMMdd-HHmmss',[cultureinfo]::InvariantCulture) + '-' + [guid]::NewGuid().ToString('N').Substring(0,12)
        $record = [pscustomobject]@{
            Format='TweakLedger/1'; Id=$key; Number=$number; Owner=$Context.Owner; Entries=$targets
        }
        Save-TLReceipt $Context $record -First
        try {
            foreach ($entry in $targets) {
                $entry.State='writing'
                Save-TLReceipt $Context $record
                $tracking=@{Written=$false}
                try { Write-TLValue $Context $entry.Id $entry.Before $entry.After $tracking }
                catch {
                    # A third party may have written the desired value first. Do not
                    # compensate a write that we know we never made.
                    if (!$tracking.Written) {
                        $entry.State='planned'
                        Save-TLReceipt $Context $record
                    }
                    throw
                }
                $entry.State='applied'
                Save-TLReceipt $Context $record
            }
        } catch {
            $why = $_.Exception.Message
            $failed=@()
            for ($i=$targets.Count-1; $i -ge 0; $i--) {
                if ($targets[$i].State -eq 'planned') { continue }
                try { Undo-TLEntry $Context $record $targets[$i] }
                catch { $failed += $targets[$i].Id }
            }
            if ($failed.Count) { throw "$why | Review / 请检查 -Undo $key ($($failed -join ', '))" }
            throw "$why | Changes rolled back / 已回滚 $key"
        }
        foreach ($row in $Rows) { if ($row.Status -eq 'change') { $row.Status='applied' } }
        return $key
    } finally { if ($lock) { $lock.Dispose() } }
}
#endregion
#region Terminal
function Format-TLValue([string]$Token) {
    $names = @{
        show='显示'; hide='隐藏'; pc='此电脑'; home='主页'; downloads='下载'; on='开启'; off='关闭'
        left='靠左'; center='居中'; icon='图标'; box='搜索框'; label='图标和文字'
        always='始终'; full='满时'; never='从不'; dark='深色'; light='浅色'
        unset='未写入'; locked='未识别'; unreadable='无法读取'
    }
    if (!$Token) { return '—' }
    if ($script:TLChinese -and $names.ContainsKey($Token)) { return $names[$Token] }
    return $Token
}

function Show-TLBanner($Context) {
    Write-Host ''
    Write-Host '  TweakLedger' -ForegroundColor Cyan -NoNewline
    Write-Host "  $script:TLVersion  /  " -ForegroundColor DarkGray -NoNewline
    if ($Context.Sample) {
        Write-Host (Get-TLText '演示数据 · 不修改系统' 'Demo data · no system writes') -ForegroundColor Yellow
    } else {
        Write-Host "Windows $($Context.Build)  /  " -NoNewline
        Write-Host (Get-TLText '当前用户' 'Current user')
    }
    if (!$Context.Writable) {
        Write-Host (Get-TLText '  只读。写入需要 Windows 11 23H2 或以上版本和 64 位 PowerShell。' '  Read only. Writes require 64-bit PowerShell on Windows 11 23H2 or later.') -ForegroundColor Yellow
    }
}

function Get-TLInventory($Context, [string[]]$Ids) {
    $selection = Get-TLSubset $script:TLCatalog $Ids
    foreach ($id in $selection.Keys) {
        $item = $selection[$id]
        [pscustomobject]@{
            Id=$id; Title=$item.Title; Current=(Get-TLState $Context $id); Choices=@($item.Choices.Keys)
            Registry="HKCU\$($item.Path)\$($item.Name)"; Kind=$item.Kind; Note=$item.Note
        }
    }
}

function Find-TLSetting($Context, [string]$Query) {
    $term = $Query.Trim()
    if (!$term) { throw 'Enter a search term / 请输入搜索词' }
    $ids = @(foreach ($item in $script:TLCatalog.Values) {
        foreach ($field in $item.SearchTerms) {
            if ($field.IndexOf($term, [StringComparison]::OrdinalIgnoreCase) -ge 0) {
                $item.Id
                break
            }
        }
    })
    # An empty ID list normally means the whole catalog. Never expand a miss.
    if (!$ids.Count) { return }
    $history = @{}
    foreach ($id in $ids) { $history[$id] = [Collections.Generic.List[object]]::new() }
    foreach ($record in (Get-TLReceipt $Context)) {
        foreach ($entry in $record.Entries) {
            if ($entry.State -eq 'planned' -or !$history.ContainsKey($entry.Id)) { continue }
            $history[$entry.Id].Add([pscustomobject]@{
                Receipt=$record.Id; Before=$entry.Before; After=$entry.After; State=$entry.State
            })
        }
    }
    foreach ($row in (Get-TLInventory $Context $ids)) {
        $row.PSObject.Properties.Add([psnoteproperty]::new('History',$history[$row.Id].ToArray()))
        $row
    }
}

function Show-TLMatches([object[]]$Rows) {
    if (!$Rows.Count) {
        Write-Host (Get-TLText '  没有匹配项。试试“悬停”或 hover。' '  No match. Try hover or HideFileExt.')
        return
    }
    $labels = @{applied='已写入'; undone='已撤销'; writing='写入待核实'; undoing='撤销待核实'}
    $n=0
    foreach ($row in $Rows) {
        $n++
        Write-Host ('  {0,2}  {1}  {2}  [{3}]' -f $n,$row.Id,$row.Title,(Format-TLValue $row.Current)) -ForegroundColor Cyan
        Write-Host "      $($row.Registry)  [$($row.Kind)]"
        Write-Host ('      ' + (Get-TLText '可选值  ' 'Choices  ') + ($row.Choices -join ' / '))
        Write-Host "      $($row.Note)"
        if (!$row.History.Count) { continue }
        Write-Host (Get-TLText '      最近记录（原值 → 目标值）' '      Recent receipts (original -> target)') -ForegroundColor DarkGray
        for ($i=0; $i -lt [Math]::Min(3,$row.History.Count); $i++) {
            $eventRow=$row.History[$i]
            $state=if ($script:TLChinese) { $labels[$eventRow.State] } else { $eventRow.State }
            Write-Host ('      {0}  {1} → {2}  [{3}]' -f $eventRow.Receipt,$eventRow.Before,$eventRow.After,$state)
        }
    }
}

function Show-TLInventory([object[]]$Rows) {
    $n = 0
    $group=''
    foreach ($row in $Rows) {
        $n++
        $category=$row.Id.Split('.')[0]
        if ($category -ne $group) {
            $group=$category
            $names = @{
                explorer=(Get-TLText '资源管理器' 'File Explorer')
                taskbar=(Get-TLText '任务栏' 'Taskbar')
                quiet=(Get-TLText '提示和推荐' 'Suggestions')
                look=(Get-TLText '外观与交互' 'Appearance and interaction')
            }
            Write-Host ('  ' + $names[$group]) -ForegroundColor Cyan
        }
        Write-Host ('  {0,2}  {1,-22} ' -f $n,$row.Id) -NoNewline
        $color = if ($row.Current -in 'unreadable','locked') { 'Yellow' } else { 'Green' }
        Write-Host ('{0,-10} ' -f $row.Current) -ForegroundColor $color -NoNewline
        Write-Host "$($row.Title)  " -NoNewline
        Write-Host ($row.Choices -join ' / ') -ForegroundColor DarkGray
    }
    Write-Host (Get-TLText '  unset 表示未写入，不猜测系统默认值。locked 表示当前值或类型未识别，保留原状。' '  unset = no explicit value. locked = unknown type or value, preserved.') -ForegroundColor DarkGray
}

function Show-TLRow([object[]]$Rows, [string]$Mode, [switch]$Interactive, [switch]$Sample) {
    $labels = @{
        change='待修改'; same='一致'; blocked='保护'; 'no-data'='缺失'; closed='已结束'
        restored='已是原值'; newer='有更新记录'; conflict='另有修改'; applied='已写入'; undone='已撤销'
    }
    $heading = switch ($Mode) {
        'Compare'  { Get-TLText '对比  /  备份 → 对照值（仅显示差异和无法比较项）' 'Compare  /  baseline -> comparison (differences and gaps only)' }
        'Undo'     { Get-TLText '撤销预览  /  当前 → 原值' 'Undo preview  /  current -> original' }
        'Undone'   { Get-TLText '撤销结果  /  修改前 → 原值' 'Undo results  /  previous -> original' }
        'Applied'  { Get-TLText '应用结果  /  修改前 → 目标值' 'Apply results  /  previous -> target' }
        'Restore'  { Get-TLText '还原预览  /  当前 → 备份值' 'Restore preview  /  current -> backup' }
        default    { Get-TLText '方案预览  /  当前 → 目标值' 'Plan preview  /  current -> target' }
    }
    Write-Host ''
    Write-Host "  $heading" -ForegroundColor Cyan
    $n=0
    foreach ($row in $Rows) {
        if ($Mode -eq 'Compare' -and $row.Status -eq 'same') { continue }
        $n++
        $label = $row.Status
        if ($script:TLChinese) { $label=$labels[$row.Status] }
        if ($row.Status -eq 'change' -and $Mode -eq 'Compare') { $label=Get-TLText '变化' 'diff' }
        $color = switch ($row.Status) {
            'change' { 'Cyan' }
            { $_ -in 'applied','undone','restored' } { 'Green' }
            { $_ -in 'same','closed' } { 'DarkGray' }
            default { 'Yellow' }
        }
        Write-Host ('  {0,2}  {1,-22} ' -f $n,$row.Id) -NoNewline
        Write-Host "$($row.Title)   " -NoNewline
        if ($row.Status -in 'conflict','newer','closed','blocked','no-data') {
            $value = Format-TLValue $row.Before
            if ($row.Status -in 'blocked','no-data') { $value += ' / ' + (Format-TLValue $row.After) }
        } else { $value = (Format-TLValue $row.Before) + ' → ' + (Format-TLValue $row.After) }
        Write-Host "$value  [$label]" -ForegroundColor $color
    }
    $same = @($Rows | Where-Object Status -eq 'same').Count
    $diff = @($Rows | Where-Object Status -In 'change','applied','undone').Count
    $skip = $Rows.Count - $same - $diff
    Write-Host ''
    Write-Host (Get-TLText "  共 $($Rows.Count) 项   ·   差异 $diff   ·   一致 $same   ·   跳过 $skip" "  $($Rows.Count) items   /   $diff different   /   $same same   /   $skip skipped")
    if ($Mode -in 'Plan','Restore' -and @($Rows | Where-Object Status -eq 'blocked').Count) {
        Write-Host (Get-TLText '  有受保护项，整批暂停。请仅选择可修改项。' '  Protected item in plan. Select only supported IDs to apply.') -ForegroundColor Yellow
    }
    if (@($Rows | Where-Object { $_.Id -eq 'taskbar.search' -and $_.Status -in 'blocked','no-data' }).Count) {
        Write-Host (Get-TLText '  搜索和小组件可在“设置 → 个性化 → 任务栏”中调整。' '  For search and widgets, use Settings > Personalization > Taskbar.') -ForegroundColor Yellow
    }
    if ($Mode -in 'Restore','Undo' -and @($Rows | Where-Object { $_.After -eq 'unset' -and $_.Status -eq 'change' }).Count) {
        Write-Host (Get-TLText '  还原到“未写入”会删除对应的值，不删除整个注册表项。' '  Restoring unset removes the individual value. The key remains.') -ForegroundColor Yellow
    }
    if ($Mode -in 'Undo','Undone' -and $skip) {
        Write-Host (Get-TLText '  保留手动修改。若有更新记录，请先撤销对应的新记录。' '  Manual edits are preserved. Undo newer entries for the same setting first.') -ForegroundColor Yellow
    }
    if ($diff -and !$Interactive -and $Mode -in 'Plan','Restore','Undo' -and !@($Rows | Where-Object Status -eq 'blocked').Count) {
        Write-Host (Get-TLText '  当前为预览。确认后可在命令末尾加 -Apply。' '  Preview only. Append -Apply to commit after review.') -ForegroundColor DarkGray
    }
    if ($Sample -and $Mode -in 'Applied','Undone') {
        Write-Host (Get-TLText '  仅模拟变更，退出后不保留本次演示记录。' '  Simulated changes and receipts disappear on exit.') -ForegroundColor Green
    } elseif ($diff -and $Mode -in 'Applied','Undone') {
        Write-Host (Get-TLText '  已回读校验。部分外观变化需要重新打开应用或注销后登录。' '  Values verified. Some visual changes need an app restart or a new sign-in.') -ForegroundColor Green
    }
}

function Show-TLHistory([object[]]$Rows) {
    if (!$Rows.Count) { Write-Host (Get-TLText '  暂无记录。' '  No history yet.'); return }
    $n=0
    foreach ($row in $Rows) {
        $n++
        Write-Host ('  {0,2}  {1}  {2}/{3}  ' -f $n,$row.Id,$row.Pending,$row.Total) -ForegroundColor Cyan -NoNewline
        Write-Host ($row.ActiveIds -join ', ')
    }
    Write-Host (Get-TLText '  时间为 UTC，分数为未结束项数 / 总项数。' '  UTC receipt IDs. Counts show open / total entries.') -ForegroundColor DarkGray
}

function Show-TLCoverage($Coverage) {
    foreach ($stats in $Coverage) {
        $counts = @($stats.Supported,$stats.Assignments,$stats.Protected,$stats.Other)
        $line = Get-TLText '  .reg 赋值行   支持 {0}/{1}   ·   保护 {2}   ·   其他 {3}。仅处理清单内的值。' '  .reg assignments   {0}/{1} supported   /   {2} protected   /   {3} outside scope. Values only.'
        Write-Host ($line -f $counts) -ForegroundColor Yellow
    }
}

function Show-TLResult($Context, [string]$Mode, [object[]]$Rows, $ReceiptId, [int]$Saved, [switch]$AsJson, $Coverage=$null) {
    if ($AsJson) {
        $result = [ordered]@{
            Version=$script:TLVersion; Mode=$Mode; Demo=$Context.Sample; Build=$Context.Build
            Writable=$Context.Writable; Receipt=$ReceiptId; Exported=$Saved; Rows=$Rows; RegFiles=$Coverage
        }
        return ConvertTo-Json -InputObject $result -Depth 6
    }
    Show-TLBanner $Context
    Show-TLCoverage $Coverage
    switch ($Mode) {
        'List'    { Show-TLInventory $Rows }
        'Find'    { Show-TLMatches $Rows }
        'History' { Show-TLHistory $Rows }
        'Snapshot' { }
        default   { Show-TLRow $Rows $Mode -Sample:$Context.Sample }
    }
    if ($ReceiptId) {
        Write-Host "  $ReceiptId" -ForegroundColor Cyan
        if ($Mode -eq 'Applied' -and !$Context.Sample) {
            Write-Host "  .\TweakLedger.ps1 -Undo $ReceiptId" -ForegroundColor DarkGray
        }
    }
    if ($Saved) { Write-Host (Get-TLText "  已导出 $Saved 项。" "  Exported $Saved preferences.") -ForegroundColor Green }
}
#endregion
#region Interactive menu
function Read-TLAnswer([string]$Zh,[string]$En) {
    $answer = Read-Host ('  ' + (Get-TLText $Zh $En))
    if ($null -eq $answer) { return '' }
    return $answer.Trim().Trim('"')
}

function Select-TLRow([object[]]$Rows, [string]$Numbers) {
    $seen=@{}
    foreach ($part in ($Numbers -split '[,，\s]+')) {
        if ($part -notmatch '^\d{1,3}$' -or [int]$part -lt 1 -or [int]$part -gt $Rows.Count) {
            throw 'Choose one or more displayed numbers / 请选择列表内的编号'
        }
        $n=[int]$part
        if (!$seen.ContainsKey($n)) { $Rows[$n-1]; $seen[$n]=$true }
    }
}

function Show-TLPicker($Context, [string]$Query='') {
    if ($Query) {
        $items = @(Find-TLSetting $Context $Query)
        Show-TLMatches $items
        if (!$items.Count) { return }
    } else {
        $items = @(Get-TLInventory $Context @())
        Show-TLInventory $items
    }
    $numbers = Read-TLAnswer '选择编号，可用逗号分隔，回车取消' 'Item numbers separated by commas, Enter to cancel'
    if (!$numbers) { return }
    $targets = [ordered]@{}
    foreach ($row in (Select-TLRow $items $numbers)) {
        Write-Host ''
        Write-Host "  $($row.Title)   /   $(Format-TLValue $row.Current)" -ForegroundColor Cyan
        Write-Host "  $($row.Note)"
        Write-Host "  $($row.Registry)" -ForegroundColor DarkGray
        if ($row.Current -in 'locked','unreadable') {
            Write-Host (Get-TLText '  保留原值，请在系统设置中检查。' '  Preserved. Check Windows Settings.') -ForegroundColor Yellow
            continue
        }
        for ($i=0; $i -lt $row.Choices.Count; $i++) {
            Write-Host "  $($i+1) $(Format-TLValue $row.Choices[$i])" -NoNewline
        }
        Write-Host ''
        $value = Read-TLAnswer '选择编号或输入选项，回车跳过' 'Number or token, Enter to skip'
        if (!$value) { continue }
        if ($value -match '^[1-9]$' -and [int]$value -le $row.Choices.Count) { $value=$row.Choices[[int]$value-1] }
        if (!(Test-TLToken $script:TLCatalog[$row.Id] $value)) { throw 'Unknown choice / 选项无效' }
        $targets[$row.Id]=$value
    }
    if ($targets.Count) { return $targets }
}

function Show-TLSavePrompt($Values, [switch]$IsSnapshot) {
    $ext = if ($IsSnapshot) { '.tls' } else { '.tlp' }
    $file = Read-TLAnswer "保存到新文件 ($ext)，回车取消" "Save as new file ($ext), Enter to cancel"
    if (!$file) { return }
    if (![IO.Path]::GetExtension($file)) { $file += $ext }
    $count = Write-TLPortable $file $Values -IsSnapshot:$IsSnapshot
    Write-Host (Get-TLText "  已保存 $count 项 → $file" "  Saved $count items -> $file") -ForegroundColor Green
}

function Show-TLReview($Context, $Targets, [string]$Mode='Plan', [string]$ReceiptId='') {
    $ids = @()
    while ($true) {
        if ($Mode -eq 'Undo') {
            $preview = Get-TLUndoPlan $Context $ReceiptId $ids
            $rows = $preview.Rows
        } else { $rows = @(Get-TLPlanRow $Context $Targets) }
        Show-TLRow $rows $Mode -Interactive -Sample:$Context.Sample
        $choices = Get-TLText 'N 仅选部分  ·  I 详情  ·  A 确认  ·  回车返回' 'N subset  /  I details  /  A confirm  /  Enter back'
        if ($Mode -eq 'Plan') { $choices += (Get-TLText '   ·   S 导出方案' '   /   S export profile') }
        $cmd = Read-TLAnswer $choices $choices
        if ($cmd -eq 'i') {
            foreach ($row in $rows) {
                $item = $script:TLCatalog[$row.Id]
                Write-Host "  $($item.Title)   ·   $($item.Note)"
                Write-Host "  HKCU\$($item.Path)\$($item.Name)  [$($item.Kind)]" -ForegroundColor DarkGray
            }
            continue
        }
        if ($cmd -eq 'n') {
            $numbers = Read-TLAnswer '保留的编号，用逗号分隔' 'Numbers to keep, separated by commas'
            if (!$numbers) { return }
            $ids = @(Select-TLRow $rows $numbers | ForEach-Object { $_.Id })
            if ($Mode -ne 'Undo') { $Targets = Get-TLSubset $Targets $ids }
            continue
        }
        if ($cmd -eq 's' -and $Mode -eq 'Plan') { Show-TLSavePrompt $Targets; return }
        if ($cmd -ne 'a') { return }
        if (!$Context.Writable) { throw 'Read only / 当前为只读环境' }
        if ($Mode -ne 'Undo' -and @($rows | Where-Object Status -eq 'blocked').Count) { throw 'Use N to exclude blocked items / 请先用 N 排除受保护项' }
        if (!@($rows | Where-Object Status -in 'change','restored').Count) { return }
        if ($Context.Sample) { Write-Host (Get-TLText '  演示模式，变更仅留在内存中。' '  Demo changes stay in memory.') -ForegroundColor Yellow }
        else { Write-Host (Get-TLText '  即将修改当前用户的注册表设置。' '  This will edit your current user registry.') -ForegroundColor Yellow }
        $confirm = Read-TLAnswer '输入 APPLY 执行，其他输入取消' 'Type APPLY to proceed, anything else cancels'
        if ($confirm -cne 'APPLY') { return }
        if ($Mode -eq 'Undo') {
            $done = @(Invoke-TLUndo $Context $preview)
            Show-TLRow $done 'Undone' -Interactive -Sample:$Context.Sample
        } else {
            $key = Invoke-TLChange $Context $rows
            Show-TLRow $rows 'Applied' -Interactive -Sample:$Context.Sample
            if ($key) { Write-Host "  $key" -ForegroundColor Cyan }
        }
        return
    }
}

function Show-TLComparison($Context) {
    $file = Read-TLAnswer '输入或拖入 .tls 快照或 .reg 备份' 'Enter or drag a .tls snapshot or .reg export'
    if (!$file) { return }
    $coverage = [Collections.Generic.List[object]]::new()
    $beforeMap = Read-TLBaseline $file $coverage
    Show-TLCoverage $coverage
    $current = Get-TLSnapshot $Context
    $rows = @(Get-TLDifference $beforeMap $current @())
    while ($true) {
        Show-TLRow $rows 'Compare'
        $delta = @($rows | Where-Object Status -eq 'change')
        if (!$delta.Count) { return }
        $choice = Read-TLAnswer 'N 仅选部分  ·  S 导出当前值  ·  R 预览还原  ·  回车返回' 'N subset  /  S export current  /  R preview restore  /  Enter back'
        if ($choice -ne 'n') { break }
        # Match the visible numbering, including protected entries but excluding
        # unchanged rows. Only actual changes can become targets below.
        $visible = @($rows | Where-Object Status -ne 'same')
        $numbers = Read-TLAnswer '保留的编号，用逗号分隔' 'Numbers to keep, separated by commas'
        if (!$numbers) { return }
        $rows = @(Select-TLRow $visible $numbers)
    }
    $selected = [ordered]@{}
    if ($choice -eq 's') {
        foreach ($row in $delta) {
            if ($row.After -ne 'unset') { $selected[$row.Id]=$row.After }
        }
        if ($selected.Count -ne $delta.Count) {
            Write-Host (Get-TLText '  已略过未写入项。方案只保存明确的偏好。' '  Omitted absent values. Profiles store explicit preferences only.') -ForegroundColor Yellow
        }
        if (!$selected.Count) { return }
        Show-TLSavePrompt $selected
    } elseif ($choice -eq 'r') {
        foreach ($row in $delta) { $selected[$row.Id]=$row.Before }
        Show-TLReview $Context $selected 'Restore'
    }
}

function Show-TLMenu($Context) {
    while ($true) {
        Show-TLBanner $Context
        Write-Host ''
        if ($script:TLChinese) {
            Write-Host '  先看差异，再决定是否应用。建议先按 6 保存快照。'
            Write-Host ''
            Write-Host '  1  减少打扰   关闭推荐、使用技巧和设置提醒'
            Write-Host '  2  工作桌面   显示后缀、完整路径，调整任务栏'
            Write-Host '  3  精简界面   减少打扰，收起角标，关闭透明效果'
            Write-Host ''
            Write-Host '  4  逐项定制             5  预览方案 .tlp 或 .reg'
            Write-Host '  6  保存当前快照         7  对比快照或 .reg'
            Write-Host '  8  查看记录与撤销       9  导出当前可移植配置'
            Write-Host '  F  搜索设置和修改记录   L  English   Q  退出'
        } else {
            Write-Host '  Preview before applying. Press 6 for a baseline snapshot.'
            Write-Host ''
            Write-Host '  1  Quiet   Reduce Start tips, welcome and setup prompts'
            Write-Host '  2  Work    Reveal extensions, paths and adjust the taskbar'
            Write-Host '  3  Lean    Quiet plus fewer badges and less transparency'
            Write-Host ''
            Write-Host '  4  Pick settings         5  Preview .tlp or .reg'
            Write-Host '  6  Save snapshot         7  Compare snapshot or .reg'
            Write-Host '  8  History and undo      9  Export portable preferences'
            Write-Host '  F  Find settings and history   L  中文   Q  Quit'
        }
        Write-Host ''
        $option = Read-TLAnswer '选择' 'Choose'
        try {
            switch ($option) {
                'f' {
                    $query=Read-TLAnswer '搜索名称、ID 或注册表值名，回车返回' 'Name, ID or registry value name, Enter to cancel'
                    if ($query) {
                        $custom=Show-TLPicker $Context $query
                        if ($custom) { Show-TLReview $Context $custom }
                    }
                }
                '1' { Show-TLReview $Context $script:TLPresets.Quiet }
                '2' { Show-TLReview $Context $script:TLPresets.Work }
                '3' { Show-TLReview $Context $script:TLPresets.Lean }
                '4' {
                    $custom = Show-TLPicker $Context
                    if ($custom) { Show-TLReview $Context $custom }
                }
                '5' {
                    $file = Read-TLAnswer '输入或拖入 .tlp 或 .reg 文件' 'Enter or drag a .tlp or .reg file'
                    if ($file) {
                        $coverage = [Collections.Generic.List[object]]::new()
                        $selection = Resolve-TLSelection '' $file @() $coverage
                        Show-TLCoverage $coverage
                        Show-TLReview $Context $selection
                    }
                }
                '6' { Show-TLSavePrompt (Get-TLSnapshot $Context) -IsSnapshot }
                '7' { Show-TLComparison $Context }
                '8' {
                    $log = @(Get-TLHistory $Context)
                    Show-TLHistory $log
                    if ($log.Count) {
                        $n = Read-TLAnswer '输入编号预览撤销，回车返回' 'Receipt number to preview undo, Enter back'
                        if ($n) {
                            $choice = @(Select-TLRow $log $n)
                            if ($choice.Count -ne 1) { throw 'Select one receipt / 请选择一条记录' }
                            Show-TLReview $Context $null 'Undo' $choice[0].Id
                        }
                    }
                }
                '9' { Show-TLSavePrompt (Get-TLSnapshot $Context) }
                'l' { $script:TLChinese = !$script:TLChinese; $script:TLCatalog = Get-TLCatalog }
                'q' { return }
                ''  { return }
                default { Write-Host (Get-TLText '  请输入菜单编号。' '  Enter a menu option.') -ForegroundColor Yellow }
            }
        } catch { Write-Host ("  " + $_.Exception.Message) -ForegroundColor Yellow }
    }
}
#endregion
#region Command line
# Dot-sourcing loads the functions only, for the offline test suite.
if ($MyInvocation.InvocationName -eq '.') { return }
try {
    $mode = $PSCmdlet.ParameterSetName
    if (($mode -eq 'List' -and !$List) -or ($mode -eq 'History' -and !$History)) {
        throw 'Choose -List or -History without a false switch value / 请直接使用 -List 或 -History'
    }
    $context = Get-TLContext -Sample:$Demo
    $coverage = [Collections.Generic.List[object]]::new()
    $key = $null
    $saved = 0
    $rows = @()
    if ($mode -eq 'Menu') {
        if (!$WhatIfPreference -and ($Menu -or ![Console]::IsInputRedirected)) { Show-TLMenu $context; return }
        $mode='List'
    }
    if ($Apply -and $SaveProfile) { throw 'Export separately before applying / 请先单独导出方案' }
    # Native WhatIf text belongs on the console, not before a JSON document.
    $process = !($Json -and $WhatIfPreference)
    $export = $SaveProfile -and $process -and $PSCmdlet.ShouldProcess($SaveProfile,'Export portable preferences')
    $storeName = if ($context.Sample) { 'TweakLedger demo' } else { 'HKCU and TweakLedger history' }
    switch ($mode) {
        'List' {
            $rows = @(Get-TLInventory $context $Only)
            if ($export) {
                $values = [ordered]@{}
                foreach ($row in $rows) { $values[$row.Id]=$row.Current }
                $saved = Write-TLPortable $SaveProfile $values
            }
        }
        'Snapshot' {
            if ($process -and $PSCmdlet.ShouldProcess($Snapshot,'Save snapshot')) {
                $saved = Write-TLPortable $Snapshot (Get-TLSnapshot $context) -IsSnapshot
            }
        }
        'Compare' {
            $from = Read-TLBaseline $Compare $coverage
            if ($Against) { $to = Read-TLBaseline $Against $coverage }
            else { $to = Get-TLSnapshot $context }
            $rows = @(Get-TLDifference $from $to $Only)
            if ($export) {
                $delta = [ordered]@{}
                foreach ($row in $rows) { if ($row.Status -eq 'change') { $delta[$row.Id]=$row.After } }
                $saved = Write-TLPortable $SaveProfile $delta
            }
        }
        'Find' { $rows = @(Find-TLSetting $context $Find) }
        'History' { $rows = @(Get-TLHistory $context) }
        'Undo' {
            $preview = Get-TLUndoPlan $context $Undo $Only
            $key = $preview.Record.Id
            $rows = $preview.Rows
            if ($Apply -and $process -and $PSCmdlet.ShouldProcess($storeName,"Undo $key")) {
                $rows = @(Invoke-TLUndo $context $preview)
                $mode = 'Undone'
            }
        }
        { $_ -in 'Plan','Restore' } {
            if ($mode -eq 'Restore') { $targets = Read-TLBaseline $Restore $coverage }
            else { $targets = Resolve-TLSelection $Preset $Plan $Set $coverage }
            $targets = Get-TLSubset $targets $Only
            $rows = @(Get-TLPlanRow $context $targets)
            # The baseline could not represent these values. There is no target to
            # restore. An explicit -Only request still reports them as blocked.
            if ($mode -eq 'Restore' -and !$Only) {
                foreach ($row in $rows) {
                    if ($row.After -in 'locked','unreadable') { $row.Status='no-data' }
                }
            }
            if ($export) { $saved = Write-TLPortable $SaveProfile $targets }
            if ($Apply -and $process -and $PSCmdlet.ShouldProcess($storeName,"Apply $mode ($($rows.Count) selected)")) {
                $writeRows = @($rows | Where-Object Status -ne 'no-data')
                if (!$writeRows.Count) { throw 'No restorable settings / 没有可还原的设置' }
                $key = Invoke-TLChange $context $writeRows
                $mode = 'Applied'
            }
        }
        default { throw 'Unknown operation / 未知操作' }
    }
    Show-TLResult $context $mode $rows $key $saved -AsJson:$Json -Coverage $coverage
    if ($mode -eq 'Undone' -and @($rows | Where-Object Status -in 'conflict','newer').Count) { exit 2 }
} catch {
    if ($Json) { ConvertTo-Json -InputObject ([ordered]@{Error=$_.Exception.Message}) -Compress }
    else { [Console]::Error.WriteLine('TweakLedger | ' + $_.Exception.Message) }
    exit 1
}
#endregion

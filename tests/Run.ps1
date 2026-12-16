#Requires -Version 5.1
# No Pester dependency. Real registry tests use an empty, process-private app hive.
[CmdletBinding()]
param([switch]$MemoryOnly)

Set-StrictMode -Version 3.0
$ErrorActionPreference='Stop'
$script:EntryPoint = [IO.Path]::Combine((Split-Path $PSScriptRoot -Parent),'TweakLedger.ps1')
. $script:EntryPoint -Demo -Language en
. ([IO.Path]::Combine($PSScriptRoot,'PrivateHive.ps1'))
$script:Passed=0
$script:Failed=0
$script:WriteSetting = (Get-Command Write-TLValue).ScriptBlock

function Test-Case([string]$Name,[scriptblock]$Run) {
    try {
        $null = & $Run
        $script:Passed++
        Write-Output "PASS  $Name"
    } catch {
        $script:Failed++
        Write-Output "FAIL  $Name / $($_.Exception.Message)"
        Write-Output $_.ScriptStackTrace
    }
}
function Assert-True($Value, [string]$Message='Condition was false') {
    if (!$Value) { throw $Message }
}
function Assert-Equal($Actual,$Expected,[string]$Message='Unexpected result') {
    if ($Actual -is [array] -or $Expected -is [array]) { throw 'Compare individual items explicitly' }
    if ($Actual -cne $Expected) { throw "$Message (expected [$Expected], got [$Actual])" }
}
function Assert-Fails([scriptblock]$Action, [string]$Pattern='.') {
    try { $null=& $Action } catch {
        if ($_.Exception.Message -notmatch $Pattern) { throw }
        return
    }
    throw "Expected a failure matching $Pattern"
}
function Get-Fingerprint($Ctx) {
    ConvertTo-Json -InputObject (Get-TLSnapshot $Ctx) -Compress
}
function Invoke-SamplePlan($Ctx, [string]$Pairs) {
    $selection = Resolve-TLSelection '' '' $Pairs
    $rows = @(Get-TLPlanRow $Ctx $selection)
    Invoke-TLChange $Ctx $rows
}
function New-TestFile([string]$Ext, [string]$Text, $Encoding=[Text.Encoding]::UTF8) {
    $path = [IO.Path]::Combine($script:TestDir,[guid]::NewGuid().ToString('N') + $Ext)
    [IO.File]::WriteAllText($path,$Text,$Encoding)
    return $path
}
function New-TrialName([string]$Ext) {
    [IO.Path]::Combine($script:TestDir,'sample [测试] '+[guid]::NewGuid().ToString('N')+$Ext)
}

function Invoke-MemoryChecks {
    Test-Case 'Every address and every setting ID is unique' {
        Assert-Equal $script:TLCatalog.Count 25
        $addresses=@{}
        foreach ($item in $script:TLCatalog.Values) {
            $address=$item.Path+'\'+$item.Name
            Assert-True (!$addresses.ContainsKey($address)) $address
            Assert-True ($item.Id -cmatch '^[a-z]+\.[a-z]+$') $item.Id
            Assert-True ($item.Path -match '^(Software\\Microsoft\\Windows\\|Control Panel\\Desktop$)') $item.Path
            $addresses[$address]=$true
        }
    }
    Test-Case 'All choices round-trip with the exact registry type' {
        foreach ($item in $script:TLCatalog.Values) {
            foreach ($token in $item.Choices.Keys) {
                $raw = ConvertTo-TLRaw $item $token
                if ($item.Kind -eq 'String') { Assert-True ($raw -is [string]) }
                else { Assert-True ($raw -is [int]) }
                Assert-Equal (ConvertFrom-TLRaw $item $raw $item.Kind) $token $item.Id
            }
        }
    }
    Test-Case 'Unknown values and mismatched kinds remain protected' {
        Assert-Equal (ConvertFrom-TLRaw $script:TLCatalog['taskbar.search'] 5 DWord) locked
        Assert-Equal (ConvertFrom-TLRaw $script:TLCatalog['explorer.hidden'] '1' String) locked
        Assert-Equal (ConvertFrom-TLRaw $script:TLCatalog['look.menu'] '020' String) locked
        Assert-Equal (ConvertFrom-TLRaw $script:TLCatalog['look.menu'] '5001' String) locked
        Assert-Equal (ConvertFrom-TLRaw $script:TLCatalog['taskbar.hover'] 1 DWord) '1ms'
    }
    Test-Case 'Both supported delay types accept only canonical 1–5000ms values' {
        foreach ($id in 'look.menu','taskbar.hover') {
            foreach ($v in '1ms','27ms','5000ms') { Assert-True (Test-TLToken $script:TLCatalog[$id] $v) }
            foreach ($v in '0ms','-1ms','5001ms','01ms','7s','1.5ms','1MS','17','99999ms') {
                Assert-True (!(Test-TLToken $script:TLCatalog[$id] $v)) $v
            }
        }
        Assert-True (!(Test-TLToken $script:TLCatalog['quiet.start'] '300ms'))
    }
    Test-Case 'Presets are read-only and valid, with explicit overrides' {
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        foreach ($n in $script:TLPresets.Keys) {
            $targets=Resolve-TLSelection $n '' @()
            $rows=@(Get-TLPlanRow $ctx $targets)
            Assert-Equal @($rows | Where-Object Status -eq blocked).Count 0
            Assert-Equal $rows.Count $targets.Count
        }
        $work=Resolve-TLSelection Work '' @('explorer.home=home','taskbar.hover=270ms')
        Assert-Equal $work['explorer.home'] home
        Assert-Equal $script:TLPresets.Work['explorer.home'] pc
        Assert-Equal (Get-Fingerprint $ctx) $old
        Assert-Equal $ctx.Receipts.Count 0
    }
    Test-Case 'Profile rejects unknown IDs, malformed values and duplicate declarations' {
        foreach ($bad in 'unknown.name=on','explorer.hidden=unset','quiet.tips=On','; start','explorer.hidden=1','HKCU\Fake=1','look.menu=$(whoami)') {
            Assert-Fails { ConvertFrom-TLAssignment @($bad) }
        }
        Assert-Fails { ConvertFrom-TLAssignment @('quiet.tips=on','quiet.tips=off') } 'Duplicate'
        Assert-Fails { ConvertFrom-TLAssignment @('# no settings') }
        Assert-Fails { Resolve-TLSelection Work 'never.tlp' @() }
    }
    Test-Case 'Selection typos cannot silently expand a plan' {
        $map=$script:TLPresets.Work
        Assert-Fails { Get-TLSubset $map @('') }
        Assert-Fails { Get-TLSubset $map 'taskbar.hover,none' }
        Assert-Fails { Get-TLSubset $map 'taskbar.hover,' }
        Assert-Equal (Get-TLSubset $map 'taskbar.hover,explorer.home').Count 2
        Assert-Equal (Get-TLSubset $map 'TASKBAR.HOVER').Keys[0] 'taskbar.hover'
    }
    Test-Case 'Snapshot round-trip, Unicode, square brackets, no overwrite' {
        $ctx=Get-TLContext -Sample
        $path=New-TrialName '.tls'
        $snap=Get-TLSnapshot $ctx
        Assert-Equal (Write-TLPortable $path $snap -IsSnapshot) 25
        $loaded=Read-TLBaseline $path
        foreach ($id in $snap.Keys) { Assert-Equal $loaded[$id] $snap[$id] }
        $original=[IO.File]::ReadAllText($path)
        Assert-Fails { Write-TLPortable $path $snap -IsSnapshot }
        Assert-Equal ([IO.File]::ReadAllText($path)) $original
        Assert-Fails { Read-TLPortable $path }
    }
    Test-Case 'Export omits absent, locked and unreadable settings' {
        $ctx=Get-TLContext -Sample
        $ctx.Data['look.apps']='unreadable'
        $path=New-TrialName '.tlp'
        $count=Write-TLPortable $path (Get-TLSnapshot $ctx)
        $loaded=Read-TLPortable $path
        Assert-Equal $loaded.Count $count
        foreach ($v in $loaded.Values) { Assert-True ($v -notin 'locked','unset','unreadable') }
        Assert-True ([IO.File]::ReadAllText($path) -notmatch 'HKCU|\\|S-1-5-')
        Assert-Fails { Write-TLPortable (New-TrialName '.tlp') @{'look.apps'='unset'} }
    }
    Test-Case 'Wrong file types, invalid headers and oversized inputs fail closed' {
        Assert-Fails { Read-TLBaseline (New-TestFile '.ps1' 'never run') }
        Assert-Fails { Read-TLBaseline (New-TestFile '.tls' 'wrong') }
        Assert-Fails { Read-TLBaseline (New-TestFile '.reg' 'REGEDIT4') }
        Assert-Fails { Read-TLPortable (New-TestFile '.tlp' ('z'*65537)) } 'larger'
        Assert-Fails { Read-TLBaseline (New-TestFile '.reg' ('x'*8388609)) } 'larger'
    }
    Test-Case 'Regedit v5 UTF-16 export accepts only recognized HKCU entries' {
        $sample=@'
Windows Registry Editor Version 5.00

[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced]
"ExtendedUIHoverTime"=dword:00000001
"HideFileExt"=dword:00000000
"OtherSecret"="must never appear"
[HKEY_LOCAL_MACHINE\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced]
"Hidden"=dword:00000001
[HKEY_CURRENT_USER\Control Panel\Desktop]
"MenuShowDelay"="20"
'@
        $map = Read-TLBaseline (New-TestFile '.reg' $sample ([Text.Encoding]::Unicode))
        Assert-Equal $map.Count 3
        Assert-Equal $map['taskbar.hover'] '1ms'
        Assert-Equal $map['look.menu'] '20ms'
        Assert-Equal $map['explorer.extensions'] show
        Assert-True (!$map.Contains('explorer.hidden'))
    }
    Test-Case 'Partial export omits absent lines, filters unsupported edits and continuations' {
        $sample=@'
Windows Registry Editor Version 5.00
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced]
"Hidden"=-
"HideFileExt"="0"
"Other"=hex:01,02,\
"AutoCheckSelect"=dword:00000001
[-HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced]
"IconsOnly"=dword:00000000
'@
        $map=Read-TLBaseline (New-TestFile '.reg' $sample)
        Assert-Equal $map.Count 2
        Assert-Equal $map['explorer.hidden'] locked
        Assert-Equal $map['explorer.extensions'] locked
    }
    Test-Case 'Ambiguous and unrelated reg exports are rejected' {
        $sample=@'
Windows Registry Editor Version 5.00
[HKEY_CURRENT_USER\Control Panel\Desktop]
"MenuShowDelay"="200"
"menushowdelay"="100"
'@
        Assert-Fails { Read-TLBaseline (New-TestFile '.reg' $sample) } 'Ambiguous'
        Assert-Fails { Read-TLBaseline (New-TestFile '.reg' ($sample -replace 'HKEY_CURRENT_USER','HKEY_LOCAL_MACHINE')) } 'No supported'
    }
    Test-Case 'Two partial baselines distinguish missing coverage from a missing value' {
        $before=[ordered]@{'look.menu'='1ms'; 'taskbar.align'='left'; 'explorer.hidden'='unset'}
        $after=[ordered]@{'look.menu'='150ms'; 'explorer.home'='pc'; 'explorer.hidden'='show'}
        $rows=@(Get-TLDifference $before $after @())
        Assert-Equal $rows.Count 3
        Assert-Equal @($rows | Where-Object Status -eq change).Count 2
        Assert-Equal ($rows | Where-Object Id -eq 'taskbar.align').Status 'no-data'
    }
    Test-Case 'Demo fixture reproduces one change in thirteen settings' {
        $path=[IO.Path]::Combine((Split-Path $script:EntryPoint -Parent),'profiles','before.tls')
        $outFile=New-TrialName '.tlp'
        $report = & $script:EntryPoint -Demo -Compare $path -SaveProfile $outFile -Json | ConvertFrom-Json
        Assert-Equal $report.Rows.Count 13
        $diff=@($report.Rows | Where-Object Status -eq change)
        Assert-Equal $diff.Count 1
        Assert-Equal $diff[0].Id 'taskbar.hover'
        Assert-Equal $diff[0].Before '1ms'
        Assert-Equal $diff[0].After '150ms'
        Assert-Equal $report.Exported 1
        Assert-Equal @(($report.Rows) | Where-Object Status -eq same).Count 12
        Assert-Equal (Read-TLPortable $outFile)['taskbar.hover'] '150ms'
    }
    Test-Case 'Apply and undo are idempotent, including keys initially absent' {
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        $selection='look.border=on,explorer.extensions=show,quiet.sync=off'
        $k=Invoke-SamplePlan $ctx $selection
        Assert-Equal (Get-TLHistory $ctx).Total 2
        Assert-Equal (Invoke-SamplePlan $ctx $selection) $null
        Assert-Equal $ctx.Receipts.Count 1
        $u=@(Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx $k @()))
        Assert-Equal $u.Count 2
        Assert-Equal (Get-Fingerprint $ctx) $old
        $repeat=@(Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx $k @()))
        Assert-Equal @($repeat | Where-Object Status -eq closed).Count 2
        Assert-Fails { Get-TLUndoPlan $ctx latest @() } 'No matching'
    }
    Test-Case 'Restore an absent value from a snapshot, then undo the restore' {
        $ctx=Get-TLContext -Sample
        $k=Invoke-TLChange $ctx @(Get-TLPlanRow $ctx @{'look.menu'='unset'})
        Assert-Equal $ctx.Data['look.menu'] unset
        $null=Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx $k @())
        Assert-Equal $ctx.Data['look.menu'] '20ms'
    }
    Test-Case 'Restricted host and one unknown state block a whole batch' {
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        Assert-Fails { Invoke-SamplePlan $ctx 'taskbar.search=icon,explorer.extensions=show' } 'blocked'
        $ctx.Writable=$false
        Assert-Fails { Invoke-SamplePlan $ctx 'look.menu=200ms' } '64-bit'
        Assert-Equal (Get-Fingerprint $ctx) $old
        Assert-Equal $ctx.Receipts.Count 0
    }
    Test-Case 'A change between preview and apply aborts before writing' {
        $ctx=Get-TLContext -Sample
        $rows=@(Get-TLPlanRow $ctx $script:TLPresets.Work)
        $ctx.Data['taskbar.hover']='500ms'
        $current=Get-Fingerprint $ctx
        Assert-Fails { Invoke-TLChange $ctx $rows } 'Stale'
        Assert-Equal (Get-Fingerprint $ctx) $current
        Assert-Equal $ctx.Receipts.Count 0
    }
    Test-Case 'Undo one item now, then the rest without overwriting manual changes' {
        $ctx=Get-TLContext -Sample
        $k=Invoke-SamplePlan $ctx 'look.menu=200ms,taskbar.align=left,taskbar.hover=300ms'
        $ctx.Data['look.menu']='100ms'
        $one=Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx $k 'taskbar.align')
        Assert-Equal $one.Status undone
        Assert-Equal $ctx.Data['taskbar.hover'] '300ms'
        $more=@(Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx latest @()))
        Assert-Equal ($more | Where-Object Id -eq 'look.menu').Status conflict
        Assert-Equal $ctx.Data['look.menu'] '100ms'
        Assert-Equal $ctx.Data['taskbar.hover'] '150ms'
        Assert-Equal (Get-TLHistory $ctx).Pending 1
    }
    Test-Case 'Undo rechecks after confirmation and never revives a new conflict' {
        $ctx=Get-TLContext -Sample
        $k=Invoke-SamplePlan $ctx 'look.menu=200ms'
        $preview=Get-TLUndoPlan $ctx $k @()
        $ctx.Data['look.menu']='400ms'
        $result=Invoke-TLUndo $ctx $preview
        Assert-Equal $result.Status conflict
        Assert-Equal $ctx.Data['look.menu'] '400ms'
        $ctx.Data['look.menu']='20ms'
        $result=Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx $k @())
        Assert-Equal $result.Status restored
        Assert-Equal (Get-TLHistory $ctx).Pending 0
    }
    Test-Case 'Undo respects the newer receipt even when the delay is back at its initial value' {
        $ctx=Get-TLContext -Sample
        $first=Invoke-SamplePlan $ctx 'taskbar.hover=300ms'
        $second=Invoke-SamplePlan $ctx 'taskbar.hover=150ms'
        $history=@(Get-TLHistory $ctx)
        Assert-Equal $history[0].Id $second
        Assert-Equal $history[1].Id $first
        Assert-Equal (Get-TLUndoPlan $ctx $first @()).Rows[0].Status newer
        $null=Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx $second @())
        Assert-Equal $ctx.Data['taskbar.hover'] '300ms'
        Assert-Equal @(Get-TLHistory $ctx)[1].Id $first
        $preview=Get-TLUndoPlan $ctx $first @()
        Assert-Equal $preview.Rows[0].Status change
        Assert-Equal $preview.Rows[0].Before '300ms'
        Assert-Equal $preview.Rows[0].After '150ms'
        $null=Invoke-TLUndo $ctx $preview
        Assert-Equal $ctx.Data['taskbar.hover'] '150ms'
    }
    Test-Case 'A newer receipt wins even if its value matches an older one' {
        $ctx=Get-TLContext -Sample
        $k1=Invoke-SamplePlan $ctx 'look.menu=100ms,taskbar.align=left'
        $k2=Invoke-SamplePlan $ctx 'look.menu=200ms'
        $k3=Invoke-SamplePlan $ctx 'look.menu=100ms'
        $out=@(Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx $k1 @()))
        Assert-Equal ($out | Where-Object Id -eq 'look.menu').Status newer
        Assert-Equal $ctx.Data['look.menu'] '100ms'
        Assert-Equal $ctx.Data['taskbar.align'] center
        foreach ($key in $k3,$k2,$k1) { $null=Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx $key @()) }
        Assert-Equal $ctx.Data['look.menu'] '20ms'
    }
    Test-Case 'Receipt owner, address, type and state cannot be supplied by a profile' {
        $ctx=Get-TLContext -Sample
        $k=Invoke-SamplePlan $ctx 'look.menu=100ms'
        $original=$ctx.Receipts[$k]
        foreach ($change in @{'Owner'='other'},@{'Number'=-1},@{'Id'='../bad'},@{'Format'='unknown'}) {
            $rec=ConvertFrom-Json $original
            foreach ($field in $change.Keys) { $rec.$field=$change[$field] }
            $ctx.Receipts[$k]=ConvertTo-Json $rec -Depth 4
            Assert-Fails { Get-TLReceipt $ctx } 'verify'
        }
        foreach ($change in @{'State'='something'},@{'Id'='unknown.id'},@{'Before'='not-a-choice'},@{'After'='20ms'}) {
            $rec=ConvertFrom-Json $original
            foreach ($field in $change.Keys) { $rec.Entries[0].$field=$change[$field] }
            $ctx.Receipts[$k]=ConvertTo-Json $rec -Depth 4
            Assert-Fails { Get-TLReceipt $ctx } 'verify'
        }
        $ctx.Receipts[$k]='{'
        Assert-Fails { Invoke-SamplePlan $ctx 'look.menu=400ms' } 'verify'
        Assert-Equal $ctx.Data['look.menu'] '100ms'
    }
    Test-Case 'Recovery handles interrupted writes without acting on planned items' {
        $ctx=Get-TLContext -Sample
        $k=Invoke-SamplePlan $ctx 'look.menu=100ms,taskbar.hover=400ms,taskbar.view=hide'
        $rec=Get-TLReceipt $ctx
        foreach ($e in $rec.Entries) {
            $e.State=switch ($e.Id) { 'look.menu' {'writing'} 'taskbar.view' {'planned'} default {'undoing'} }
        }
        Save-TLReceipt $ctx $rec
        $ctx.Data['taskbar.hover']='150ms'
        $null=Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx latest @())
        Assert-Equal $ctx.Data['look.menu'] '20ms'
        Assert-Equal $ctx.Data['taskbar.hover'] '150ms'
        Assert-Equal $ctx.Data['taskbar.view'] hide
        Assert-Equal (Get-TLHistory $ctx).Pending 0
    }
    Test-Case 'Failure on the second write compensates the first in reverse order' {
        function Write-TLValue($Context,$Id,$Expected,$Target,$Tracking=$null) {
            if ($Id -eq 'look.menu' -and $Tracking) { throw 'simulated write failure' }
            & $script:WriteSetting $Context $Id $Expected $Target $Tracking
        }
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        Assert-Fails { Invoke-SamplePlan $ctx 'explorer.home=pc,look.menu=200ms' } 'simulated write failure.*rolled back'
        Assert-Equal (Get-Fingerprint $ctx) $old
        Assert-Equal (Get-TLHistory $ctx).Pending 0
    }
    Test-Case 'A concurrent writer reaching our target first retains its change' {
        function Write-TLValue($Context,$Id,$Expected,$Target,$Tracking=$null) {
            if ($Id -eq 'look.menu' -and $Tracking) { $Context.Data[$Id]=$Target }
            & $script:WriteSetting $Context $Id $Expected $Target $Tracking
        }
        $ctx=Get-TLContext -Sample
        Assert-Fails { Invoke-SamplePlan $ctx 'explorer.home=pc,look.menu=100ms' } 'State changed'
        Assert-Equal $ctx.Data['look.menu'] '100ms'
        Assert-Equal $ctx.Data['explorer.home'] home
        Assert-Equal (Get-TLHistory $ctx).Pending 0
    }
    Test-Case 'No values change when the first write-ahead record cannot be saved' {
        function Save-TLReceipt($Context,$Record,[switch]$First) { throw 'disk full' }
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        Assert-Fails { Invoke-SamplePlan $ctx 'look.menu=100ms' } 'disk full'
        Assert-Equal (Get-Fingerprint $ctx) $old
    }
}
function Invoke-HiveChecks {
    Test-Case 'Private hive writes and verifies every choice without touching the user registry' {
        $ctx=New-TLPrivateHive $script:TestDir
        try {
            foreach ($item in $script:TLCatalog.Values) {
                $id=$item.Id
                $prev='unset'
                foreach ($token in $item.Choices.Keys) {
                    Write-TLValue $ctx $id $prev $token
                    Assert-Equal (Get-TLState $ctx $id) $token $id
                    $k=$ctx.Root.OpenSubKey($item.Path)
                    try {
                        Assert-Equal ($k.GetValueKind($item.Name).ToString()) $item.Kind $id
                        Assert-Equal ($k.GetValue($item.Name)) (ConvertTo-TLRaw $item $token) $id
                    } finally { $k.Dispose() }
                    $prev=$token
                }
                Write-TLValue $ctx $id $prev unset
                Assert-Equal (Get-TLState $ctx $id) unset $id
            }
        } finally { $ctx.Root.Dispose() }
    }
    Test-Case 'Receipt files survive a new context and restore both REG_SZ and REG_DWORD' {
        $ctx=New-TLPrivateHive $script:TestDir
        try {
            Write-TLValue $ctx 'look.menu' unset '20ms'
            Write-TLValue $ctx 'taskbar.hover' unset '1ms'
            $old=Get-Fingerprint $ctx
            $k=Invoke-SamplePlan $ctx 'taskbar.align=left,taskbar.hover=150ms,look.menu=100ms,explorer.home=pc'
            Assert-Equal (Get-TLHistory $ctx).Pending 4
            $second=$ctx.PSObject.Copy()
            $undo=Get-TLUndoPlan $second $k @('taskbar.hover','look.menu')
            $null=Invoke-TLUndo $second $undo
            Assert-Equal (Get-TLState $second 'look.menu') '20ms'
            Assert-Equal (Get-TLState $second 'taskbar.hover') '1ms'
            Assert-Equal (Get-TLHistory $second).Pending 2
            $null=Invoke-TLUndo $second (Get-TLUndoPlan $second latest @())
            Assert-Equal (Get-Fingerprint $second) $old
            Assert-Equal ([IO.Directory]::GetFiles($ctx.Directory).Count) 2
        } finally { $ctx.Root.Dispose() }
    }
    Test-Case 'Private hive protects the wrong registry type and leaves unrelated data intact' {
        $ctx=New-TLPrivateHive $script:TestDir
        try {
            $item=$script:TLCatalog['explorer.extensions']
            $k=$ctx.Root.CreateSubKey($item.Path)
            try {
                $k.SetValue($item.Name,'0',[Microsoft.Win32.RegistryValueKind]::String)
                $k.SetValue('Unrelated','leave me alone')
                Assert-Equal (Get-TLState $ctx $item.Id) locked
                Assert-Fails { Invoke-SamplePlan $ctx 'explorer.extensions=show,taskbar.view=hide' } 'blocked'
                Assert-Equal (Get-TLState $ctx 'taskbar.view') unset
                Assert-Equal ($k.GetValue('Unrelated')) 'leave me alone'
                Assert-True (![IO.Directory]::Exists($ctx.Directory))
            } finally { $k.Dispose() }
        } finally { $ctx.Root.Dispose() }
    }
    Test-Case 'An exclusive lock prevents a second writer from starting' {
        $ctx=New-TLPrivateHive $script:TestDir
        try {
            $held=Enter-TLWriter $ctx
            try { Assert-Fails { Invoke-SamplePlan $ctx 'look.menu=200ms' } 'Cannot lock' }
            finally { $held.Dispose() }
            Assert-Equal (Get-TLState $ctx 'look.menu') unset
            Assert-Equal @(Get-TLReceipt $ctx).Count 0
        } finally { $ctx.Root.Dispose() }
    }
    Test-Case 'Manual changes in an actual hive survive selective undo' {
        $ctx=New-TLPrivateHive $script:TestDir
        try {
            $k=Invoke-SamplePlan $ctx 'taskbar.hover=150ms,taskbar.align=left'
            Write-TLValue $ctx 'taskbar.hover' '150ms' '230ms'
            $undo=@(Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx $k @()))
            Assert-Equal ($undo | Where-Object Id -eq 'taskbar.hover').Status conflict
            Assert-Equal (Get-TLState $ctx 'taskbar.hover') '230ms'
            Assert-Equal (Get-TLState $ctx 'taskbar.align') unset
        } finally { $ctx.Root.Dispose() }
    }
}

function Invoke-CommandChecks {
    Test-Case 'Find matches either language, a partial ID or a registry value regardless of UI language' {
        foreach ($term in '悬停','thumbnail hover',' Taskbar.HOV ','extendeduihovertime') {
            $out=& $script:EntryPoint -Demo -Find $term -Language en -Json | ConvertFrom-Json
            Assert-Equal $out.Mode Find
            Assert-Equal $out.Rows.Count 1
            Assert-Equal $out.Rows[0].Id 'taskbar.hover'
            Assert-Equal $out.Rows[0].Current '150ms'
            Assert-Equal $out.Rows[0].History.Count 0
        }
        $out=& $script:EntryPoint -Demo -Find 'Thumbnail hover' -Language zh -Json | ConvertFrom-Json
        Assert-Equal $out.Rows[0].Title '缩略图悬停等待'
    }
    Test-Case 'Empty or unmatched searches never select the full catalog' {
        $ctx=Get-TLContext -Sample
        Assert-Fails { Find-TLSetting $ctx '  ' }
        foreach ($term in '*','[','.*','NotASetting') {
            $out=& $script:EntryPoint -Demo -Find $term -Json | ConvertFrom-Json
            Assert-Equal $out.Rows.Count 0
        }
    }
    Test-Case 'Find keeps the live value separate from historical targets across undo' {
        $ctx=Get-TLContext -Sample
        $first=Invoke-SamplePlan $ctx 'taskbar.hover=300ms,taskbar.align=left'
        $null=Invoke-SamplePlan $ctx 'look.menu=100ms'
        $second=Invoke-SamplePlan $ctx 'taskbar.hover=500ms'
        $null=Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx $second @())
        $ctx.Data['taskbar.hover']='240ms'
        $row=Find-TLSetting $ctx 'ExtendedUIHoverTime'
        Assert-Equal $row.Current '240ms'
        Assert-Equal $row.History.Count 2
        Assert-Equal $row.History[0].Receipt $second
        Assert-Equal $row.History[0].State undone
        Assert-Equal $row.History[0].Before '300ms'
        Assert-Equal $row.History[0].After '500ms'
        Assert-Equal $row.History[1].Receipt $first
        Assert-Equal $row.History[1].State applied
        $other=Find-TLSetting $ctx 'taskbar.align'
        Assert-Equal $other.History.Count 1
        Assert-Equal $other.History[0].After left
        Assert-Equal $ctx.Receipts.Count 3
    }
    Test-Case 'Search results use their displayed numbers and the existing confirmation step' {
        $ctx=Get-TLContext -Sample
        $script:TestAnswers=[Collections.Generic.Queue[string]]::new()
        foreach ($ans in 'f','hover','1','340ms','a','APPLY','f','hover','','q') { $script:TestAnswers.Enqueue($ans) }
        function Read-TLAnswer { if ($script:TestAnswers.Count) { return $script:TestAnswers.Dequeue() }; return 'q' }
        Show-TLMenu $ctx 6>$null
        Assert-Equal $ctx.Data['taskbar.hover'] '340ms'
        Assert-Equal (Get-TLHistory $ctx).Total 1
        Assert-Equal $script:TestAnswers.Count 0
    }
    Test-Case 'Search cancellation, protected entries and incorrect confirmation leave no receipt' {
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        $script:TestAnswers=[Collections.Generic.Queue[string]]::new()
        foreach ($ans in 'f','','f','*','f','taskbar.search','1','f','hover','1','300ms','a','no','q') { $script:TestAnswers.Enqueue($ans) }
        function Read-TLAnswer { if ($script:TestAnswers.Count) { return $script:TestAnswers.Dequeue() }; return 'q' }
        Show-TLMenu $ctx 6>$null
        Assert-Equal $script:TestAnswers.Count 0
        Assert-Equal $ctx.Receipts.Count 0
        Assert-Equal (Get-Fingerprint $ctx) $old
    }
    Test-Case 'Command line JSON reports the full, localized inventory' {
        $out = & $script:EntryPoint -Language zh -Demo -List -Json | ConvertFrom-Json
        Assert-Equal $out.Mode List
        Assert-Equal $out.Rows.Count 25
        Assert-Equal $out.Rows[0].Title '文件扩展名'
    }
    Test-Case 'Single-item JSON output always has an array of rows' {
        $out = & $script:EntryPoint -Demo -Preset Work -Only 'taskbar.hover' -Json | ConvertFrom-Json
        Assert-Equal $out.Rows.Count 1
        Assert-True ($out.Rows -is [array])
        Assert-Equal $out.Rows[0].Status same
    }
    Test-Case 'Preview, export, replay and compare work with independent files' {
        $snap=New-TrialName '.tls'
        $file=New-TrialName '.tlp'
        $data=& $script:EntryPoint -Demo -Snapshot $snap -Json | ConvertFrom-Json
        Assert-Equal $data.Exported 25
        $before=& $script:EntryPoint -Demo -Compare $snap -Against $snap -Json | ConvertFrom-Json
        Assert-Equal @($before.Rows | Where-Object Status -eq change).Count 0
        $saved=& $script:EntryPoint -Demo -Preset Lean -SaveProfile $file -Json | ConvertFrom-Json
        Assert-Equal $saved.Exported 10
        $plan=& $script:EntryPoint -Demo -Plan $file -Apply -Json | ConvertFrom-Json
        Assert-Equal $plan.Mode Applied
        Assert-True $plan.Receipt
        $restore=& $script:EntryPoint -Demo -Restore $snap -Only 'look.menu' -Json | ConvertFrom-Json
        Assert-Equal $restore.Rows[0].Status same
    }
    Test-Case 'Restore skips unsupported source data but explicit requests remain blocked' {
        $path=New-TestFile '.tls' (@('[TweakLedger snapshot 1]','taskbar.search=locked','look.menu=400ms') -join [Environment]::NewLine)
        $result=& $script:EntryPoint -Demo -Restore $path -Json -Apply | ConvertFrom-Json
        Assert-Equal $result.Mode Applied
        Assert-Equal ($result.Rows | Where-Object Id -eq 'look.menu').Status applied
        Assert-Equal ($result.Rows | Where-Object Id -eq 'taskbar.search').Status 'no-data'
        $explicit=& $script:EntryPoint -Demo -Restore $path -Only 'taskbar.search' -Json | ConvertFrom-Json
        Assert-Equal $explicit.Rows[0].Status blocked
    }
    Test-Case 'Full demo snapshot restores no-ops without staging unknown settings' {
        $path=New-TrialName '.tls'
        $null=& $script:EntryPoint -Demo -Snapshot $path -Json
        $result=& $script:EntryPoint -Demo -Restore $path -Json -Apply | ConvertFrom-Json
        Assert-Equal @($result.Rows | Where-Object Status -eq same).Count 24
        Assert-Equal $result.Receipt $null
    }
    Test-Case 'Plan reads values from a reg file, compare exports values from the other side' {
        $text=@'
Windows Registry Editor Version 5.00
[HKEY_CURRENT_USER\Control Panel\Desktop]
"MenuShowDelay"="400"
"Other"=dword:00000001
@="outside"
[HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced]
"LaunchTo"=dword:00000004
'@
        $file=New-TestFile '.reg' $text
        $planFile=New-TrialName '.tlp'
        $deltaFile=New-TrialName '.tlp'
        $plan=& $script:EntryPoint -Demo -Plan $file -SaveProfile $planFile -Json | ConvertFrom-Json
        $diff=& $script:EntryPoint -Demo -Compare $file -SaveProfile $deltaFile -Json | ConvertFrom-Json
        Assert-Equal (Read-TLPortable $planFile)['look.menu'] '400ms'
        Assert-Equal (Read-TLPortable $deltaFile)['look.menu'] '20ms'
        Assert-Equal $plan.RegFiles[0].Assignments 4
        Assert-Equal $diff.RegFiles[0].Supported 1
        Assert-Equal $plan.RegFiles[0].Protected 1
        Assert-Equal $plan.RegFiles[0].Other 2
        Assert-Equal $plan.Exported 1
    }
    Test-Case 'Unsupported live state stops restore even with a valid target' {
        $file=New-TestFile '.tls' (@('[TweakLedger snapshot 1]','taskbar.search=hide','quiet.start=off') -join [Environment]::NewLine)
        $result=& $script:EntryPoint -Demo -Restore $file -Apply -Json | ConvertFrom-Json
        Assert-Equal $LASTEXITCODE 1
        Assert-True ($result.Error -match 'blocked')
    }
    Test-Case 'Demo mode parses a preset with a subset and never opens a persistent store' {
        $ctx=Get-TLContext -Sample
        Assert-True ($null -eq $ctx.Root -and $null -eq $ctx.Directory)
        $out=& $script:EntryPoint -Demo -Preset Quiet -Set 'quiet.start=on' -Only 'quiet.start,quiet.tips' -Json | ConvertFrom-Json
        Assert-Equal $out.Rows.Count 2
        Assert-Equal $out.Rows[0].After on
        Assert-Equal $out.Rows[0].Status same
        Assert-Equal $out.Mode Plan
    }
    Test-Case 'Menu accepts Chinese punctuation, rejects bogus numbers and deduplicates' {
        $rows=@(1,2,3)
        $part=@(Select-TLRow $rows '1，3,1')
        Assert-Equal $part.Count 2
        Assert-Equal $part[1] 3
        Assert-Fails { Select-TLRow $rows '0' }
        Assert-Fails { Select-TLRow $rows '4' }
    }
    Test-Case 'Menu exercises preset, detail, subset, confirmation and undo' {
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        $script:TestAnswers=[Collections.Generic.Queue[string]]::new()
        foreach ($ans in '2','i','n','1,2','a','APPLY','8','1','a','APPLY','q') { $script:TestAnswers.Enqueue($ans) }
        function Read-TLAnswer { if ($script:TestAnswers.Count) { return $script:TestAnswers.Dequeue() }; return 'q' }
        Show-TLMenu $ctx 6>$null
        Assert-Equal $script:TestAnswers.Count 0
        Assert-Equal (Get-TLHistory $ctx).Total 2
        Assert-Equal (Get-TLHistory $ctx).Pending 0
        Assert-Equal (Get-Fingerprint $ctx) $old
    }
    Test-Case 'Interactive cancellation and a mistyped confirmation never apply' {
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        $script:TestAnswers=[Collections.Generic.Queue[string]]::new()
        foreach ($ans in '1','a','apply','3','','q') { $script:TestAnswers.Enqueue($ans) }
        function Read-TLAnswer { if ($script:TestAnswers.Count) { return $script:TestAnswers.Dequeue() }; return 'q' }
        Show-TLMenu $ctx 6>$null
        Assert-Equal $ctx.Receipts.Count 0
        Assert-Equal (Get-Fingerprint $ctx) $old
    }
    Test-Case 'A custom menu plan can contain a non-preset delay' {
        $ctx=Get-TLContext -Sample
        $script:TestAnswers=[Collections.Generic.Queue[string]]::new()
        foreach ($ans in '4','1,15','1','230ms','a','APPLY','q') { $script:TestAnswers.Enqueue($ans) }
        function Read-TLAnswer { if ($script:TestAnswers.Count) { return $script:TestAnswers.Dequeue() }; return 'q' }
        Show-TLMenu $ctx 6>$null
        Assert-Equal $ctx.Data['explorer.extensions'] show
        Assert-Equal $ctx.Data['taskbar.hover'] '230ms'
    }
    Test-Case 'Comparison numbers ignore hidden matches and keep protected rows in place' {
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        $file=New-TestFile '.tls' (@('[TweakLedger snapshot 1]','explorer.extensions=hide','explorer.home=pc',
            'taskbar.search=hide','taskbar.hover=1ms','look.menu=400ms') -join [Environment]::NewLine)
        $out=New-TrialName '.tlp'
        $script:TestAnswers=[Collections.Generic.Queue[string]]::new()
        foreach ($ans in $file,'n','2，3','s',$out) { $script:TestAnswers.Enqueue($ans) }
        function Read-TLAnswer { return $script:TestAnswers.Dequeue() }
        Show-TLComparison $ctx 6>$null
        $plan=Read-TLPortable $out
        Assert-Equal $plan.Count 1
        Assert-Equal $plan['taskbar.hover'] '150ms'
        Assert-Equal (Get-Fingerprint $ctx) $old
        Assert-Equal $script:TestAnswers.Count 0
    }
    Test-Case 'A single old value can be restored from the comparison and undone' {
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        $file=New-TestFile '.tls' (@('[TweakLedger snapshot 1]','explorer.home=pc','taskbar.hover=1ms','look.menu=400ms') -join [Environment]::NewLine)
        $script:TestAnswers=[Collections.Generic.Queue[string]]::new()
        foreach ($ans in $file,'n','2','r','a','APPLY') { $script:TestAnswers.Enqueue($ans) }
        function Read-TLAnswer { return $script:TestAnswers.Dequeue() }
        Show-TLComparison $ctx 6>$null
        Assert-Equal $ctx.Data['taskbar.hover'] '1ms'
        Assert-Equal $ctx.Data['explorer.home'] home
        Assert-Equal $ctx.Data['look.menu'] '20ms'
        Assert-Equal (Get-TLHistory $ctx).Total 1
        $null=Invoke-TLUndo $ctx (Get-TLUndoPlan $ctx 'latest' @())
        Assert-Equal (Get-Fingerprint $ctx) $old
    }
    Test-Case 'Comparison never turns a missing current value into a portable deletion' {
        $ctx=Get-TLContext -Sample
        $file=New-TestFile '.tls' (@('[TweakLedger snapshot 1]','explorer.compact=on') -join [Environment]::NewLine)
        $script:TestAnswers=[Collections.Generic.Queue[string]]::new()
        foreach ($ans in $file,'s') { $script:TestAnswers.Enqueue($ans) }
        function Read-TLAnswer { return $script:TestAnswers.Dequeue() }
        Show-TLComparison $ctx 6>$null
        Assert-Equal $script:TestAnswers.Count 0
        Assert-Equal $ctx.Receipts.Count 0
    }
    Test-Case 'Cancelling a comparison subset never falls back to all settings' {
        $ctx=Get-TLContext -Sample
        $old=Get-Fingerprint $ctx
        $file=New-TestFile '.tls' (@('[TweakLedger snapshot 1]','taskbar.hover=1ms','look.menu=400ms') -join [Environment]::NewLine)
        $script:TestAnswers=[Collections.Generic.Queue[string]]::new()
        foreach ($ans in $file,'n','') { $script:TestAnswers.Enqueue($ans) }
        function Read-TLAnswer { return $script:TestAnswers.Dequeue() }
        Show-TLComparison $ctx 6>$null
        Assert-Equal $script:TestAnswers.Count 0
        Assert-Equal (Get-Fingerprint $ctx) $old
        Assert-Equal $ctx.Receipts.Count 0
    }
    Test-Case 'PowerShell WhatIf takes precedence over Apply and all exports' {
        $path=New-TrialName '.tls'
        $profileFile=New-TrialName '.tlp'
        $snapshotReport=& $script:EntryPoint -Demo -Snapshot $path -WhatIf -Json | ConvertFrom-Json
        $applyReport=& $script:EntryPoint -Demo -Preset Work -Apply -WhatIf -Json | ConvertFrom-Json
        $exportReport=& $script:EntryPoint -Demo -Preset Lean -SaveProfile $profileFile -WhatIf -Json | ConvertFrom-Json
        Assert-Equal $snapshotReport.Exported 0
        Assert-Equal $applyReport.Mode Plan
        Assert-Equal $applyReport.Receipt $null
        Assert-Equal $exportReport.Exported 0
        Assert-True (![IO.File]::Exists($path))
        Assert-True (![IO.File]::Exists($profileFile))
    }
    Test-Case 'App invokes no external commands or downloaded code' {
        $parseErrors=$null
        $tokens=$null
        $ast=[Management.Automation.Language.Parser]::ParseFile($script:EntryPoint,[ref]$tokens,[ref]$parseErrors)
        Assert-Equal $parseErrors.Count 0
        $calls=$ast.FindAll({param($node) $node -is [Management.Automation.Language.CommandAst]},$true)
        foreach ($call in $calls) {
            $name=$call.GetCommandName()
            Assert-True ($name -and ($name -match '^[A-Za-z]+-TL[A-Za-z]+$' -or $name -in
                'Set-StrictMode','Where-Object','ForEach-Object','Sort-Object','ConvertTo-Json','ConvertFrom-Json',
                'Read-Host','Write-Host')) "Review external dependency $name"
        }
    }
}

$testParent=[IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$testLeaf='TweakLedger-'+[guid]::NewGuid().ToString('N')
$script:TestDir=[IO.Path]::GetFullPath([IO.Path]::Combine($testParent,$testLeaf))
if ([IO.Directory]::Exists($script:TestDir)) { throw 'Test path already exists.' }
[void][IO.Directory]::CreateDirectory($script:TestDir)
try {
    Write-Output "TweakLedger tests / PowerShell $($PSVersionTable.PSVersion)"
    Invoke-MemoryChecks
    Invoke-CommandChecks
    if (!$MemoryOnly -and [Environment]::OSVersion.Platform -eq 'Win32NT') { Invoke-HiveChecks }
    else { Write-Output 'SKIP  Isolated Windows hive tests' }
} finally {
    # The generated temp directory is unique. Never recurse through an input path.
    if ([IO.Path]::GetDirectoryName($script:TestDir) -ne $testParent.TrimEnd('\','/') -or
        [IO.Path]::GetFileName($script:TestDir) -cne $testLeaf -or $testLeaf -cnotmatch '^TweakLedger-[a-f0-9]{32}$') {
        throw 'Refusing to clean an unexpected test directory'
    }
    foreach ($dir in [IO.Directory]::GetDirectories($script:TestDir)) {
        if ([IO.Path]::GetFileName($dir) -cnotmatch '^[0-9a-f]{32}\.hiv\.history$' -or
            ([IO.File]::GetAttributes($dir) -band [IO.FileAttributes]::ReparsePoint)) { throw 'Unexpected directory' }
        foreach ($file in [IO.Directory]::GetFiles($dir)) { [IO.File]::Delete($file) }
        [IO.Directory]::Delete($dir)
    }
    foreach ($file in [IO.Directory]::GetFiles($script:TestDir)) { [IO.File]::Delete($file) }
    [IO.Directory]::Delete($script:TestDir)
}
Write-Output "$script:Passed passed, $script:Failed failed"
if ($script:Failed) { exit 1 }
# The rejected-restore test deliberately sets LASTEXITCODE to 1.
# Report the suite result to callers that inspect it after this script returns.
exit 0

#Requires -Version 5.1
# End-to-end time for a fresh PowerShell process, not an estimate of human time.
[CmdletBinding()]
param(
    [ValidateRange(3,101)][int]$Runs=9,
    [string]$Baseline,
    [switch]$AsJson
)
Set-StrictMode -Version 3.0
$ErrorActionPreference='Stop'
$base=Split-Path $PSScriptRoot -Parent
$file=[IO.Path]::Combine($base,'TweakLedger.ps1')
$engine = if ($PSVersionTable.PSEdition -eq 'Desktop') { 'powershell.exe' } elseif ($IsWindows) { 'pwsh.exe' } else { 'pwsh' }
$executable=[IO.Path]::Combine($PSHOME,$engine)
$arguments=@('-NoLogo','-NoProfile','-NonInteractive','-File',$file,'-Language','en','-Json')
if ($Baseline) { $arguments+=@('-Compare',$Baseline) }
else { $arguments+=@('-Demo','-Compare',[IO.Path]::Combine($base,'profiles','before.tls')) }
$times = @()
for ($i=0; $i -le $Runs; $i++) {
    $timer=[Diagnostics.Stopwatch]::StartNew()
    $text=& $executable @arguments
    $timer.Stop()
    if ($LASTEXITCODE -ne 0) { throw "Comparison failed on trial $i" }
    $report=ConvertFrom-Json -InputObject ($text -join [Environment]::NewLine)
    $count=@($report.Rows | Where-Object Status -eq change).Count
    if (!$Baseline -and ($report.Rows.Count -ne 13 -or $count -ne 1)) { throw 'Unexpected sample result' }
    if (!$i) { $reference=$text -join '' }
    else {
        if ($reference -cne ($text -join '')) { throw 'Settings changed during measurement' }
        $times+=[Math]::Round($timer.Elapsed.TotalMilliseconds,1)
    }
}
$sorted=@($times | Sort-Object)
$lo=[int][math]::Floor(($Runs-1)/2)
$hi=[int][math]::Ceiling(($Runs-1)/2)
$result = [ordered]@{
    PowerShell=$PSVersionTable.PSVersion.ToString(); Version=$report.Version
    Demo=$report.Demo; Rows=$report.Rows.Count; Differences=$count
    Warmups=1; Runs=$Runs; MedianMs=[Math]::Round(($sorted[$lo]+$sorted[$hi])/2,1)
    MinMs=$sorted[0]; MaxMs=$sorted[-1]; SamplesMs=$times
}
if ($AsJson) { $result | ConvertTo-Json -Depth 3 }
else { [pscustomobject]$result }

#Requires -Version 5.1
<#
.SYNOPSIS
    Check known setting mappings against a pinned upstream archive, without
    extracting, importing or executing any files in that archive.
#>
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Archive, [switch]$AsJson)

$ErrorActionPreference='Stop'
Set-StrictMode -Version 3.0
. ([IO.Path]::Combine((Split-Path $PSScriptRoot -Parent),'TweakLedger.ps1')) -Demo -Language en
Add-Type -AssemblyName System.IO.Compression.FileSystem
$commit='4e9da4c913cfa4e1f2bcbce96a9a28a05a58bb77'
$prefix="Win11Debloat-$commit/Regfiles/"
$expected=@{
    'Align_Taskbar_Left'='taskbar.align=left'
    'Combine_Taskbar_Always'='taskbar.group=always'
    'Combine_Taskbar_Never'='taskbar.group=never'
    'Combine_Taskbar_When_Full'='taskbar.group=full'
    'Disable_Transparency'='look.transparency=off'
    'Disable_Windows_Suggestions'='quiet.setup=off,quiet.start=off,quiet.sync=off,quiet.tips=off,quiet.welcome=off'
    'Enable_Dark_Mode'='look.apps=dark,look.system=dark'
    'Enable_End_Task'='taskbar.endtask=show'
    'Hide_Search_Taskbar'='taskbar.search=hide'
    'Hide_Taskview_Taskbar'='taskbar.view=hide'
    'Launch_File_Explorer_To_Downloads'='explorer.home=downloads'
    'Launch_File_Explorer_To_Home'='explorer.home=home'
    'Launch_File_Explorer_To_OneDrive'='explorer.home=locked'
    'Launch_File_Explorer_To_This_PC'='explorer.home=pc'
    'Show_Extensions_For_Known_File_Types'='explorer.extensions=show'
    'Show_Hidden_Folders'='explorer.hidden=show'
    'Show_Search_Box'='taskbar.search=box'
    'Show_Search_Icon'='taskbar.search=icon'
    'Show_Search_Icon_And_Label'='taskbar.search=label'
}
$summary=[ordered]@{
    Source='Raphire/Win11Debloat'; Commit=$commit; Files=0; WithSupportedValues=0
    Assignments=0; Supported=0; Protected=0; Other=0; DistinctSettings=0
}
$seen=@{}
$ids=@{}
$zip=[IO.Compression.ZipFile]::OpenRead((Resolve-TLFile $Archive '.zip'))
try {
    foreach ($file in $zip.Entries) {
        if ($file.FullName -cne ($prefix+$file.Name) -or !$file.Name.EndsWith('.reg')) { continue }
        $name=[IO.Path]::GetFileNameWithoutExtension($file.Name)
        if ($seen.ContainsKey($name) -or $file.Length -gt 1MB -or $seen.Count -ge 92) { throw 'Unexpected file set' }
        $seen[$name]=$true
        $reader=[IO.StreamReader]::new($file.Open(),$true)
        try { $parsed=ConvertFrom-TLRegText $reader.ReadToEnd() }
        finally { $reader.Dispose() }
        $summary.Files++
        foreach ($field in 'Assignments','Supported','Protected','Other') {
            $summary[$field]+=$parsed.Coverage.$field
        }
        if ($parsed.Coverage.Supported) { $summary.WithSupportedValues++ }
        $actual=@(foreach ($id in $parsed.Values.Keys) {
            if ($parsed.Values[$id] -ne 'locked') { $ids[$id]=$true }
            "$id=$($parsed.Values[$id])"
        })
        $mapped=($actual | Sort-Object) -join ','
        if ($mapped -cne [string]$expected[$name]) { throw "Unexpected mapping in $name / $mapped" }
    }
} finally { $zip.Dispose() }
$summary.DistinctSettings=$ids.Count
if ($summary.Files -ne 92 -or $summary.WithSupportedValues -ne 18 -or
    $summary.Assignments -ne 262 -or $summary.Supported -ne 23 -or
    $summary.Protected -ne 1 -or $summary.Other -ne 238 -or $summary.DistinctSettings -ne 16) {
    throw "Unexpected counts. Use the ZIP archive for $commit."
}
if ($AsJson) { $summary | ConvertTo-Json }
else { [pscustomobject]$summary }

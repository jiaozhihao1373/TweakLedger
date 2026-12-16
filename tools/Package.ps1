#Requires -Version 5.1
# Explicit manifests keep local snapshots, .git, test data and receipts out of releases.
[CmdletBinding()]
param([string]$Destination=(Join-Path (Split-Path $PSScriptRoot -Parent) 'dist'))

Set-StrictMode -Version 3.0
$ErrorActionPreference='Stop'
$root=Split-Path $PSScriptRoot -Parent
. (Join-Path $root 'TweakLedger.ps1') -Demo
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.IO.Compression

function Get-StreamDigest([IO.Stream]$Stream) {
    $hash = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($hash.ComputeHash($Stream)).Replace('-','').ToLowerInvariant() }
    finally { $hash.Dispose(); $Stream.Dispose() }
}

function Write-CheckedZip([string]$Target, [string[]]$Paths) {
    $digest=@{}
    $archive=[IO.Compression.ZipFile]::Open($Target,[IO.Compression.ZipArchiveMode]::Create)
    try {
        foreach ($relative in $Paths) {
            $file=[IO.Path]::Combine($root,$relative)
            $name="TweakLedger/$relative"
            if ($relative -eq 'docs/Quickstart.txt' -and $Target.EndsWith('-portable.zip')) { $name='TweakLedger/Quickstart.txt' }
            if ([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing link $relative" }
            $digest[$name]=Get-StreamDigest ([IO.File]::OpenRead($file))
            $entry=$archive.CreateEntry($name,[IO.Compression.CompressionLevel]::Optimal)
            $entry.LastWriteTime=[DateTimeOffset]::new(2000,1,1,0,0,0,[timespan]::Zero)
            $from=[IO.File]::OpenRead($file)
            $to=$entry.Open()
            try { $from.CopyTo($to) } finally { $to.Dispose(); $from.Dispose() }
        }
    } finally { $archive.Dispose() }

    $check=[IO.Compression.ZipFile]::OpenRead($Target)
    try {
        if ($check.Entries.Count -ne $Paths.Count) { throw 'Unexpected archive size' }
        foreach ($entry in $check.Entries) {
            if ((Get-StreamDigest $entry.Open()) -cne $digest[$entry.FullName]) { throw "Mismatched entry $($entry.FullName)" }
        }
    } finally { $check.Dispose() }
}

$portable=@(
    'TweakLedger.ps1','Start.cmd','Demo.cmd','LICENSE','docs/Quickstart.txt',
    'profiles/desk.tlp','profiles/before.tls'
)
$source=$portable+@(
    '.gitattributes','.gitignore','.github/ISSUE_TEMPLATE/bug.md',
    '.github/pull_request_template.md','.github/workflows/test.yml',
    'CHANGELOG.md','CONTRIBUTING.md','README.md','README.zh-CN.md',
    'docs/settings.md','docs/validation.md','tests/Run.ps1','tests/PrivateHive.ps1',
    'tests/Check-Win11Debloat.ps1','tests/Measure-Compare.ps1','tools/Package.ps1'
)
$folder=$ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
[void][IO.Directory]::CreateDirectory($folder)
$pack="TweakLedger-$script:TLVersion"
$small=[IO.Path]::Combine($folder,"$pack-portable.zip")
$full=[IO.Path]::Combine($folder,"$pack-source.zip")
$checks=[IO.Path]::Combine($folder,'SHA256SUMS.txt')
foreach ($path in $small,$full,$checks) {
    if ([IO.File]::Exists($path)) { throw "Use a fresh destination. File exists: $path" }
}
Write-CheckedZip $small $portable
Write-CheckedZip $full $source
$hashes=foreach ($path in $small,$full) {
    (Get-StreamDigest ([IO.File]::OpenRead($path))) + '  ' + [IO.Path]::GetFileName($path)
}
Write-TLTextFile $checks (($hashes -join [Environment]::NewLine)+[Environment]::NewLine)
$hashes

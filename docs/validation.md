# Reproduce the checks

The checks below answer three separate questions. Can TweakLedger undo its own edits? Does it recognize values in existing configuration files? How long does a comparison take? These are local tests, not evidence of third-party adoption.

## Reversibility

From the repository root on Windows, run the offline suite under each shell you have installed.

```powershell
powershell.exe -NoProfile -File .\tests\Run.ps1
pwsh.exe -NoProfile -File .\tests\Run.ps1
```

The suite uses synthetic data and a [process-private Windows application hive](https://learn.microsoft.com/en-us/windows/win32/api/winreg/nf-winreg-regloadappkeyw). It opens an empty test hive through a handle and invokes the same registry writer used by the live script. No test redirects a built-in registry root. The small C# interop fixture is only loaded by the tests. `-MemoryOnly` skips the native hive tests.

Coverage includes all 25 addresses and 57 listed choices, valid and invalid custom timings, an absent value, a wrong registry type, selective undo, a later manual edit, overlapping receipts, an interrupted write, a full disk simulation, stale previews, new-file-only exports, selecting specific differences for export or restore, menu confirmation and `-WhatIf`.

Version 0.2.0 also checks bilingual search, literal matching, per-setting history after undo and the search menu's confirmation flow. The full suite passed 56 tests in each shell on Windows 11 build 26300.

Earlier 0.1.0 measurements on 2026-12-16, Windows 11 build 26300, 64-bit shells

| Shell | Offline tests | End-to-end comparison median | Range |
| --- | ---: | ---: | ---: |
| Windows PowerShell 5.1.26100.10248 | 50 passed | 380.8 ms | 373.2–393.5 ms |
| PowerShell 7.6.9 | 50 passed | 369.8 ms | 364.3–382.6 ms |

The test hive verifies value types, data and deletion. It cannot test whether a particular Windows shell version, policy or installed customization tool honors each preference. The hosted CI workflow is included for future runs.

## Timing

```powershell
.\tests\Measure-Compare.ps1 -Runs 9 -AsJson
```

One warm-up run is excluded. Every measured trial launches a fresh copy of the current PowerShell edition with `-NoProfile` and runs `-Demo -Compare .\profiles\before.tls -Json`. The timer stops after process exit. The harness checks identical output across trials, 13 rows and exactly one change. Use `-Baseline .\your-backup.reg` for a read-only comparison to your live preferences. Expect timing to vary with hardware, system load and shell version. No estimate of human time saved is implied.

## Public registry files

The optional check uses the [Win11Debloat source ZIP at commit 4e9da4c](https://github.com/Raphire/Win11Debloat/archive/4e9da4c913cfa4e1f2bcbce96a9a28a05a58bb77.zip). Save that archive as `Win11Debloat.zip` in the working directory, then run the following command.

```powershell
.\tests\Check-Win11Debloat.ps1 -Archive .\Win11Debloat.zip -AsJson
```

The check reads only the 92 `.reg` files directly under [Regfiles at that revision](https://github.com/Raphire/Win11Debloat/tree/4e9da4c913cfa4e1f2bcbce96a9a28a05a58bb77/Regfiles). It skips subdirectories such as Sysprep and rollback variants. It never extracts the archive or imports any values. The expected setting IDs and choices are listed in the check, so an incorrect mapping fails even if the total count is unchanged.

| Measure | Observed in both shells |
| --- | ---: |
| Files with at least one supported assignment | 18 of 92 |
| Recognized assignments | 23 of 262 |
| Distinct supported preferences encountered | 16 |
| Protected assignment for a device-dependent Explorer target | 1 |
| Assignments outside the catalog | 238 |

For example, [Disable_Windows_Suggestions.reg](https://github.com/Raphire/Win11Debloat/blob/4e9da4c913cfa4e1f2bcbce96a9a28a05a58bb77/Regfiles/Disable_Windows_Suggestions.reg) contains 24 assignment lines. Five map to the `Quiet` preset. The remaining 19 are excluded. A protected launch target stays unchanged because the same stored value can select [a mobile device or a synced drive](https://www.elevenforum.com/t/change-folder-to-open-file-explorer-to-by-default-in-windows-11.675/).

This is a test of the supported subset. It does not reproduce a complete Win11Debloat run or imply endorsement by its maintainers.

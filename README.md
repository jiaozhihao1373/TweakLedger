# TweakLedger

Taskbar previews pop up too quickly. You have an old Windows 11 registry backup, but all you want from it is the hover delay.

TweakLedger reads the backup as text and compares it with your current settings. Pick `taskbar.hover` to restore just that value, or save the current delay in a small profile for another PC.

[Download the portable ZIP](https://github.com/jiaozhihao1373/TweakLedger/releases/latest) · [简体中文](README.zh-CN.md) · [25 supported preferences](docs/settings.md) · [How to verify it](docs/validation.md)

The script runs offline under your own Windows account. It needs no extra PowerShell modules or administrator privileges. Only the [25 listed preferences](docs/settings.md) are in scope.

## Try the one-change example

Open PowerShell in the extracted folder. This example uses synthetic data and leaves your Windows settings alone.

```powershell
.\TweakLedger.ps1 -Demo -Compare .\profiles\before.tls
```

```text
  1  taskbar.hover          Thumbnail hover delay   1ms → 150ms  [diff]

  13 items   /   1 different   /   12 same   /   0 skipped
```

To keep the longer delay, append `-SaveProfile .\hover.tlp` to the command above. The resulting file has two lines.

```ini
[TweakLedger profile 1]
taskbar.hover=150ms
```

Open the menu with `.\TweakLedger.ps1 -Menu` or `Start.cmd`. Add `-Demo` to the PowerShell command to practice applying and undoing changes in memory. Press **L** to switch languages.

To compare your own backup, press **7** and enter the path to a `.reg` or `.tls` file. Use **N** to pick specific differences, then **S** to save the current choices or **R** to preview restoring the old ones.

## Use it on your PC

Run in 64-bit Windows PowerShell 5.1 or PowerShell 7 on Windows 11 23H2 or newer. Use your regular account. Review the script before running it. If Windows blocks it, check your [execution policy](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_execution_policies). The launcher leaves policy unchanged.

```powershell
# Save the supported settings before changing your desktop
.\TweakLedger.ps1 -Snapshot .\before.tls

# Preview a preset or one preference
.\TweakLedger.ps1 -Preset Lean
.\TweakLedger.ps1 -Set 'explorer.extensions=show'

# Only run after reviewing the preview
.\TweakLedger.ps1 -Set 'explorer.extensions=show' -Apply
```

Only differences are written. A successful change prints a receipt ID. **Preview undo first** with `-Undo <id>`, then repeat with `-Apply`. Use `-Only taskbar.hover` to select an entry in a multi-setting receipt. `-History` lists the available IDs. `latest` selects the newest receipt with open entries, which may be an older operation if your last plan did nothing.

| Task | Arguments after `.\TweakLedger.ps1` |
| --- | --- |
| Inspect current values and choices | `-List` |
| See the registry path and explanation | `-List -Only taskbar.hover -Json` |
| Reduce tips and setup prompts | `-Preset Quiet` |
| Preview an Explorer and taskbar setup | `-Preset Work` |
| Reduce visual clutter and suggestions | `-Preset Lean` |
| Customize a profile | `-Plan .\profiles\desk.tlp -Set 'taskbar.hover=300ms'` |
| Preview two backups side by side | `-Compare .\before.tls -Against .\after.tls` |
| Turn **current differences** into a profile | `-Compare .\before.tls -SaveProfile .\keep.tlp` |
| Take **values from a Regedit export** | `-Plan .\old.reg -SaveProfile .\from-backup.tlp` |
| Preview restoring just one old value | `-Restore .\before.tls -Only explorer.home` |
| Copy explicit preferences to another PC | `-List -SaveProfile .\my-desk.tlp` |

Profile and snapshot exports create new files. Existing files are never overwritten. Use `-WhatIf` to suppress file and registry writes. `-Json` emits a single result object for automation.

## What undo protects

- The script records the original value **before each write** and verifies the result. If the value was absent (`unset`), undo removes only that value. An empty parent key may remain.
- A later manual edit is preserved if it differs from the recorded target. A newer open receipt for the same setting takes priority. When edits leave exactly the same value, their origin is indistinguishable.
- Receipts live in `%LOCALAPPDATA%\TweakLedger\history`. Keep them on the original account and PC. After an interrupted write, use `-History` and preview the receipt. An ordinary apply failure triggers a best-effort rollback. Windows registry writes are not a single atomic transaction.
- `.reg` input is filtered text. An absent line never implies deletion. Check the coverage count. `.tls` snapshots explicitly record absent values. `.tlp` profiles contain only recognized choices. See [format and limits](docs/settings.md#files).
- No app removals, policy overrides, service edits or forced Explorer restarts. Windows may ignore a value on a particular build or require a new sign-in. Read-back verifies stored values only.

## Check the project

Run `.\tests\Run.ps1` to exercise the menu, parser and rollback behavior, including writes to a private test hive. A separate [reproducible check](docs/validation.md#public-registry-files) reads 92 public Win11Debloat files as data. Of these, 18 contain at least one supported assignment.

[Contributing](CONTRIBUTING.md) · [MIT license](LICENSE)

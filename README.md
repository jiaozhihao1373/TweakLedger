# TweakLedger

Restore one Windows 11 setting from a registry backup. TweakLedger is a PowerShell script that reads a `.reg` file as text, compares it with your desktop and lets you pick which values to restore.

[Download the portable ZIP](https://github.com/jiaozhihao1373/TweakLedger/releases/latest) · [简体中文](README.zh-CN.md) · [25 supported settings](docs/settings.md)

Extract the file ending in `-portable.zip`. Open **Demo.cmd** to practice or **Start.cmd** to inspect your own PC. Press **L** to switch languages.

Use 64-bit Windows PowerShell 5.1 or PowerShell 7 on Windows 11 23H2 or later. The script runs offline under your regular account, without extra modules or administrator privileges. If Windows blocks the unsigned script, check your [execution policy](https://learn.microsoft.com/powershell/module/microsoft.powershell.core/about/about_execution_policies).

## Look up a registry value

Say you find `"ExtendedUIHoverTime"=dword:00000001` in an old backup. This controls how long you hover over a taskbar icon before its thumbnail appears. Press **F** in the menu and paste `ExtendedUIHoverTime`, or just type `hover`.

For a read-only lookup on your PC, open PowerShell in the script folder and run this command.

```powershell
.\TweakLedger.ps1 -Find ExtendedUIHoverTime -Language en
```

The first line shows the current value. Below it you'll find the registry path and up to three recent receipts for that setting. Add `-Json` for the full history. The receipts only cover changes made through TweakLedger.

## Restore just the hover delay

Try this comparison with sample data first. It leaves your desktop alone.

```powershell
.\TweakLedger.ps1 -Demo -Compare .\profiles\before.tls -Language en
```

```text
  1  taskbar.hover          Thumbnail hover delay   1ms → 150ms  [diff]

  13 items   /   1 different   /   12 same   /   0 skipped
```

The backup has 1 ms on the left. The simulated desktop has 150 ms on the right. To compare your own backup, open `Start.cmd`, choose **6** to save a snapshot, then choose **7**. Drag your `.reg` file into the window and press Enter.

- **To get 1 ms back**, press **N** to select that row and **R** to preview the restore. Press **A** and type `APPLY` to confirm.
- **To keep 150 ms for another PC**, press **N** to select the row and **S** to save a `.tlp` profile. Choose **5** on the other PC to load it.

<details>
<summary>PowerShell commands for both options</summary>

Replace `old.reg` with your filename. The first command previews the restore. Add `-Apply` after reviewing it. The second command writes a new file, so choose an unused name.

```powershell
.\TweakLedger.ps1 -Restore .\old.reg -Only taskbar.hover
.\TweakLedger.ps1 -Compare .\old.reg -Only taskbar.hover -SaveProfile .\hover.tlp
```

The second command needs an explicit current value that differs from the backup. For the sample above, the entire file would be two lines.

```ini
[TweakLedger profile 1]
taskbar.hover=150ms
```

</details>

## Undo a change

Choose **8** and select a receipt to preview undo. Press **N** to pick one setting out of a batch. If you've since edited a value by hand and it differs from what TweakLedger wrote, undo skips it.

### Undo two changes to the same setting

<details>
<summary>Follow along in the demo menu</summary>

Keep this demo menu open for the whole example. Its history disappears when you quit.

```powershell
.\TweakLedger.ps1 -Demo -Menu -Language en
```

The delay starts at 150 ms. Call the first receipt A and the second B. Press Enter after each input. The `A` key means “confirm” on any preview.

| Step | Type in order | What you should see |
| --- | --- | --- |
| Set the delay to 300 ms (receipt A) | `4` → `15` → `300ms` → `A` → `APPLY` | 300 ms |
| Set it back to 150 ms (receipt B) | `4` → `15` → `150ms` → `A` → `APPLY` | 150 ms |
| Preview undo for A | `8` → `2` | `150ms  [newer]`. Press Enter to go back |
| Undo B | `8` → `1` → `A` → `APPLY` | 300 ms |
| Preview A again | `8` → `2` | `300ms → 150ms  [change]`. The delay is still 300 ms |
| Undo A | `A` → `APPLY` | 150 ms. Press `Q` to quit |

After the second edit the delay looks like the original, but B is still open. Undoing B brings back the 300 ms that A wrote. Only then can you undo A.

History lists the newest receipt first. B stays in row 1 even after you undo it. Use the receipt ID to identify a change when more entries have shifted the row numbers.

</details>

## Command reference

<details>
<summary>Presets, backups and undo commands</summary>

Append these arguments to `.\TweakLedger.ps1`. Changes and undo requests show a preview until you add `-Apply`. Exports write a new file immediately and refuse to overwrite an existing one. Use `-WhatIf` to prevent both registry and file writes.

| Task | Arguments |
| --- | --- |
| List values and choices | `-List` |
| Look up the registry path for the hover delay | `-Find hover -Json` |
| Save a snapshot | `-Snapshot .\before.tls` |
| Compare two files | `-Compare .\before.tls -Against .\after.tls` |
| Save the **current values** that changed | `-Compare .\old.reg -SaveProfile .\keep.tlp` |
| Save the **old values** from the backup | `-Plan .\old.reg -SaveProfile .\previous.tlp` |
| Restore only the hover delay | `-Restore .\old.reg -Only taskbar.hover` |
| Find receipt IDs | `-History` |
| Undo one entry (replace `<ID>` with the receipt ID) | `-Undo <ID> -Only taskbar.hover` |
| Export your explicit preferences | `-List -SaveProfile .\my-desk.tlp` |
| Adjust the sample profile | `-Plan .\profiles\desk.tlp -Set 'taskbar.hover=300ms'` |
| Show file extensions | `-Set 'explorer.extensions=show'` |

Starting without a backup? Try `-Preset Work` for Explorer and taskbar settings or `-Preset Quiet` to cut down on Windows tips. `-Preset Lean` also hides taskbar badges and turns off transparency.

</details>

## Share a Markdown table in an issue

<details>
<summary>Turn JSON into a table without sharing file paths</summary>

Run this in the script folder and paste the output into the GitHub issue editor. It lists only changed settings and counts the rest.

```powershell
$files = @{ Compare = '.\profiles\before.tls' }
$result = .\TweakLedger.ps1 -Demo @files -Json | ConvertFrom-Json
if ($result.Mode -ne 'Compare') { throw 'Comparison failed' }

$changed = @($result.Rows | Where-Object Status -eq 'change')
$same = @($result.Rows | Where-Object Status -eq 'same').Count
$skipped = $result.Rows.Count - $same - $changed.Count
$columns = if ($files.ContainsKey('Against')) { 'First | Second' } else { 'Backup | Current' }

"| Setting | $columns |"
'| --- | --- | --- |'
foreach ($row in $changed) {
    "| $($row.Id) | $($row.Before) | $($row.After) |" -replace '(\d)ms\b', '$1 ms'
}
''
"$same unchanged, $skipped skipped"
```

| Setting | Backup | Current |
| --- | --- | --- |
| taskbar.hover | 1 ms | 150 ms |

12 unchanged, 0 skipped

To compare two files, replace the first line with the following. The headings become **First** for `-Compare` and **Second** for `-Against`. Neither path appears in the table.

```powershell
$files = @{
    Compare = '.\before.tls'
    Against = '.\after.tls'
}
```

To compare against your desktop, set only `Compare` and remove `-Demo`. Review the values before posting and keep your backup and receipts private. The skipped count covers rows in the comparison. Unrelated assignments in a `.reg` file fall outside that count.

</details>

## What undo can recover

TweakLedger handles [25 settings for the current user](docs/settings.md). It leaves apps, services and policies alone and never restarts Explorer. Some settings take effect after reopening an app or signing in again. Windows may ignore a stored value on some builds.

Before writing a value, the script records what was there. It reads the value back after writing. If the value was absent (`unset`), undo removes just that value. An empty parent key may remain. A missing line in a `.reg` file tells us nothing about the original value. A `.tls` snapshot records absence explicitly. Unknown (`locked`) and unreadable values stay untouched.

Two identical writes leave no way to tell who made the last one from the value alone.

Keep `%LOCALAPPDATA%\TweakLedger\history` on the original account and PC. The script tries to roll back a failed batch, but a power loss can leave it partly applied. Check `-History` and preview the receipt. `-Undo latest` selects the newest receipt with open entries. If your last command changed nothing, that can be an earlier batch.

## Tests

Run `.\tests\Run.ps1` for in-memory and private Windows registry tests. A separate [check of public registry files](docs/validation.md#public-registry-files) found at least one supported assignment in 18 of 92 Win11Debloat files.

[File formats](docs/settings.md#files) · [Test methods](docs/validation.md) · [Contributing](CONTRIBUTING.md) · [MIT license](LICENSE)

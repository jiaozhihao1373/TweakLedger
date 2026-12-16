# Setting reference · 设置清单

TweakLedger addresses only these values in `HKEY_CURRENT_USER`. The table identifies the stored value, not a guaranteed visual effect. [Microsoft's Windows 11 settings reference](https://learn.microsoft.com/en-us/windows/apps/develop/settings/settings-windows-11) documents several settings and their meanings. Other mappings use the linked community examples. Those registry implementations can change across Windows builds.

`CV` stands for `Software\Microsoft\Windows\CurrentVersion`. `Advanced` stands for `CV\Explorer\Advanced`. The value type is `REG_DWORD` except for `look.menu`, which stores decimal text as `REG_SZ`.

The choices below use the form `token (raw value)`. Both delays also accept a decimal number from 1 to 5000 followed by `ms`. This range is a TweakLedger input limit. Very short times can make menus and thumbnails appear unintentionally. The system can ignore hover overrides.

## File Explorer · 资源管理器

| ID | Setting and source | Key and value | Choices |
| --- | --- | --- | --- |
| `explorer.extensions` | [File extensions](https://www.elevenforum.com/t/show-or-hide-file-name-extensions-for-known-file-types-in-windows-11.898/) · 文件扩展名 | `Advanced\HideFileExt` | `show` (0), `hide` (1) |
| `explorer.hidden` | [Hidden items](https://www.elevenforum.com/t/show-hidden-files-folders-and-drives-in-windows-11.4962/) · 隐藏项目 | `Advanced\Hidden` | `show` (1), `hide` (2) |
| `explorer.home` | [Explorer landing page](https://www.elevenforum.com/t/change-folder-to-open-file-explorer-to-by-default-in-windows-11.675/) · 打开资源管理器时 | `Advanced\LaunchTo` | `pc` (1), `home` (2), `downloads` (3) |
| `explorer.fullpath` | [Full path in title bar](https://www.elevenforum.com/t/turn-on-or-off-display-full-path-in-title-bar-of-file-explorer-in-windows-11.3585/) · 标题栏完整路径 | `CV\Explorer\CabinetState\FullPath` | `show` (1), `hide` (0) |
| `explorer.compact` | [Compact view](https://www.elevenforum.com/t/turn-on-or-off-compact-view-in-file-explorer-in-windows-11.896/) · 紧凑视图 | `Advanced\UseCompactMode` | `on` (1), `off` (0) |
| `explorer.checks` | [Item check boxes](https://www.elevenforum.com/t/turn-on-or-off-use-check-boxes-to-select-items-in-windows-11.764/) · 项目复选框 | `Advanced\AutoCheckSelect` | `show` (1), `hide` (0) |
| `explorer.thumbnails` | [File thumbnails](https://www.elevenforum.com/t/enable-or-disable-thumbnail-previews-in-file-explorer-in-windows-11.2272/) · 文件缩略图 | `Advanced\IconsOnly` | `show` (0), `hide` (1) |

## Taskbar · 任务栏

| ID | Setting and source | Key and value | Choices |
| --- | --- | --- | --- |
| `taskbar.align` | [Taskbar alignment](https://www.elevenforum.com/t/change-taskbar-icon-alignment-in-windows-11.12/) · 任务栏对齐 | `Advanced\TaskbarAl` | `left` (0), `center` (1) |
| `taskbar.view` | [Task View button](https://www.elevenforum.com/t/add-or-remove-task-view-button-on-taskbar-in-windows-11.1037/) · 任务视图按钮 | `Advanced\ShowTaskViewButton` | `show` (1), `hide` (0) |
| `taskbar.badges` | [App badges](https://www.elevenforum.com/t/enable-or-disable-show-badges-on-taskbar-apps-in-windows-11.3659/) · 应用角标 | `Advanced\TaskbarBadges` | `show` (1), `hide` (0) |
| `taskbar.search` | [Taskbar search](https://www.elevenforum.com/t/add-or-remove-search-button-on-taskbar-in-windows-11.1197/) · 搜索入口 | `CV\Search\SearchboxTaskbarMode` | `hide` (0), `icon` (1), `box` (2), `label` (3) |
| `taskbar.group` | [Combine taskbar buttons](https://learn.microsoft.com/en-us/windows/apps/develop/settings/settings-windows-11) · 合并任务栏按钮 | `Advanced\TaskbarGlomLevel` | `always` (0), `full` (1), `never` (2) |
| `taskbar.seconds` | [Seconds in the clock](https://www.elevenforum.com/t/turn-on-or-off-show-seconds-in-system-tray-clock-in-windows-11.10591/) · 时钟显示秒数 | `Advanced\ShowSecondsInSystemClock` | `show` (1), `hide` (0) |
| `taskbar.endtask` | [End task menu item](https://www.elevenforum.com/t/enable-or-disable-end-task-in-taskbar-by-right-click-in-windows-11.14325/) · 右键菜单“结束任务” | `Advanced\TaskbarDeveloperSettings\TaskbarEndTask` | `show` (1), `hide` (0) |
| `taskbar.hover` | [Thumbnail hover delay](https://www.elevenforum.com/t/change-hover-time-to-show-taskbar-thumbnail-previews-in-windows-11.6366/) · 缩略图悬停等待 | `Advanced\ExtendedUIHoverTime` | `150ms` (150), `300ms` (300), `500ms` (500) |

## Suggestions · 系统提示

| ID | Setting and source | Key and value | Choices |
| --- | --- | --- | --- |
| `quiet.start` | [Start tips and recommendations](https://www.elevenforum.com/t/enable-or-disable-recommended-tips-shortcuts-new-apps-and-more-on-start-menu-in-windows-11.14346/) · 开始菜单提示和推荐 | `Advanced\Start_IrisRecommendations` | `on` (1), `off` (0) |
| `quiet.sync` | [Sync provider notices](https://www.elevenforum.com/t/enable-or-disable-sync-provider-notifications-in-file-explorer-in-windows-11.5200/) · 资源管理器同步提示 | `Advanced\ShowSyncProviderNotifications` | `on` (1), `off` (0) |
| `quiet.welcome` | [Windows welcome experience](https://www.elevenforum.com/t/enable-or-disable-windows-welcome-experience-in-windows-11.3657/) · 更新后的欢迎体验 | `CV\ContentDeliveryManager\SubscribedContent-310093Enabled` | `on` (1), `off` (0) |
| `quiet.tips` | [Windows usage tips](https://www.elevenforum.com/t/enable-or-disable-tips-and-suggestions-notifications-in-windows-11.5206/) · 使用 Windows 时的提示 | `CV\ContentDeliveryManager\SubscribedContent-338389Enabled` | `on` (1), `off` (0) |
| `quiet.setup` | [Finish setup suggestions](https://www.elevenforum.com/t/enable-or-disable-lets-finish-setting-up-your-device-in-windows-11.5205/) · 完成设备设置提醒 | `CV\UserProfileEngagement\ScoobeSystemSettingEnabled` | `on` (1), `off` (0) |

## Appearance and interaction · 外观与交互

| ID | Setting and source | Key and value | Choices |
| --- | --- | --- | --- |
| `look.transparency` | [Transparency effects](https://learn.microsoft.com/en-us/windows/apps/develop/settings/settings-common) · 透明效果 | `CV\Themes\Personalize\EnableTransparency` | `on` (1), `off` (0) |
| `look.system` | [Windows color mode](https://www.elevenforum.com/t/change-to-dark-or-light-color-mode-in-windows-11.555/) · Windows 配色 | `CV\Themes\Personalize\SystemUsesLightTheme` | `light` (1), `dark` (0) |
| `look.apps` | [App color mode](https://www.elevenforum.com/t/change-to-dark-or-light-color-mode-in-windows-11.555/) · 应用配色 | `CV\Themes\Personalize\AppsUseLightTheme` | `light` (1), `dark` (0) |
| `look.border` | [Accent on window borders](https://www.elevenforum.com/t/turn-on-or-off-show-accent-color-on-title-bars-and-windows-borders-in-windows-11.1149/) · 窗口强调色 | `Software\Microsoft\Windows\DWM\ColorPrevalence` | `on` (1), `off` (0) |
| `look.menu` | [Classic submenu delay](https://learn.microsoft.com/dotnet/api/System.Windows.Forms.SystemInformation.MenuShowDelay) · 传统子菜单展开等待 | `Control Panel\Desktop\MenuShowDelay` | `20ms` (20), `100ms` (100), `200ms` (200), `400ms` (400) |


## Lookup

Use `-Find hover` or press **F** in the menu. Each query matches a literal substring of the ID, registry value name or English or Chinese title, ignoring case. A blank command-line query is rejected. A miss returns an empty array in JSON. The menu numbers matches from 1, independently of the full inventory.

The console displays up to three recent receipts per match, newest first. With `-Find hover -Json`, each row includes its current value and a `History` array of matching entries. Each entry gives the receipt ID, original value, intended target and recorded state. Undo changes the state to `undone` and preserves the original direction of the edit. Treat `writing` and `undoing` as interrupted or in progress. Entries still marked `planned` are omitted. Other tools' changes have no receipt.

## Files

| File | Format and use |
| --- | --- |
| `.tlp` | A portable selection. Header `[TweakLedger profile 1]` followed by known `id=token` lines. Only explicit, supported values are exported. |
| `.tls` | A snapshot. Header `[TweakLedger snapshot 1]`. In addition to ordinary choices, records `unset`, `locked` or `unreadable`. It covers the catalog only. |
| `.reg` | A Registry Editor 5.00 text export. Only recognized `HKEY_CURRENT_USER` sections with literal names and supported DWORD or numeric string data are eligible. Never imported or executed. |
| `.json` | Internal per-account change receipts. They stay under `%LOCALAPPDATA%\TweakLedger\history` and are not portable profiles. Keep the original folder private. |

Profiles and snapshots accept blank lines and whole-line `#` comments after the header. Use lowercase IDs and choices. Repeated IDs, arbitrary paths, executable expressions and unknown choices fail validation. Prefer UTF-8. Regedit exports with a UTF-16 byte order mark are supported. The size limit is 64 KiB per profile or snapshot and 8 MiB per registry export. Exports require a new file in an existing directory.

- `-Plan input.reg -SaveProfile old.tlp` takes supported choices **from the file**. `-Set` can override individual choices in memory before the preview.
- `-Compare input.reg -SaveProfile current.tlp` takes explicit **current choices** for entries that differ from the baseline. `-Against` replaces the current side with a second file. Only IDs covered by the first file are compared. If a change only removed values, there is no portable choice to export.
- Regedit coverage counts recognizable value assignment lines, including default values. It excludes comments, section headers, key operations and continued payload lines. Unrelated assignments are out of scope. Unsupported data for a known setting is protected. An absent line in a partial export is never a deletion request. The parser is not a full registry file validator.
- `-Restore` previews returning to a snapshot or reg export. An explicit `unset` in a `.tls` can remove that one value. Unavailable source entries are skipped for a whole backup, and blocked if explicitly selected. An unrecognized **live** value blocks the target batch. Use `-Only` to narrow it.
- `-Undo` applies to changes recorded by this script. An old snapshot cannot prove which tool changed a value. Check restoration previews carefully. Use receipt-based undo to protect subsequent changes.
- `-Demo` uses sample preferences and receipts for the lifetime of the script. File operations that you explicitly request still access real files. Add `-WhatIf` to prevent writes. Use local folders if you want to avoid network shares or cloud sync.

## Receipts and return codes

Each nonempty batch acquires a writer lock, checks the preview again and saves a local receipt before writing. Each value transitions from `planned` through `writing` to `applied`. Undo records `undoing` and then `undone`. A receipt never supplies registry paths. The loader validates known IDs, allowed tokens and an account and computer fingerprint. Treat receipts as trusted local files. The fingerprint checks context and does not authenticate file contents.

- `change` is a proposed change. `same` is a no-op. `applied` and `undone` have been read back successfully.
- `blocked` indicates an unsupported or unreadable endpoint. `no-data` means an input lacks usable comparison or restoration data.
- `newer` and `conflict` protect a later change from undo. `restored` means the value already matched its original state. `closed` entries were never written or have already been undone.
- Exit `0` means the requested command completed, including ordinary previews with protected entries. Exit `1` reports a script failure. Exit `2` indicates a committed undo skipped newer or conflicting entries. Inspect `Rows` in `-Json` output for item-level status. PowerShell itself handles command-line binding and host errors.

A damaged or foreign receipt stops further writes. Preserve the folder before investigating. Undo cannot reverse unrelated edits, recover externally deleted files or roll back an entire Windows installation. No change to these preferences is a performance guarantee.

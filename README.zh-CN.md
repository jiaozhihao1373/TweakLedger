# 微调簿 · TweakLedger

从旧的 `.reg` 备份里挑一项 Windows 11 设置改回去，其他设置照旧。微调簿用 PowerShell 逐项比较备份和当前值，不会导入整份注册表。

[下载便携版](https://github.com/jiaozhihao1373/TweakLedger/releases/latest) · [English](README.md) · [支持的 25 项设置](docs/settings.md)

解压 `-portable.zip` 后，双击 **Demo.cmd** 试用，或打开 **Start.cmd** 查看自己的电脑。按 **L** 切换中英文。

脚本支持 Windows 11 23H2 及以上版本，使用 64 位 Windows PowerShell 5.1 或 PowerShell 7。普通账号就能离线运行，不用安装额外模块。脚本未签名，如果启动时被拦截，可以先看[微软的执行策略说明](https://learn.microsoft.com/zh-cn/powershell/module/microsoft.powershell.core/about/about_execution_policies)。

## 从注册表值名找到设置

比如，旧备份里有一行 `"ExtendedUIHoverTime"=dword:00000001`。它管的是鼠标停在任务栏图标上多久才弹出缩略图。想知道现在设了多少，在菜单按 **F**，输入 `ExtendedUIHoverTime`。搜 `悬停` 或 `hover` 也行。

也可以在脚本目录直接查，下面这条命令只读本机设置。

```powershell
.\TweakLedger.ps1 -Find ExtendedUIHoverTime -Language zh
```

结果会列出当前值、注册表路径和微调簿最近三条相关记录。想查更早的记录就加 `-Json`。历史里只记微调簿做过的操作，手动改过的值要看第一行。

## 只恢复悬停时间

先用示例数据看一眼差异。这条命令不会读取你的桌面设置。

```powershell
.\TweakLedger.ps1 -Demo -Compare .\profiles\before.tls -Language zh
```

```text
  1  taskbar.hover          缩略图悬停等待   1ms → 150ms  [变化]

  共 13 项   ·   差异 1   ·   一致 12   ·   跳过 0
```

左边是备份里的 1 ms，右边是演示桌面上的 150 ms。换成自己的备份时，打开 `Start.cmd`，选 **6** 保存快照，再选 **7**，拖入旧的 `.reg` 文件，按回车。

- **想改回 1 ms**，按 **N** 选中这一行，按 **R** 看还原预览。确认无误后按 **A**，输入大写 `APPLY`。
- **想把 150 ms 带到另一台电脑**，按 **N** 选中这一行，再按 **S** 保存为 `.tlp` 文件。在另一台电脑上选 **5** 载入。

<details>
<summary>换成命令行操作</summary>

把 `old.reg` 换成你的文件名。第一条只预览，确认后在末尾加 `-Apply` 才会还原。第二条会新建文件，请用没有占用的文件名。

```powershell
.\TweakLedger.ps1 -Restore .\old.reg -Only taskbar.hover
.\TweakLedger.ps1 -Compare .\old.reg -Only taskbar.hover -SaveProfile .\hover.tlp
```

只有当前值和备份不同、且当前值可导出时，第二条才会生成方案。示例里的方案只有两行。

```ini
[TweakLedger profile 1]
taskbar.hover=150ms
```

</details>

## 撤销一次修改

按 **8**，选中对应的记录看预览。一次改了好几项，可以按 **N** 只选其中一项。后来手动改过、当前值已经不同的设置会跳过。

### 同一项改了两次，先撤销哪次？

<details>
<summary>在演示菜单里试一遍</summary>

开一个演示菜单，下面几步都在这个窗口里做。退出后演示记录就没了。

```powershell
.\TweakLedger.ps1 -Demo -Menu -Language zh
```

初始值是 150 ms。把第一次修改记作 A，第二次记作 B。每个输入后按回车。表格里的 `A` 是确认键。

| 操作 | 依次输入 | 结果 |
| --- | --- | --- |
| 记录 A，把悬停时间改为 300 ms | `4` → `15` → `300ms` → `A` → `APPLY` | 300 ms |
| 记录 B，改回 150 ms | `4` → `15` → `150ms` → `A` → `APPLY` | 150 ms |
| 预览撤销 A | `8` → `2` | `150ms  [有更新记录]`。按回车返回 |
| 撤销 B | `8` → `1` → `A` → `APPLY` | 300 ms |
| 再次预览撤销 A | `8` → `2` | `300ms → 150ms  [待修改]`。此时仍是 300 ms |
| 确认撤销 A | `A` → `APPLY` | 150 ms。按 `Q` 退出 |

第二步之后，数值已经和最初一样了，但 B 还可以撤销。撤销 B 会回到它写入前的 300 ms，这时才能撤销 A。历史记录从新到旧排列，B 撤销后仍在第 1 行。实际使用时请认准记录 ID，行号会随新记录改变。

</details>

## 常用命令

<details>
<summary>查看预设、备份和撤销命令</summary>

下面每一行都接在 `.\TweakLedger.ps1` 后面。修改和撤销默认只预览，确认后再加 `-Apply`。导出文件会直接保存，请用新文件名。加 `-WhatIf` 可以同时阻止写文件和改注册表。

| 要做的事 | 参数 |
| --- | --- |
| 查看当前设置和可选值 | `-List -Language zh` |
| 查看悬停时间对应的注册表位置 | `-Find hover -Json` |
| 保存快照 | `-Snapshot .\before.tls` |
| 对比两份文件 | `-Compare .\before.tls -Against .\after.tls` |
| 保存有差异的**当前值** | `-Compare .\old.reg -SaveProfile .\keep.tlp` |
| 保存备份里的**旧值** | `-Plan .\old.reg -SaveProfile .\previous.tlp` |
| 只恢复悬停时间 | `-Restore .\old.reg -Only taskbar.hover` |
| 查看修改记录 | `-History` |
| 只撤销一项，用实际记录 ID 替换占位符 | `-Undo <ID> -Only taskbar.hover` |
| 导出本机已明确设置的偏好 | `-List -SaveProfile .\my-desk.tlp` |
| 载入示例方案并调整悬停时间 | `-Plan .\profiles\desk.tlp -Set 'taskbar.hover=300ms'` |
| 显示文件扩展名 | `-Set 'explorer.extensions=show'` |

没有旧备份也可以从预设开始。`-Preset Work` 调整资源管理器和任务栏，`-Preset Quiet` 减少 Windows 提示，`-Preset Lean` 还会收起角标、关闭透明效果。

</details>

## 把对比结果贴到 issue 里

<details>
<summary>从 JSON 生成表格，隐藏本地路径</summary>

在脚本目录运行下面这段 PowerShell，复制输出，直接粘贴到 GitHub 的编辑框。表格只列出有变化的设置，末尾统计其余项目。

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

对比两份文件时，把第一行换成下面这段。表头会变成 **First** 和 **Second**，分别对应 `-Compare` 和 `-Against`，不会显示文件路径。

```powershell
$files = @{
    Compare = '.\before.tls'
    Against = '.\after.tls'
}
```

要和本机对比，只填 `Compare` 并去掉 `-Demo`。发帖前看一遍表里的值，原始备份和历史文件留在本机即可。跳过数只统计对比结果里的项目，`.reg` 中超出清单的其他赋值不计入。

</details>

## 哪些改动能撤销

微调簿只处理[清单里的 25 项当前用户设置](docs/settings.md)。它不卸载软件，不改服务和系统策略，也不会重启资源管理器。部分设置要重新打开应用或注销后才能看到效果，有些 Windows 版本会忽略相应的值。

写入前脚本会记下原值，写完再读回来核对。如果原来没有这个值（`unset`），撤销时只删除新建的值，空的父键可能会保留。旧 `.reg` 里缺少某一行，只能说明这份文件没提供数据。`.tls` 快照能明确记录哪些值原本不存在。遇到无法识别（`locked`）或无法读取（`unreadable`）的值，脚本会保留原状。

两次写入的值完全相同时，单看数值无法判断是谁改的。

历史文件保存在 `%LOCALAPPDATA%\TweakLedger\history`，请留在原电脑和原账号下。批量写入失败时脚本会尝试回滚，中途断电则可能只完成一部分。用 `-History` 查记录，再预览撤销。`-Undo latest` 选的是最近一条仍有待撤销项的记录。如果上次运行没有改动，它可能指向更早的一次操作。

## 测试

`.\tests\Run.ps1` 在内存和独立的 Windows 测试注册表里运行。另一次[公开样本检查](docs/validation.md#public-registry-files)读取了 92 份 Win11Debloat 配置，其中 18 份至少有一项可提取。

[文件格式](docs/settings.md#files) · [验证方法](docs/validation.md) · [参与贡献](CONTRIBUTING.md) · [MIT 许可](LICENSE)

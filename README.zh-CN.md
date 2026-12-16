# TweakLedger 微调簿

鼠标移到任务栏图标上，窗口预览几乎立刻就弹出来了。手头有一份以前导出的注册表，能不能只恢复当时的悬停时间，保留现在的其他设置？

用微调簿打开旧的 `.reg` 文件，选中 `taskbar.hover` 就能预览这项改动。也可以把现在的值单独存下来，换电脑时再用。整个过程不用导入整份注册表。

[下载便携版](https://github.com/jiaozhihao1373/TweakLedger/releases/latest) · [English](README.md) · [25 项设置与文件格式](docs/settings.md) · [验证方法](docs/validation.md)

微调簿是一个离线运行的 PowerShell 脚本，只处理当前用户的桌面设置。用普通账号就能运行，不用装额外模块，退出后也没有进程留在后台。

## 第一次用

解压后在文件夹里打开 PowerShell，运行下面这条命令。双击 `Start.cmd` 会直接进入本机模式。两种模式都能按 **L** 切换语言。

```powershell
.\TweakLedger.ps1 -Demo -Menu -Language zh
```

在演示里按 **2** 预览工作桌面，按 **I** 看具体路径和说明，按 **N** 选择部分编号。按 **A** 后还需输入大写 `APPLY` 才会执行。按 **8** 查看记录并试着撤销。模拟设置随进程退出而消失，主动导出的文件会保留。

### 只找发生变化的设置

```powershell
.\TweakLedger.ps1 -Demo -Compare .\profiles\before.tls -Language zh
```

```text
  1  taskbar.hover          缩略图悬停等待   1ms → 150ms  [变化]

  共 13 项   ·   差异 1   ·   一致 12   ·   跳过 0
```

要对照自己的备份，在菜单按 **7**，拖入旧 `.reg` 或 `.tls` 文件。按 **N** 选择想保留的差异，再按 **S** 导出当前值，或按 **R** 预览恢复备份值。只读比较期间不会修改设置。

上面的演示使用合成数据。给演示命令加上 `-SaveProfile .\hover.tlp`，导出的文件只有两行。

```ini
[TweakLedger profile 1]
taskbar.hover=150ms
```

## 用在自己的电脑上

使用 Windows 11 23H2 及以上版本、64 位 Windows PowerShell 5.1 或 PowerShell 7。请用日常账号运行。先审阅代码。如果系统拦截了下载的脚本，请查看[微软执行策略说明](https://learn.microsoft.com/zh-cn/powershell/module/microsoft.powershell.core/about/about_execution_policies)，启动器不会降低执行策略。

```powershell
# 先保存当前设置。已有同名文件时请换一个名字。
.\TweakLedger.ps1 -Snapshot .\before.tls

# 预览，确认选项和影响
.\TweakLedger.ps1 -Preset Work -Language zh
.\TweakLedger.ps1 -Set 'explorer.extensions=show' -Language zh

# 确认后才加 -Apply
.\TweakLedger.ps1 -Set 'explorer.extensions=show' -Apply
```

只有值发生变化才会生成记录。先用 `-History` 找到要撤销的记录，再用 `-Undo 记录ID` 预览，确认后追加 `-Apply`。也可以加 `-Only taskbar.hover`，只撤销同一批里的一项。`-Undo latest` 指向最近仍有未结束项目的记录。若上次应用没有实际变更，它可能指向更早的一批。

| 想做的事 | 在 `.\TweakLedger.ps1` 后添加 |
| --- | --- |
| 查看当前值和可选值 | `-List -Language zh` |
| 查看某项路径和解释 | `-List -Only taskbar.hover -Language zh -Json` |
| 关闭欢迎提示、使用建议和设置提醒 | `-Preset Quiet` |
| 显示扩展名和完整路径，调整任务栏 | `-Preset Work` |
| 减少推荐，精简任务栏和透明效果 | `-Preset Lean` |
| 加载方案并修改一项 | `-Plan .\profiles\desk.tlp -Set 'taskbar.hover=300ms'` |
| 对比两份文件，不参考本机设置 | `-Compare .\before.tls -Against .\after.tls` |
| 保留相对旧备份发生变化的**当前值** | `-Compare .\old.reg -SaveProfile .\keep.tlp` |
| 提取旧备份中支持的**旧值** | `-Plan .\old.reg -SaveProfile .\previous.tlp` |
| 只预览还原旧备份中的一项 | `-Restore .\old.reg -Only explorer.home` |
| 把当前明确设置的偏好带到新电脑 | `-List -SaveProfile .\my-desk.tlp` |

`-WhatIf` 可阻止注册表写入和文件导出。`-Json` 输出结构化结果。方案不接受注册表路径、命令或任意代码。

## 还原边界

- **未写入和关闭不同。** `unset` 表示原值不存在。撤销时只移除新建的值，保留父键和旁边的其他值。`locked` 表示类型或取值未识别，`unreadable` 表示没有成功读取。
- **保留后续修改。** 当前值与上次写入目标不同，撤销会跳过它。若同一项有更新的未结束记录，先处理新记录。两次写入完全相同的值时，脚本不能区分来源。
- **写入前留记录，写入后回读。** 历史保存在 `%LOCALAPPDATA%\TweakLedger\history`，请留在原电脑、原账号。中断后用 `-History` 找记录，再预览撤销。批量写入失败时会尽力逐项回滚。断电、存储故障或其他程序同时修改时，仍需人工核实。
- **范围固定。** `.reg` 只按文本读取，缺少某一行不会被解释为删除。`.tls` 快照能记录“未写入”。`.tlp` 方案只保存可移植的明确值。脚本不卸载应用，不动服务、安全组件或更新策略，不重启资源管理器。
- **生效取决于系统。** 回读证明存储值已改变。部分界面需要重开应用或注销后登录，策略和系统版本也可能使某项无效。建议先用快照保护自己的偏好。

## 自己验证

运行 `.\tests\Run.ps1`。测试在内存和独立的 Windows 测试注册表中运行。另有一项[公开样本验证](docs/validation.md#public-registry-files)，读取 92 份 Win11Debloat 配置，其中 18 份含可提取的设置。

[参与贡献](CONTRIBUTING.md) · [MIT 许可](LICENSE)

# 开发与构建

[中文首页](../README.md) · [English](README.en.md) · [贡献指南](../CONTRIBUTING.md)

## 运行环境

| 工具 | 验证版本 | 用途 |
| --- | --- | --- |
| Windows x64 | Direct3D 12，单屏 150% 缩放 | 透明桌面窗口与原生辅助层 |
| Godot 标准版 | 4.8.stable.official.6b1d9928d | 编辑器、命令行导入和运行 |
| PowerShell | 7 | 运行、测试和导出脚本 |
| .NET Framework | 4.x，Framework64 下的 csc.exe | 编译四个独立的 C# 程序 |
| Blender | 5.3.1 | 可选，编辑角色和复核几何 |

以下命令在仓库根目录运行。示例路径请按本机位置调整。命令行步骤使用文件名带 `_console` 的可执行文件，实窗回放使用同目录图形版。

```powershell
$godot = 'C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe'
$editor = 'C:\Tools\Godot\Godot_v4.8-stable_win64.exe'
pwsh -NoProfile -File .\tools\run.ps1 -Godot $godot -Dev
```

首次启动先生成 `tools/*.exe` 并导入 GLB。退出桌宠后再重复编译。也可以单独运行 `pwsh -NoProfile -File .\tools\build_helpers.ps1`，随后在标准版 Godot 中导入 [project.godot](../godot/project.godot)，按 F5。

开发模式可用 F9 切换决策时间倍率，F10 查看活动诊断，Alt+D 对照发尾物理开关。普通配置与测试配置分别为 `desktop_1_1.cfg`、`desktop_p19_test.cfg`。两者位于 Godot 的 DeepSeekPet 用户数据目录。自动化脚本使用临时配置。

## 代码导航

[主场景](../godot/scenes/p19_desktop.tscn)只依赖运行模型与 [p19_desktop.gd](../godot/scripts/p19_desktop.gd)。文件名中的 P 编号保留开发顺序。类的实际继承顺序是 P19 → P18 → P16D → P17 → P16 → P15 → P14 → P13 → P12，再向前复用窗口、材质、骨架和动作。

| 入口 | 关注点 |
| --- | --- |
| [窗口基类](../godot/scripts/probe.gd)、[桌面交互](../godot/scripts/p10_desktop.gd) | 透明轮廓、鼠标手势、菜单和偏好 |
| [材质](../godot/scripts/p7_toon.gd)、[骨架](../godot/scripts/p8_rig.gd) | 材质分组、描边、表情及骨骼映射 |
| [自主行为](../godot/scripts/p13_brain.gd)、[窗口物理](../godot/scripts/p14_motion.gd) | 决策权重、冷却、速度、重力和边界 |
| [步态与坐姿](../godot/scripts/p15_pose.gd)、[活动](../godot/scripts/p16_activity.gd) | 动作相位、支撑脚、地面和游泳状态 |
| [窗沿状态](../godot/scripts/p16d_activity.gd)、[窗沿检测](../godot/scripts/p16d_windows.gd) | 顶边可见范围、跟随、缩窗和失去支撑 |
| [三维命中](../godot/scripts/p17_pick.gd)、[鲸鱼互动](../godot/scripts/p17_reactions.gd) | 前后遮挡、连击、局部关节和特效 |
| [动态关节](../godot/scripts/p18_dynamics.gd)、[最低点查询](../godot/scripts/p19_dynamics.gd) | 主姿态后的惯性摆动、低尾净空、关闭时停算 |
| [偏好迁移](../godot/scripts/p19_preferences.gd) | 旧版读取和当前版保存 |

## 本机辅助程序

- [P16Foreground](../tools/P16Foreground.cs) 查询前台窗口与显示器范围，返回全屏状态。
- [P16DWindows](../tools/P16DWindows.cs) 读取可见性、窗口位置和遮挡，支持窗沿附着及跟随。
- [P16Wake](../tools/P16Wake.cs) 在核对桌宠进程和目标窗口后，设置游泳气泡层的穿透样式。
- [P17Water](../tools/P17Water.cs) 绘制水滴与气泡。隐藏并持续空闲 24 秒后释放，下次需要时重新启动。

开发环境从 `tools/` 读取程序。发布包按 EXE 所在位置加载 `runtime/`。不要单独移动 EXE 或 PCK。

## 模型与贴图

[骨架工程](../blender/P15_rig.blend)用于导出，[动作工程](../blender/P15_actions.blend)便于编辑和查看动作。两份工程各有 37 根骨骼，253 个场景网格和五张内嵌贴图。[图集与布局](../blender/P6_maps/)另存一份。运行时额外的七个互动关节由 P17 安装。

```powershell
$blender = 'C:\Tools\Blender\blender.exe'
& $blender --background --factory-startup --disable-autoexec -noaudio .\blender\P15_rig.blend --python-exit-code 1 --python .\tools\export_model.py -- .\dist\model01
Get-FileHash .\dist\model01\P15_rig.glb, .\godot\assets\P15_rig.glb
```

导出到一个新目录，输入文件不会被保存。脚本在内存中选择 SoftLight 顶点色、切换 Albedo 并停用表情驱动，保留蒙皮与形态键。动作由 Godot 代码实时计算。修改角色后先比较外观和绑定，再更新 `godot/assets/P15_rig.glb`。原版在本机 Blender 5.3.1 重导出的 GLB 与仓库文件哈希相同。

## 自动化检查

每次换用新的 `-Run` 名称。逻辑与回放日志保存在 `evidence/P19/`，Git 忽略生成文件。回放会显示独立测试窗，请依次运行。

```powershell
pwsh -NoProfile -File .\tools\test_p19_logic.ps1 -Godot $godot -Run logic01
pwsh -NoProfile -File .\tools\test_p19_logic.ps1 -Godot $godot -Run geometry01 -Blender $blender
pwsh -NoProfile -File .\tools\test_p19_view.ps1 -Godot $editor -Run desktop01
pwsh -NoProfile -File .\tools\test_p19_view.ps1 -Godot $editor -Run perf01 -Perf
```

五套逻辑测试在同一套 1.1.0 场景上验证行为、移动、窗沿、鲸鱼互动和发尾物理。可选 Blender 检查会比较 210 组姿态。实窗回放依赖真实可见的支撑区域。初次验证使用 2560 × 1600 工作屏和 640 × 640 角色窗口，如果 `Fixture query` 中的可用跨度不足，请留出未遮挡的测试空间。多屏和混合 DPI 需要另行实机测试。

## 导出 Windows x64

准备与编辑器匹配的 `Godot_v4.8-stable_export_templates.tpz`。使用[构建脚本](../tools/build_p19.ps1)完整导出，以同时生成原生辅助程序、说明、授权文件与校验值。

```powershell
$templates = 'C:\Tools\Godot\Godot_v4.8-stable_export_templates.tpz'
pwsh -NoProfile -File .\tools\build_p19.ps1 -Godot $godot -TemplateArchive $templates -Run local01
$zip = '.\dist\local01\DeepSeekPet-1.1.0-Windows-x64.zip'
foreach ($suite in 'basic', 'migration', 'features', 'water') {
    pwsh -NoProfile -File .\tools\test_p19.ps1 -Package $zip -Run "local01_$suite" -Suite $suite
    if ($LASTEXITCODE) { throw "Desktop test failed ($suite)" }
}
```

脚本校验引擎和模板，在独立目录导入项目。运行依赖从主脚本递归收集，检查脚本和开发开关只保留在源码中。输出位于 `dist/local01/`。解压测试需要同时保留同名目录、ZIP 与 `.zip.sha256`。

发布前核对版本、运行文件和授权文件。GitHub 便携包基于已验收的 1.1.0 二进制，补入两份授权说明。本地重新导出时，编译时间和资源序列化可能造成包哈希差异。下载完整性请以对应发布包的校验值为准。

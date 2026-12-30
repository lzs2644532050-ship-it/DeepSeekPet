<div align="center">

# DeepSeekPet

**冬装小肥鱼 · Windows 3D 桌宠**

<img src="docs/images/drag46.png" width="29%" alt="戴鲸鱼帽的冬装小肥鱼"><img src="docs/images/walking.png" width="29%" alt="迈着小碎步行走"><img src="docs/images/nap.png" width="29%" alt="在窗沿上打盹">

Godot 4.8 · Direct3D 12 · Windows x64 · 本地离线运行

[开始使用](#开始使用) · [从源码运行](#从源码运行) · [开发与构建](docs/DEVELOPMENT.md) · [更新记录](CHANGELOG.md) · [English](docs/README.en.md)

</div>

点一下帽顶，小鲸鱼会喷水。把她送到窗口顶边，她可以散步、坐下、打盹，跟着窗口一起移动。摸摸头就能叫醒她。

DeepSeekPet 使用实时 3D 骨骼和三渲二材质。角色的精力、心情、好奇心、无聊度和困意会影响下一步活动。行为决策在本机完成，无需账号、联网或 API 密钥。

## 开始使用

1. 在本仓库的 **Releases** 中打开 **v1.1.0**，下载 `DeepSeekPet-1.1.0-Windows-x64.zip`。
2. 完整解压，保留同级的 `DeepSeekPet.pck` 和 `runtime/` 文件夹。双击 `DeepSeekPet.exe`。
3. 首次加载模型和图形缓存需要一些时间。右键点击角色，在「互动」「活动」「设置」三个页面调整偏好。

需要 Windows x64、支持 Direct3D 12 的显卡和 .NET Framework 4.x。便携版未签名。发布页提供同名 `.sha256` 文件，可在 PowerShell 中用 `Get-FileHash .\DeepSeekPet-1.1.0-Windows-x64.zip -Algorithm SHA256` 核对下载内容。

## 和小肥鱼互动

| 操作 | 效果 |
| --- | --- |
| 左键拖动后松开 | 自由悬浮时滑行减速。重力模式下会落到工作区底部 |
| 中键左右拖动、滚轮 | 水平旋转、缩放。发梢、毛球和鲸尾会随动作回摆 |
| 点击帽顶、侧鳍、挂件、毛球、露出的尾巴 | 喷水、摆鳍、冒泡或回头。连续点帽顶和尾巴还有额外反应 |
| 右键 → 活动 | 切换原地、任务栏、自由活动，调节活跃程度和活动范围 |
| 右键 → 设置 | 调整自动睡眠、拖动物理、发尾强度和鲸鱼互动 |
| 空格、F1–F8 | 切换两种尾姿和八种表情 |
| P、S、R、Esc | 暂停或继续、睡眠或唤醒、恢复默认并居中、关闭菜单或退出 |

**让她坐上窗沿**　先把一个普通窗口移到屏幕下半部，留出无遮挡的顶边和足够的头顶空间。右键 → 活动 → 屏幕与窗沿 → 窗沿坐下 → 出发。最小化或关闭支撑窗口后，角色会落回工作区底部。自主攀爬和自主上窗默认关闭。

<p align="center">
<img src="docs/images/home.png" width="31%" alt="表情和互动菜单">
<img src="docs/images/targets_menu.png" width="31%" alt="攀爬与窗沿点播">
<img src="docs/images/levels_menu.png" width="31%" alt="头发和尾巴强度">
</p>

更多快捷键见[使用说明](tools/p19/使用说明.txt)。实际桌面验证环境为单屏 2560 × 1600、150% 缩放。实体混合 DPI 多屏尚未完成验证。

## 从源码运行

使用 **Godot 4.8 stable Windows x64 标准版** 和 **PowerShell 7**。项目自带可运行的 GLB，无需安装 Blender。将示例中的路径换成本机 Godot 控制台程序的位置，在仓库根目录执行。

```powershell
$godot = 'C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe'
pwsh -NoProfile -File .\tools\run.ps1 -Godot $godot -Dev
```

脚本用系统 .NET Framework 编译四个 C# 辅助程序，导入模型并启动开发模式。去掉 `-Dev` 可使用普通模式。在编辑器中打开 [godot/project.godot](godot/project.godot) 后，F5 直接进入 1.1.0 场景。首次使用编辑器前请先执行 `pwsh -NoProfile -File .\tools\build_helpers.ps1`。

- [开发指南](docs/DEVELOPMENT.md)包含模块分工、自动化回归、Blender 导出和 Windows 打包步骤。
- [可编辑骨架](blender/P15_rig.blend)和[动作工程](blender/P15_actions.blend)均保留模型、绑定及贴图。
- [贡献指南](CONTRIBUTING.md)说明如何反馈问题、复现和提交修改。

## 本机数据

普通版保存到 `%APPDATA%\Godot\app_userdata\DeepSeekPet\desktop_1_1.cfg`。首次运行可以继承 1.0.0 与后续开发阶段的普通配置，旧文件保留。开发模式使用 `desktop_p19_test.cfg`。

窗沿功能会查询可见窗口的边界、层级、遮挡和最小化状态。程序无需读取其他应用的正文或截图。游泳气泡与喷水特效使用独立的鼠标穿透层。实现见 [Windows 辅助程序](docs/DEVELOPMENT.md#本机辅助程序)。

## 授权

- 项目代码与文档文字采用 [MIT](LICENSE)。
- 角色模型、贴图、Blender 工程、图标和项目截图采用 [CC BY 4.0](ASSETS.md)，署名 **DeepSeekPet contributors**。
- Godot 与第三方组件沿用各自许可，Windows 包含 `Godot-LICENSES.txt`。

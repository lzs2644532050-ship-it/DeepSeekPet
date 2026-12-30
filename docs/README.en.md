# DeepSeekPet

[简体中文](../README.md) · [Build and test](DEVELOPMENT.md) · [License](../LICENSE) · [Artwork](../ASSETS.md)

A tiny whale-themed 3D companion for Windows. Tap the spout to make a fountain, pick a window for a nap, or let the character explore your work area. DeepSeekPet runs offline with Godot 4.8 and Direct3D 12.

<p align="center">
<img src="images/drag46.png" width="31%" alt="Whale hood">
<img src="images/left.png" width="31%" alt="Climbing the side of the screen">
<img src="images/nap.png" width="31%" alt="Taking a nap">
</p>

## Play

1. In **Releases** select **v1.1.0** and download `DeepSeekPet-1.1.0-Windows-x64.zip`. This unsigned portable build requires Windows x64, Direct3D 12 and .NET Framework 4.x.
2. Extract the entire archive, including the `runtime` folder. Start `DeepSeekPet.exe`.
3. Right-click the character to open the Chinese menu. The tabs are 互动 (interactions), 活动 (activities) and 设置 (settings).

Drag with the left mouse button, rotate horizontally with the middle button, or scroll to resize. Press **P** to pause, **S** to sleep or wake, **Space** to switch tails, **F1–F8** for expressions and **Esc** to close a menu or quit. **R** restores defaults and recenters the character.

To try a window perch, leave the top of a regular window visible in the lower half of your screen. Choose 活动 → 屏幕与窗沿 → 窗沿坐下 → 出发. Moving the window carries the character with it. Minimizing the window makes the pet fall back to the work area. Automatic climbing and perching are opt-in.

The window helpers inspect geometry, visibility and occlusion. The app runs without a network connection or API key. Preferences are stored in `%APPDATA%\Godot\app_userdata\DeepSeekPet\desktop_1_1.cfg`.

## Run from source

Use PowerShell 7 and the standard Godot 4.8 stable x64 console executable. Set the path to your local editor. The script compiles the four Windows helpers using the .NET Framework compiler, imports the model and opens the pet with separate development preferences.

```powershell
$godot = 'C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe'
pwsh -NoProfile -File .\tools\run.ps1 -Godot $godot -Dev
pwsh -NoProfile -File .\tools\test_p19_logic.ps1 -Godot $godot -Run mytest
```

Close the pet before running tests. The runtime GLB is included. Editable scenes and textures are under [blender](../blender/). The initial desktop tests used one 2560 × 1600 display at 150% scaling. Physical mixed-DPI setups remain unverified.

Code and documentation are licensed under MIT. The character assets and screenshots use CC BY 4.0 with credit to **DeepSeekPet contributors**.

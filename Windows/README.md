# Windows · x64

使用 .NET 10 SDK，在本目录运行：

```powershell
dotnet run --project LogicTests.csproj
dotnet publish FlowIsland.csproj -c Release -o dist
Start-Process .\dist\FlowIsland.exe -ArgumentList '--verify proof' -Wait -PassThru
Get-Content .\proof\passed.txt
```

前两步可在 macOS 上交叉构建。最后两步要在 Windows 的可交互桌面运行。验证会创建独立测试目录、检查热键、渲染窗口与子页面，模拟新截图并确认清空不删除文件。不会修改系统电源模式。测试前请退出已运行的 Flow Island，避免热键冲突。

日常使用双击 dist 中的程序。右键点击胶囊可暂停截图暂存或退出。应用偏好保存在 %LOCALAPPDATA% 下的 FlowIsland 文件夹。

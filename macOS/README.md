# macOS · Apple Silicon

使用带 macOS 26 或更新 SDK 的命令行工具。在此目录运行 `bash build.sh`，然后 `open ".build/Flow Island.app"`。最低部署目标 macOS 14。旧系统尚未逐一实测。

完整转换版需要 Python 3.11、Git 和互联网。在此目录运行 `bash prepare-worker.sh`。它在 .build 下拉取固定的格式急救室版本，安装独立虚拟环境并打包本地转换进程。也可指定 `WORKER=/path/to/worker_bin bash build.sh`。单独运行 build.sh 不会下载组件，验证转换需使用完整版。

在已登录的桌面会话内，完成构建后分别运行：

```sh
cd .build
"Flow Island.app/Contents/MacOS/FlowIsland" --verify
"Flow Island.app/Contents/MacOS/FlowIsland" --verify --motion-check
```

第一项用独立剪贴板和临时图片检查功能，第二项通过屏幕同步回调测量动画中间状态与锚点，不代表实际送显帧率。测试时请避免快捷键冲突。自动收取新截图需要读取截图目录，拒绝授权不会阻塞其他功能。右键可关闭自动暂存。显示原生菜单可能需要辅助功能权限。

# SwiftMos

**SwiftMos · macOS**　[下载 Apple Silicon 版](https://github.com/zyf6mnjphy-sys/SwiftMos/releases/latest) · [检查更新与发布说明](MacUpdates.md) · [自动构建](https://github.com/zyf6mnjphy-sys/SwiftMos/actions/workflows/mac-release.yml)

SwiftMos 是 macOS 菜单栏工具，用于平滑鼠标滚轮、调整滚动方向，并为不同应用设置例外。可在菜单栏中调整步长、速度和惯性，也可以通过 ToolHub 管理。

默认按住 Shift 将纵向滚动转为横向，按住 Control 暂时关闭平滑。修饰键可在设置中更改。

## 构建和安装

需要 macOS 14 或更高版本和 Swift 6 工具链。在仓库根目录运行以下命令。

```bash
swift test
./build.sh
```

构建脚本会签名、安装并启动 `/Applications/SwiftMos.app`。首次启用时，请按提示在系统设置中授予辅助功能权限。

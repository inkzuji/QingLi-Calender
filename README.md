# 清历

清历是一款 macOS 14+ 农历应用，可在桌面窗口和菜单栏查看公历、农历、传统节日、二十四节气以及中国法定放假和调休补班信息。应用不读取系统日历。桌面窗口打开或最小化时显示 Dock 图标，关闭窗口后仅保留菜单栏图标。

<p align="center">
  <img src="screenshots/qingli-calendar.png" alt="清历 1.1.2 菜单栏月历截图" width="436">
</p>

清历 1.1.2 菜单栏月历实拍（浅色外观，2026 年 10 月）。

## 版本说明

当前源码版本为 **2.1.0**（构建号 **6**）。本次新增 Dock 和菜单栏动态日期图标，桌面窗口默认显示当月，菜单栏月历按实际周数调整高度，并改进节假日订阅和年度数据合并。

## 功能

- 桌面窗口每次打开默认显示当月并选中今天，支持切换年历和全年休班概览。最小化后点击 Dock 图标可恢复原浏览状态
- Dock 和菜单栏图标显示当天数字，跨天自动更新。Finder 保留静态应用图标
- 支持浅色与深色外观
- 查看农历、传统节日、二十四节气及法定休班安排
- 点击月份标题快速选择年月，支持 `1900-01-31` 至 `2100-12-31`
- 使用方向键移动日期，按 `⌘T` 回到今天
- 提供小号和大号桌面小组件
- 内置 2025、2026 年国务院放假与调休补班安排，支持手动检查当年及后续年份

## 下载与安装

[前往 GitHub Releases 下载最新版本](../../releases/latest)。

1. 解压下载的文件。
2. 将 `清历.app` 移到 `/Applications` 或当前用户的 `Applications` 目录。
3. 启动清历；需要小组件时，再从系统小组件面板添加“清历”。

请勿从临时解压目录运行应用。发布包如果尚未完成 Developer ID 签名和公证，macOS 可能提示无法验证开发者；请只从本仓库 Releases 获取构建，并保留系统安全检查。

## 从源码运行

### 环境要求

- macOS 14 或更高版本
- Xcode 26.3 或更高版本
- Swift 6
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) 用于生成完整的 Xcode 工程

### 首次构建

克隆仓库后，在项目根目录执行以下命令。已安装 XcodeGen 时可以跳过第一行。

```sh
brew install xcodegen
xcodegen generate --spec project.yml
open QingLi.xcodeproj
```

在 Xcode 中选择 `QingLi` scheme 运行。首次使用节假日共享更新功能前，需要在 Signing & Capabilities 中为 App 和 Widget 选择当前登录的开发团队。

### 维护工程

`project.yml` 是 Xcode 工程配置的唯一来源。`QingLi.xcodeproj` 由 XcodeGen 生成，Git 会忽略它。新增、移动或删除源文件，以及拉取工程配置变更后，重新执行 `xcodegen generate --spec project.yml`。需要保留的目标、资源、依赖和签名配置请写入 `project.yml`，直接在 Xcode 中修改的工程设置可能在重新生成时丢失。

工程默认使用 Bundle ID `com.qingli.app`、Widget Bundle ID `com.qingli.app.widget` 和 App Group `group.com.qingli.app`。如需更换标识，请同步更新 `project.yml`、两个 entitlements 文件和代码中的 App Group 常量，然后重新生成工程。

## 节假日数据与隐私

内置数据按年存放在 `Sources/QingLiCore/Resources/Holidays/`，目前包含 2025、2026 年国务院通知所列的放假日与调休补班日。普通周末无需录入。

新增年份时，在该目录添加 `YYYY.json`。沿用已有文件格式，确保 `coveredYears` 只包含文件名对应的年份，`notices` 包含该年公告，`records` 按日期列出当年安排。应用和小组件自动加载目录中的年度文件。

应用和小组件优先读取 App Group 中的 `holiday-dataset-v2.json`，必要时回退到旧版 `holiday-dataset.json`。用户确认导入的订阅按整年保留。新版内置公告会更新缓存里的旧版内置安排，并补齐缺失年份。某年文件损坏时，应用会记录错误并继续加载其他年份，已有的该年缓存仍可使用。测试会严格校验全部年度文件。读取时只在内存中合并，确认导入后才写入完整的 V2 数据。

在桌面窗口的“节假日订阅”中，可选择 [lanceliao 中国节假日日历](https://github.com/lanceliao/china-holiday-calender) 或填写自定义中国节假日 ICS 地址。应用在你点击“检查更新”后下载当前选择的订阅，展示当年及后续年份的新增、修改和移除。确认保存时，所选年份的完整安排与来源一并写入 App Group，应用随后请求系统刷新小组件。

切换订阅源只影响下一次检查。升级时会继续读取已有节假日数据，首次确认导入后才保存新版数据文件。第三方订阅仅供参考，请以官方发布的节假日安排为准。

## 技术与依赖

- SwiftUI、AppKit、WidgetKit
- Swift Package Manager
- [LunarCore-Swift 1.2.0](https://github.com/wbx1-Ltd/LunarCore-Swift) 提供农历与节气计算
- XcodeGen 管理工程定义

## 验证

直接运行 `swift test` 即可验证 SwiftPM 目标，无需生成 Xcode 工程。验证完整工程时执行以下命令。

```sh
xcodegen generate --spec project.yml
xcodebuild test -project QingLi.xcodeproj -scheme QingLi -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO
```

## GitHub Actions 发布

在 GitHub Actions 中手动运行「发布 Release」。工作流会检查并按需安装 XcodeGen，生成工程并运行单元测试。测试通过后，工作流构建 Release 应用、打包 ZIP，并按应用版本创建或更新 GitHub Release。

## 许可证

本项目采用 [MIT License](LICENSE)。

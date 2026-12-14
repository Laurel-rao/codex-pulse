# Codex Pulse

[English](README.en.md) · [下载 v0.1.0 源码包](https://codeload.github.com/Laurel-rao/codex-pulse/zip/refs/tags/v0.1.0) · [MIT](LICENSE)

在 macOS 的 Codex 桌面窗口底部查看当前会话的执行情况。状态条高 16 点，默认点击穿透，切换到其他应用时自动隐藏。

![轮次、工具调用、输出速度、累计 Token、缓存命中率与上下文占用](preview.png)

鼠标移到缓存命中率或最右侧的上下文百分比，查看对应的 Token 明细。移开后卡片自动收起。

<img src="hover-preview.png" width="444" alt="缓存命中和上下文占用详情">

## 安装

需要 macOS、Codex 桌面端和 Xcode 命令行工具（含 Git、Clang 和系统 Python 3）。缺少工具时先执行 `xcode-select --install` 并等待安装完成。

```bash
git clone --branch v0.1.0 --depth 1 https://github.com/Laurel-rao/codex-pulse.git && cd codex-pulse && bash install.sh
```

也可以从本页顶部下载源码压缩包，解压后在项目目录执行 `bash install.sh`。脚本在本机编译并临时签名，安装到 `~/Applications/Codex Pulse.app` 后启动，无需 sudo。以后从访达打开该应用即可。

## 使用

- 在桌面端打开一个本地会话，发送消息。状态条约每 1.5 秒刷新一次。
- 按住 **Option** 拖动状态条。菜单栏波形图标可以隐藏、恢复位置或退出。
- 需要自动对齐输入框时，可在系统设置的「隐私与安全性 → 辅助功能」中允许 Codex Pulse。未授权时默认按窗口居中。
- 输出速度包含工具等待时间。缓存命中率按累计缓存输入占累计输入的比例计算。上下文占用按最近一次请求的总 Token 与模型窗口容量估算。

## 可选的 Codex 插件

只看状态条可以跳过。需要支持 `codex plugin` 的 Codex CLI。在项目目录执行以下命令，保留该目录供本地插件市场使用，然后重新打开 Codex。

```bash
bash install.sh --plugin
```

插件提供 `show_execution_bar` 和 `execution_metrics`，分别用于打开状态条和读取会话统计。

## 数据和兼容性

这是独立的社区工具。采集器在本机读取 `~/Library/Logs/com.openai.codex`、`~/.codex/state_5.sqlite`（只读）和 `~/.codex/sessions` 下的 JSONL，不主动联网。调用 MCP 时，统计结果会返回给客户端。日志无法识别当前会话时可能显示最近活动的桌面会话，可在菜单栏确认来源。

Codex 版本更新可能改变日志和数据库结构。若一直显示「等待本地会话数据」，请检查是否存在本地会话记录。反馈问题时请勿公开原始日志、对话或凭据。

## 卸载

先从菜单栏退出 Codex Pulse，在项目目录运行 `bash uninstall.sh` 将应用移到废纸篓。启用过可选插件的用户还需运行 `bash uninstall.sh --plugin`，移除该插件及其专用的 `pulse-local` 市场。会话和位置偏好保留。

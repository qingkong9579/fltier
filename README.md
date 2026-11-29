# FlTier

EasyTier 的 Android 客户端，用 Flutter + [prism_ui](https://github.com/chen08209/prism_ui)
重建，界面参照 [FlClash](https://github.com/chen08209/FlClash) 的设计语言。

内核直接复用 EasyTier 官方的 `libeasytier_android_jni.so`，没有改动。
应用层负责 TUN 建立、配置生成与界面。

## 许可证

**GPL-3.0**。项目依赖的 prism_ui 与参照的 FlClash 都是 GPL-3.0，
因此本项目也必须是 GPL-3.0。完整文本见 [LICENSE](LICENSE)。

## 截图

<div align="center">

<table>
<tr>
<td><img src="screenshots/dashboard.png" width="230" /><br /><sub>仪表盘 · 连接状态与实时速率</sub></td>
<td><img src="screenshots/peers.png" width="230" /><br /><sub>对端 · 延迟与丢包</sub></td>
<td><img src="screenshots/settings.png" width="230" /><br /><sub>设置 · 主题与液态玻璃</sub></td>
</tr>
</table>

<img src="screenshots/notification.png" width="700" /><br />
<sub>连接状态通知 · 虚拟 IP 与实时速率</sub>

</div>

## 功能

| 模块 | 说明 |
|---|---|
| 网络连接 | 多配置管理、启停、虚拟 IP 显示、运行时长、实时流量与累计流量 |
| 对端 | 直连/中继分组、延迟分档、流量与丢包、展开看隧道地址 |
| 高级 | Magic DNS（区域/记录编辑）、端口转发、ACL、SOCKS5、VPN Portal |
| 系统 | 快捷设置磁贴（含冷启动）、VPN 前台服务 |
| 外观 | 主题模式、纯黑模式、液态玻璃（三档）、语言、可编辑仪表盘 |

## 构建

```bash
flutter pub get
flutter build apk --debug
```

需要 Flutter 3.50+ 与 Android SDK。内核 `.so` 已随仓库提供
（`android/app/src/main/jniLibs/`）。

## 结构

```
lib/
  core/     内核对接（MethodChannel、TOML 生成、状态轮询）
  model/    配置与运行时数据模型
  ui/       页面与组件
    views/  各功能页
    widgets/ 仪表盘卡片
android/
  app/src/main/kotlin/top/sfunction/tier/   原生侧：VPN 服务、磁贴、通道
  app/src/main/kotlin/com/easytier/jni/  JNI 绑定（包名不可改，见下）
```

## 两个必须知道的技术约束

**1. JNI 包名固定为 `com.easytier.jni`**

`.so` 导出的符号是 `Java_com_easytier_jni_EasyTierJNI_*`。把
`EasyTierJNI` 挪到别的包会得到 `UnsatisfiedLinkError: No implementation
found`。要改包名必须重编 `.so`。

**2. 液态玻璃需要 GPU**

AGSL 着色器在软件渲染环境下会以 `Invalid image dimensions` 崩溃，
且会污染设备渲染状态（之后连普通视图都崩，需重装应用）。
模拟器请确认 `hw.gpu.enabled = yes`；或构建时加
`--dart-define=DISABLE_LIQUID_GLASS=true` 关闭。

## 配置生成

`lib/core/toml_generator.dart` 把模型渲染成内核接受的 TOML。
枚举一律写**名字**而非序号（`"Lzo"` 而非 `3`），写错会被内核整份拒绝。

`tool/dump_toml_samples.dart` 会输出各样例配置，可用于验证改动：

```bash
dart run tool/dump_toml_samples.dart
```

## 致谢

- [EasyTier](https://github.com/EasyTier/EasyTier) —— 内核
- [FlClash](https://github.com/chen08209/FlClash) —— 界面参照
- [prism_ui](https://github.com/chen08209/prism_ui) —— 设计系统

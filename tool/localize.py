"""把界面里硬编码的中文字符串替换成 context.l10n.xxx。

只处理「整个字符串字面量就是一个键」的简单情况，例如：
    Text('保存')        ->  Text(context.l10n.save)
    title: '设置',       ->  title: context.l10n.settingsTitle,

带插值或拼接的（'${n} 个'）不在这里处理：它们要改成带参数的方法，
机械替换会产出语法错误的代码，必须逐处人工判断。

用法：
    python tool/localize.py --dry     # 只看会改什么
    python tool/localize.py           # 实际写入
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIB = os.path.join(ROOT, 'lib')

# 中文原文 -> l10n 键
MAP = {
    '取消': 'cancel',
    '保存': 'save',
    '完成': 'done',
    '删除': 'delete',
    '编辑': 'edit',
    '添加': 'add',
    '确定': 'confirm',
    '关闭': 'close',
    '默认': 'defaultLabel',
    '未设置': 'notSet',
    '未启用': 'notEnabled',
    '启用': 'enabled',
    '已关闭': 'disabled',
    '仪表盘': 'tabDashboard',
    '对端': 'tabPeers',
    '网络': 'tabNetworks',
    '设置': 'settingsTitle',
    '编辑仪表盘': 'dashboardEditing',
    '状态': 'cardStatus',
    '网络速度': 'cardSpeed',
    '本机节点': 'cardNode',
    '运行中': 'statusRunning',
    '已停止': 'statusStopped',
    '未连接': 'notConnected',
    '运行时长': 'uptime',
    '上传': 'upload',
    '下载': 'download',
    '处理中…': 'busy',
    '已连接': 'connected',
    '长按卡片拖动排序，点右上角移除': 'dragHint',
    '已隐藏': 'hiddenSection',
    '主机名': 'hostname',
    '公网地址': 'publicAddress',
    '核心版本': 'coreVersion',
    '监听地址': 'listenAddresses',
    '直连': 'direct',
    '中继': 'relay',
    '延迟': 'latency',
    '丢包': 'lossRate',
    '隧道': 'tunnelProto',
    '本地地址': 'localAddr',
    '远端地址': 'remoteAddr',
    '路由': 'routeLabel',
    '新建网络': 'newNetwork',
    '虚拟 IP': 'virtualIp',
    '自动分配': 'autoAssign',
    '启动': 'startNetwork',
    '停止': 'stopNetwork',
    '复制配置': 'copyConfig',
    '排序': 'sortNetworks',
    '拖动调整顺序': 'networkSortHint',
    '编辑网络': 'editorEditTitle',
    '地址': 'sectionAddress',
    '连接': 'sectionConnection',
    '高级': 'sectionAdvanced',
    '自动分配 IP': 'autoIp',
    '由网络内的 DHCP 分配': 'autoIpHint',
    '节点地址': 'peerUrls',
    'SOCKS5 端口': 'socks5Port',
    '端口转发': 'portForward',
    '代理网段': 'proxyCidrs',
    'UDP 前向纠错': 'udpFec',
    '弱网加速 · 实验性': 'udpFecHint',
    'Magic DNS': 'magicDns',
    '访问控制': 'accessControl',
    '压缩算法': 'compression',
    '域名后缀': 'domainSuffix',
    '区域': 'zones',
    '区域名': 'zoneName',
    '记录': 'records',
    '记录名': 'recordName',
    '类型': 'recordType',
    '值': 'recordValue',
    '添加区域': 'addZone',
    '添加记录': 'addRecord',
    '监听端口': 'listenPort',
    '目标地址': 'dstIp',
    '目标端口': 'dstPort',
    '协议': 'protocol',
    '添加规则': 'addRule',
    '规则链': 'chains',
    '未命中任何规则时执行默认动作': 'chainsHint',
    '添加规则链': 'addChain',
    '链名称': 'chainName',
    '方向': 'direction',
    '默认动作': 'defaultAction',
    '动作': 'action',
    '允许': 'allow',
    '拒绝': 'deny',
    '不处理': 'noop',
    '规则名称': 'ruleName',
    '端口': 'ports',
    '未命名规则': 'namelessRule',
    '未配置访问控制，所有流量放行': 'aclEmpty',
    '服务': 'vpnPortalService',
    '启用 VPN Portal': 'enableVpnPortal',
    '让 WireGuard 客户端接入本网络': 'vpnPortalHint',
    '客户端': 'clients',
    '虚拟 IP 需带前缀长，如 10.14.14.2/24': 'clientsHint',
    '添加客户端': 'addClient',
    '未添加客户端也能启动，对方需自行配置': 'clientsEmpty',
    '需要带前缀长，例如 10.14.14.2/24': 'ipNeedsPrefix',
    '配置服务器': 'configServer',
    '远程下发网络配置': 'configServerHint',
    '开机自动连接': 'autoConnect',
    '启动应用后自动恢复上次的网络': 'autoConnectHint',
    '外观': 'sectionAppearance',
    '主题模式': 'themeMode',
    '跟随系统': 'followSystem',
    '浅色': 'light',
    '深色': 'dark',
    '语言': 'language',
    '中文': 'chinese',
    '液态玻璃': 'liquidGlass',
    '纯黑模式': 'pureBlack',
    '深色主题使用纯黑底，适合 OLED 屏': 'pureBlackHint',
    '核心': 'sectionCore',
    '关于': 'aboutTitle',
    '版本与致谢': 'versionCredits',
    '核心 2.7.1 · GPL-3.0': 'versionCreditsHint',
    '不可用': 'glassUnavailable',
    '标准': 'glassStandard',
    '极致': 'glassUltra',
    'EasyTier 的 Flutter 客户端': 'appTagline',
    '检查更新': 'checkUpdate',
    '检查中…': 'checking',
    '信息': 'infoSection',
    '应用版本': 'appVersion',
    'EasyTier 核心': 'coreVersionLabel',
    '界面框架': 'uiFramework',
    '开源许可': 'license',
    '链接': 'linksSection',
    '源代码': 'sourceCode',
    '所有发布版本': 'allReleases',
    '问题反馈': 'feedback',
    '致谢': 'creditsSection',
    '复制链接': 'copyLink',
    '组网内核': 'roleCore',
    '界面参照': 'roleUiRef',
    '设计系统': 'roleDesignSystem',
    '本程序以 GPL-3.0 分发，不提供任何担保': 'gplNotice',
    '有新版本': 'updateAvailable',
    '已是最新版本': 'upToDate',
    '检查失败': 'updateFailed',
    '发布页': 'gotoDownload',
    '下载并安装': 'downloadAndInstall',
    '下载中…': 'downloading',
    '正在连接…': 'connecting',
    '已交给系统安装器，请按提示完成安装': 'installHandedOff',
    '链接已复制': 'linkCopied',
    '链接已复制，可粘贴到浏览器打开': 'linkCopiedHint',
}


def main():
    dry = '--dry' in sys.argv
    total = 0
    changed_files = []

    for dirpath, _, files in os.walk(LIB):
        for fn in files:
            if not fn.endswith('.dart'):
                continue
            path = os.path.join(dirpath, fn)
            if fn in ('l10n.dart', 'app_localizations.dart'):
                continue
            # 模型与存储层没有 BuildContext，文案应在 UI 层取
            if '/core/' in path.replace('\\', '/') or '/model/' in path.replace('\\', '/'):
                continue
            src = open(path, encoding='utf-8').read()
            orig = src

            for zh, key in MAP.items():
                # 只替换「引号内就是这个原文」的情形：
                # 前后必须是引号边界，避免命中插值串或子串
                src = src.replace(f"'{zh}'", f"context.l10n.{key}")

            if src != orig:
                n = sum(1 for a, b in zip(orig.split('\n'), src.split('\n')) if a != b)
                total += n
                changed_files.append((os.path.relpath(path, ROOT), n))
                if not dry:
                    open(path, 'w', encoding='utf-8', newline='').write(src)

    for f, n in sorted(changed_files, key=lambda x: -x[1]):
        print(f'{n:4}  {f}')
    print(f'\n共 {total} 行，{len(changed_files)} 个文件' + ('（dry run）' if dry else ''))


if __name__ == '__main__':
    main()

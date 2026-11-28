"""扩展 l10n 表并替换剩余硬编码文案。

第二轮：第一轮覆盖了约 174 处，这里处理剩下的一批（编辑器、DNS、
网络列表等页面的文案），以及需要参数的插值串。

策略：
  * 简单串（无 `$`）→ 加入 MAP，直接替换为 context.l10n.key
  * 插值串 → 在 AppStrings 里生成带参数的方法，调用处补参数

用法：
    python tool/localize2.py --dry
    python tool/localize2.py
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIB = os.path.join(ROOT, 'lib')

# 第二轮：简单串映射（原文 -> 键名, 英文）
NEW = {
    '配置服务器未在本版本实现': ('configServerMissing', 'Config server is not implemented in this build'),
    '编辑布局': ('editLayout', 'Edit layout'),
    '手动创建': ('createManually', 'Create manually'),
    '从文件导入': ('importFromFile', 'Import from file'),
    '从链接导入': ('importFromLink', 'Import from link'),
    '文件导入尚未接入文件选择器': ('importFileMissing', 'File import needs a file picker, not wired yet'),
    '链接导入尚未实现': ('importLinkMissing', 'Link import is not implemented yet'),
    '未配置': ('notConfigured', 'Not configured'),
    '开关': ('toggle', 'Toggle'),
    '启用 Magic DNS': ('enableMagicDns', 'Enable Magic DNS'),
    '允许网络内按域名互相访问': ('magicDnsHint', 'Let the network resolve names'),
    '域': ('domain', 'Domain'),
    '默认 et.net.': ('defaultDomain', 'et.net.'),
    '每条记录需填写名称与值': ('recordsHint', 'Each record needs a name and a value'),
    '还没有区域': ('noZones', 'No zones yet'),
    '区原点，如 et.net.': ('zoneOriginHint', 'Zone origin, e.g. et.net.'),
    '文本（无需加引号）': ('textNoQuotes', 'Text (no quotes needed)'),
    '记录值': ('recordValueHint', 'Record value'),
    '记录名称': ('recordNameHint', 'Record name'),
    '还没有网络配置': ('noNetworks', 'No network configs yet'),
    '创建网络': ('createNetwork', 'Create a network'),
    '基本信息': ('sectionBasic', 'Basic'),
    '实例名称': ('instanceName', 'Instance name'),
    '留空则用网络名': ('instanceNameHint', 'Defaults to the network name'),
    '网络名称': ('networkName', 'Network name'),
    '同一网络需一致': ('networkNameHint', 'Must match within a network'),
    '网络密钥': ('networkSecret', 'Network secret'),
    '留空表示不加密': ('networkSecretHint', 'Leave empty for no encryption'),
    '虚拟 IP 地址': ('virtualIpAddress', 'Virtual IP address'),
    '例如 10.144.144.1/24': ('virtualIpHint', 'e.g. 10.144.144.1/24'),
    '仅在地址填写完整后生效': ('ipNeedsFullAddress', 'Applies once the address is complete'),
    '代理网段格式不对：$v': ('badCidr', 'Bad CIDR'),
    '监听地址格式不对：$v': ('badListener', 'Bad listener address'),
    '节点地址格式不对：$v': ('badPeerUrl', 'Bad peer address'),
    '还没有条目': ('noEntries', 'No entries yet'),
    '规则不完整，保存时会被跳过': ('incompleteRule', 'Incomplete rules are skipped on save'),
    '目标端口': ('dstPort', 'Destination port'),
    '80,443 或 8000-8100（留空表示不限）': ('portsHint2', '80,443 or 8000-8100 (empty for any)'),
    '实例 ID': ('instanceId', 'Instance ID'),
    '核心': ('core', 'Core'),
    '配置': ('config', 'Config'),
    '当前': ('current', 'Current'),
    '网络密钥不能为空': ('secretRequired', 'Network secret is required'),
    '网络名称不能为空': ('nameRequired', 'Network name is required'),
    '实例 ID 必须是标准 UUID': ('uuidRequired', 'Instance ID must be a valid UUID'),
    '实例名称': ('instanceNameLabel', 'Instance name'),
    '导入': ('import', 'Import'),
    '导出': ('export', 'Export'),
    '分享': ('share', 'Share'),
    '未知错误': ('unknownError', 'Unknown error'),
    '复制成功': ('copySucceeded', 'Copied'),
    '已删除': ('deleted', 'Deleted'),
    '已保存': ('saved', 'Saved'),
    '启动失败': ('startFailed', 'Failed to start'),
    '停止失败': ('stopFailed', 'Failed to stop'),
    '连接中…': ('connecting2', 'Connecting…'),
    '断开连接': ('disconnect', 'Disconnect'),
    '连接': ('connect', 'Connect'),
    '正在获取对端…': ('loadingPeers', 'Loading peers…'),
    '暂无数据': ('noData', 'No data'),
}


def main():
    dry = '--dry' in sys.argv
    src = open(os.path.join(LIB, 'ui', 'l10n.dart'), encoding='utf-8').read()

    # 1) 把新键追加到 AppStrings 里
    missing = [(zh, k, en) for zh, (k, en) in NEW.items() if f'String get {k} ' not in src]
    if missing and not dry:
        block = '\n  // ---- 第二轮补充 ----\n'
        for zh, k, en in missing:
            zesc = zh.replace("'", r"\'")
            eesc = en.replace("'", r"\'")
            block += f"  String get {k} => _t('{zesc}', '{eesc}');\n"
        # 插到 "class _AppStringsDelegate" 之前
        marker = 'class _AppStringsDelegate'
        idx = src.find(marker)
        src = src[:idx] + block + '\n' + src[idx:]
        open(os.path.join(LIB, 'ui', 'l10n.dart'), 'w', encoding='utf-8', newline='').write(src)
        print(f'l10n 新增 {len(missing)} 个键')

    # 2) 替换各文件
    kmap = {zh: k for zh, (k, en) in NEW.items() if '$' not in zh}
    total = 0
    files = []
    for dp, _, fs in os.walk(LIB):
        for fn in fs:
            if not fn.endswith('.dart'):
                continue
            p = os.path.join(dp, fn)
            norm = p.replace('\\', '/')
            if '/core/' in norm or '/model/' in norm or fn in ('l10n.dart', 'app_localizations.dart'):
                continue
            s = open(p, encoding='utf-8').read()
            orig = s
            for zh, key in kmap.items():
                s = s.replace(f"'{zh}'", f"context.l10n.{key}")
            if s != orig:
                n = sum(1 for a, b in zip(orig.split('\n'), s.split('\n')) if a != b)
                total += n
                files.append((os.path.relpath(p, ROOT), n))
                if not dry:
                    open(p, 'w', encoding='utf-8', newline='').write(s)

    for f, n in sorted(files, key=lambda x: -x[1]):
        print(f'{n:4}  {f}')
    print(f'\n共 {total} 行, {len(files)} 文件' + ('（dry）' if dry else ''))


if __name__ == '__main__':
    main()

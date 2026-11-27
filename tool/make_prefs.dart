import 'dart:convert';

/// 生成一份指向真实网络的配置 XML，供 adb 直接写入（绕开输入法污染）。
///
/// 用法：dart run tool/make_prefs.dart > prefs.xml
void main() {
  final config = {
    "instanceId": "73845639-91a6-45b5-9d07-a9aecf20424a",
    "instanceName": "sfunction",
    "networkName": "sfunction",
    "networkSecret": "qingkong9579",
    "hostname": null,
    "devName": "",
    "dhcp": true,
    "virtualIpv4": "10.144.144.1/24",
    "peerUrls": ["tcp://et.sfunction.top:11010"],
    "listenerUrls": ["tcp://0.0.0.0:11010", "udp://0.0.0.0:11010"],
    "mappedListeners": <String>[],
    "proxyCidrs": <String>[],
    "exitNodes": <String>[],
    "enableManualRoutes": false,
    "routes": <String>[],
    "socks5Port": null,
    "mtu": null,
    "instanceRecvBpsLimit": null,
    "latencyFirst": false,
    "multiThread": true,
    "bindDevice": true,
    "disableIpv6": false,
    "disableP2p": false,
    "p2pOnly": false,
    "lazyP2p": false,
    "needP2p": false,
    "enableExitNode": false,
    "relayAllPeerRpc": false,
    "enableKcpProxy": false,
    "disableKcpInput": false,
    "enableQuicProxy": false,
    "disableQuicInput": false,
    "disableEncryption": false,
    "disableTcpHolePunching": false,
    "disableUdpHolePunching": false,
    "disableSymHolePunching": false,
    "disableUpnp": false,
    "enableUdpBroadcastRelay": false,
    "enableRelayNetworkWhitelist": false,
    "relayNetworkWhitelist": "*",
    "enableMagicDns": false,
    "enablePrivateMode": false,
    "enableVpnPortal": false,
    "vpnPortalListenPort": 22022,
    "vpnPortalClients": <Map<String, dynamic>>[],
    "encryptionAlgorithm": "aes-gcm",
    "dataCompressAlgo": "None",
    "enableUdpFec": false,
    "enableUdpFecKcp": false,
    "enableUdpFecQuic": false,
    "dnsDomain": "",
    "dnsZones": <Map<String, dynamic>>[],
  };

  final json = jsonEncode([config]);
  // XML 属性转义
  final escaped = json
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  print("<?xml version='1.0' encoding='utf-8' standalone='yes' ?>");
  print('<map>');
  print('    <string name="flutter.network_configs">$escaped</string>');
  print('</map>');
}

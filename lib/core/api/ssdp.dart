import 'dart:async';
import 'dart:convert';
import '../platform.dart';

class SsdpHit {
  final String location;
  final String address;
  const SsdpHit(this.location, this.address);
}

/// Asks the local network who answers to [st] and collects replies.
Future<List<SsdpHit>> ssdpSearch(String st,
    {Duration wait = const Duration(seconds: 3)}) async {
  final hits = <String, SsdpHit>{};
  RawDatagramSocket? socket;
  try {
    final sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    socket = sock;
    sock.broadcastEnabled = true;
    sock.listen((event) {
      if (event != RawSocketEvent.read) return;
      final d = sock.receive();
      if (d == null) return;
      final text = utf8.decode(d.data, allowMalformed: true);
      final loc = RegExp(r'^location:\s*(.+)$',
              multiLine: true, caseSensitive: false)
          .firstMatch(text)
          ?.group(1)
          ?.trim();
      if (loc != null) hits[loc] = SsdpHit(loc, d.address.address);
    });
    final data = utf8.encode('M-SEARCH * HTTP/1.1\r\n'
        'HOST: 239.255.255.250:1900\r\n'
        'MAN: "ssdp:discover"\r\n'
        'MX: 2\r\n'
        'ST: $st\r\n\r\n');
    for (var i = 0; i < 2; i++) {
      sock.send(data, InternetAddress('239.255.255.250'), 1900);
      if (Platform.isIOS) {
        // Apple blocks the shared address without a special permit, but
        // asking each neighbour is fine.
        for (final ip in await _neighbours()) {
          try {
            sock.send(data, InternetAddress(ip), 1900);
          } catch (_) {}
        }
      }
      await Future.delayed(const Duration(milliseconds: 200));
    }
    await Future.delayed(wait);
  } catch (_) {
  } finally {
    socket?.close();
  }
  return hits.values.toList();
}

/// The other addresses of the home network this device is in.
Future<List<String>> _neighbours() async {
  final out = <String>[];
  for (final card in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
    for (final a in card.addresses) {
      if (!isHomeAddress(a.address)) continue;
      final net = a.address.substring(0, a.address.lastIndexOf('.') + 1);
      for (var i = 1; i < 255; i++) {
        if ('$net$i' != a.address) out.add('$net$i');
      }
    }
  }
  return out.take(1016).toList();
}

bool isHomeAddress(String ip) =>
    RegExp(r'^(10|192\.168|172\.(1[6-9]|2\d|3[01]))\.').hasMatch(ip);

/// Which neighbours answer on [port]. Takes about two seconds.
Future<List<String>> hostsWithPort(int port, {List<String>? among}) async {
  final out = <String>[];
  final all = among ?? await _neighbours();
  for (var i = 0; i < all.length; i += 64) {
    await Future.wait(all.skip(i).take(64).map((ip) async {
      try {
        final s = await Socket.connect(ip, port,
            timeout: const Duration(milliseconds: 400));
        s.destroy();
        out.add(ip);
      } catch (_) {}
    }));
  }
  return out;
}

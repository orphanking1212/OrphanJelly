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
      await Future.delayed(const Duration(milliseconds: 200));
    }
    await Future.delayed(wait);
  } catch (_) {
  } finally {
    socket?.close();
  }
  return hits.values.toList();
}

import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/api/ssdp.dart';

void main() {
  test('finds who answers on a port', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final hits = await hostsWithPort(server.port, among: ['127.0.0.1']);
    expect(hits, ['127.0.0.1']);
    await server.close();
    expect(await hostsWithPort(server.port, among: ['127.0.0.1']), isEmpty);
  });
  test('only knocks on home addresses', () {
    for (final ip in ['10.0.0.5', '192.168.1.9', '172.16.0.1', '172.31.2.3']) {
      expect(isHomeAddress(ip), isTrue, reason: ip);
    }
    for (final ip in ['8.8.8.8', '172.32.0.1', '100.64.0.1', '169.254.1.1']) {
      expect(isHomeAddress(ip), isFalse, reason: ip);
    }
  });
}

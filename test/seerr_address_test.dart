import 'package:flutter_test/flutter_test.dart';
import 'package:orphanjelly/core/api/seerr_address.dart';

void main() {
  test('what people type leads to Seerr', () {
    const cases = {
      '192.168.1.10': 'http://192.168.1.10:5055',
      'nas': 'http://nas:5055',
      'nas:5055/': 'http://nas:5055',
      '[fd00::1]:5055': 'http://[fd00::1]:5055',
      'http://10.0.0.2:30055': 'http://10.0.0.2:30055',
      'seerr.example.com': 'https://seerr.example.com',
      'HTTPS://seerr.example.com/login?x=1': 'https://seerr.example.com',
      'https://example.com/seerr/discover/movies': 'https://example.com/seerr',
      'example.com/requests/': 'https://example.com/requests',
      'http://seerr:5055/setup': 'http://seerr:5055',
    };
    cases.forEach((typed, want) => expect(seerrAddresses(typed), contains(want), reason: typed));
    expect(seerrAddresses('example.com').first, 'https://example.com');
    expect(seerrAddresses('https://a.b:8443'), ['https://a.b:8443']);
    expect(seerrAddresses('https://a.b/x').every((a) => a.startsWith('https://')), true);
    expect(seerrAddresses('  '), isEmpty);
    expect(seerrAddresses('http://'), isEmpty);
  });
}

import 'package:dio/dio.dart';

/// Asks again when the network or the server hiccups, and lets the app look
/// for the server's other address when this one is gone, e.g. after leaving
/// the house. Only questions are repeated, never changes.
class RetryReads extends Interceptor {
  final Dio dio;
  RetryReads(this.dio);

  static const waits = [Duration(milliseconds: 400), Duration(milliseconds: 1200)];

  /// Set by the app: another address that answers right now, or null.
  static Future<String?> Function(String failed)? otherAddress;

  static bool _passing(DioException e) =>
      const {
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.sendTimeout,
      }.contains(e.type) ||
      const {502, 503, 504}.contains(e.response?.statusCode);

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final o = err.requestOptions;
    final tries = o.extra['tries'] as int? ?? 0;
    if (o.method != 'GET' || !_passing(err) || tries > waits.length) {
      return handler.next(err);
    }
    o.extra['tries'] = tries + 1;
    // The kids filter widens the limit again on every try.
    final limit = o.extra['limit'];
    if (limit != null) o.queryParameters['limit'] = limit;
    if (tries < waits.length) {
      await Future<void>.delayed(waits[tries]);
    } else {
      final other = await otherAddress?.call(o.baseUrl);
      if (other == null || other == o.baseUrl) return handler.next(err);
      o.baseUrl = other;
    }
    try {
      handler.resolve(await dio.fetch<dynamic>(o));
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}

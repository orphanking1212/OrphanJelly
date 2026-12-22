import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/account_api.dart';
import 'app_providers.dart';

final accountApiProvider = Provider<AccountApi>((ref) => AccountApi());

/// The signed-in user as the server knows them.
final currentUserProvider =
    FutureProvider.autoDispose<JellyfinUser?>((ref) async {
  final s = ref.watch(sessionProvider);
  if (s == null) return null;
  return ref.read(accountApiProvider).me(s);
}, retry: (_, __) => null);

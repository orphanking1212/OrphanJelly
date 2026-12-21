import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'system_requirements.dart';

/// Tracks whether the first-run setup has been completed.
abstract class StartupRepository {
  Future<bool> isOnboardingComplete();
  Future<void> markOnboardingComplete();
  Future<void> resetOnboarding();
}

class SharedPreferencesStartupRepository implements StartupRepository {
  static const onboardingCompleteKey = 'onboarding_complete_v1';

  @override
  Future<bool> isOnboardingComplete() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(onboardingCompleteKey);
    return value is bool && value;
  }

  @override
  Future<void> markOnboardingComplete() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(onboardingCompleteKey, true);
  }

  @override
  Future<void> resetOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(onboardingCompleteKey);
  }
}

final startupRepositoryProvider = Provider<StartupRepository>(
  (ref) => SharedPreferencesStartupRepository(),
);

final systemRequirementsProvider = FutureProvider<SystemReport>(
  (ref) => const SystemRequirementsService().inspect(),
);

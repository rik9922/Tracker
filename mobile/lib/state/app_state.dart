import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api/api_client.dart';
import '../data/api/goasplit_api.dart';
import '../data/models/models.dart';
import '../data/offline/offline_queue.dart';

final apiClientProvider = Provider<ApiClient>((ref) {
  final client = ApiClient();
  return client;
});

final apiProvider = Provider<GoaSplitApi>((ref) {
  return GoaSplitApi(ref.watch(apiClientProvider));
});

enum AuthStatus { loading, unauthenticated, authenticated }

class AuthState {
  const AuthState({
    this.status = AuthStatus.loading,
    this.user,
    this.token,
  });

  final AuthStatus status;
  final UserModel? user;
  final String? token;

  bool get isAuthenticated =>
      status == AuthStatus.authenticated && user != null && token != null;
}

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._client, this._api, this._ref) : super(const AuthState()) {
    _client.onUnauthorized = () => forceClear();
    _bootstrap();
  }

  final ApiClient _client;
  final GoaSplitApi _api;
  final Ref _ref;
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'goasplit.token';
  static const _userKey = 'goasplit.user';

  Future<void> _bootstrap() async {
    try {
      final token = await _storage.read(key: _tokenKey);
      if (token == null || token.isEmpty) {
        state = const AuthState(status: AuthStatus.unauthenticated);
        return;
      }
      _client.setToken(token);
      final cachedRaw = await _storage.read(key: _userKey);
      if (cachedRaw != null) {
        try {
          final user = UserModel.fromJson(asMap(jsonDecode(cachedRaw)));
          state = AuthState(
            status: AuthStatus.authenticated,
            user: user,
            token: token,
          );
          _ref.read(themeOverrideProvider.notifier).state =
              user.darkMode ? ThemeMode.dark : ThemeMode.light;
        } catch (_) {}
      }

      try {
        final fresh = await _api.me();
        await _persistSession(fresh, token);
      } on ApiException catch (e) {
        if (e.statusCode == 401) {
          await forceClear();
          return;
        }
        if (state.user == null) {
          state = const AuthState(status: AuthStatus.unauthenticated);
        }
      }
    } catch (_) {
      state = const AuthState(status: AuthStatus.unauthenticated);
    }
  }

  Future<void> _persistSession(UserModel user, String token) async {
    _client.setToken(token);
    await _storage.write(key: _tokenKey, value: token);
    await _storage.write(key: _userKey, value: jsonEncode(user.toJson()));
    _ref.read(themeOverrideProvider.notifier).state =
        user.darkMode ? ThemeMode.dark : ThemeMode.light;
    state = AuthState(
      status: AuthStatus.authenticated,
      user: user,
      token: token,
    );
  }

  Future<void> login(String email, String password) async {
    final session = await _api.login(email: email, password: password);
    await _persistSession(session.user, session.token);
    await _ref.read(tripsProvider.notifier).refresh();
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    String? phone,
    String? upiId,
  }) async {
    final session = await _api.register(
      name: name,
      email: email,
      password: password,
      passwordConfirmation: passwordConfirmation,
      phone: phone,
      upiId: upiId,
    );
    await _persistSession(session.user, session.token);
    await _ref.read(tripsProvider.notifier).refresh();
  }

  Future<void> setUser(UserModel user) async {
    final token = state.token;
    if (token == null) return;
    await _persistSession(user, token);
  }

  Future<void> refreshUser() async {
    if (!state.isAuthenticated) return;
    final fresh = await _api.me();
    await setUser(fresh);
  }

  Future<void> logout({bool allDevices = false}) async {
    try {
      if (allDevices) {
        await _api.logoutAll();
      } else {
        await _api.logout();
      }
    } catch (_) {}
    await forceClear();
  }

  Future<void> forceClear() async {
    _client.setToken(null);
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
    state = const AuthState(status: AuthStatus.unauthenticated);
    _ref.read(tripsProvider.notifier).clear();
  }
}

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier(
    ref.watch(apiClientProvider),
    ref.watch(apiProvider),
    ref,
  );
});

final themeOverrideProvider = StateProvider<ThemeMode?>((ref) => null);

class TripsState {
  const TripsState({
    this.isLoading = false,
    this.trips = const [],
    this.activeTripId,
    this.error,
  });

  final bool isLoading;
  final List<TripModel> trips;
  final int? activeTripId;
  final String? error;

  TripModel? get activeTrip {
    if (trips.isEmpty) return null;
    if (activeTripId != null) {
      for (final t in trips) {
        if (t.id == activeTripId) return t;
      }
    }
    for (final t in trips) {
      if (t.effectiveStatus == 'active') return t;
    }
    return trips.first;
  }
}

class TripsNotifier extends StateNotifier<TripsState> {
  TripsNotifier(this._api) : super(const TripsState());

  final GoaSplitApi _api;
  static const _activeTripKey = 'goasplit.active_trip_id';

  void clear() {
    state = const TripsState();
  }

  Future<void> refresh() async {
    state = TripsState(
      isLoading: state.trips.isEmpty,
      trips: state.trips,
      activeTripId: state.activeTripId,
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedId = state.activeTripId ?? prefs.getInt(_activeTripKey);
      final trips = await _api.listTrips();
      var chosen = savedId;
      if (chosen == null || !trips.any((t) => t.id == chosen)) {
        chosen = trips
                .where((t) => t.effectiveStatus == 'active')
                .firstOrNull
                ?.id ??
            trips.firstOrNull?.id;
      }
      if (chosen != null) {
        await prefs.setInt(_activeTripKey, chosen);
      }
      state = TripsState(
        isLoading: false,
        trips: trips,
        activeTripId: chosen,
      );
    } catch (e) {
      state = TripsState(
        isLoading: false,
        trips: state.trips,
        activeTripId: state.activeTripId,
        error: friendlyError(e),
      );
    }
  }

  Future<void> setActiveTrip(int tripId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_activeTripKey, tripId);
    state = TripsState(
      isLoading: false,
      trips: state.trips,
      activeTripId: tripId,
    );
  }
}

final tripsProvider = StateNotifierProvider<TripsNotifier, TripsState>((ref) {
  final notifier = TripsNotifier(ref.watch(apiProvider));
  if (ref.read(authProvider).isAuthenticated) {
    Future.microtask(notifier.refresh);
  }
  ref.listen<AuthState>(authProvider, (prev, next) {
    if (next.isAuthenticated && !(prev?.isAuthenticated ?? false)) {
      notifier.refresh();
    } else if (!next.isAuthenticated) {
      notifier.clear();
    }
  });
  return notifier;
});

/// Incrementing counter to signal lists/dashboards to reload after mutations.
final dataVersionProvider = StateProvider<int>((ref) => 0);

void bumpDataVersion(WidgetRef ref) {
  ref.read(dataVersionProvider.notifier).state++;
}

final offlineQueueProvider =
    StateNotifierProvider<OfflineQueueNotifier, OfflineQueueState>((ref) {
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  return OfflineQueueNotifier(ref.watch(apiProvider), userId);
});

final pendingDeepLinkTokenProvider = StateProvider<String?>((ref) => null);

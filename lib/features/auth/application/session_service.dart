import 'dart:async';

import 'package:cryptography/cryptography.dart';
import 'package:om_cryfio/features/auth/application/login_flow.dart';
import 'package:om_cryfio/features/auth/data/datasources/auth_api.dart';
import 'package:om_cryfio/features/auth/data/services/device_key_store.dart';
import 'package:om_cryfio/features/auth/data/services/token_storage.dart';

enum SessionPhase {
  uninitialized,
  restoring,
  signedOut,
  signingIn,
  authenticated,
  refreshing,
  signingOut,
  reauthenticationRequired,
  temporarilyUnavailable,
  logoutIncomplete,
}

enum SessionIssue {
  loginFailed,
  refreshRejected,
  refreshUncertain,
  refreshUnavailable,
  remoteLogoutUnconfirmed,
  localLogoutIncomplete,
}

final class SessionState {
  const SessionState({required this.phase, this.issue, this.logoutResult});

  final SessionPhase phase;
  final SessionIssue? issue;
  final LogoutResult? logoutResult;
}

final class LogoutResult {
  const LogoutResult({
    required this.remoteAttempted,
    required this.remoteRevoked,
    required this.localTokenDeleted,
    required this.markerRecorded,
    required this.markerCleared,
  });

  /// Whether the app called the backend logout endpoint.
  final bool remoteAttempted;

  /// Whether the backend confirmed session revocation.
  final bool remoteRevoked;

  /// Whether secure storage confirmed deletion of the refresh token.
  final bool localTokenDeleted;

  /// Whether the app recorded a pending marker before local cleanup.
  final bool markerRecorded;

  /// Whether secure storage confirmed removal of the marker.
  final bool markerCleared;
}

final class RefreshRejectedException implements Exception {
  const RefreshRejectedException();

  @override
  String toString() => 'Refresh token was rejected. Please log in again.';
}

final class RefreshBlockedException implements Exception {
  const RefreshBlockedException();

  @override
  String toString() => 'Refresh is blocked. Please log in again.';
}

final class SessionChangedException implements Exception {
  const SessionChangedException();

  @override
  String toString() => 'The session changed while the request was running.';
}

final class NetworkUnavailableException implements Exception {
  const NetworkUnavailableException();

  @override
  String toString() => 'No network connection. Please retry when online.';
}

final class SessionSnapshot {
  const SessionSnapshot({
    required this.sessionVersion,
    required this.tokenVersion,
    required this.accessToken,
  });

  final int sessionVersion;
  final int tokenVersion;
  final String accessToken;
}

final class SessionService {
  SessionService(
    this._loginFlow,
    this._tokenStorage,
    this._authApi, {
    Future<bool> Function()? isNetworkAvailable,
    this._deviceBinding,
  }) : _isNetworkAvailable = isNetworkAvailable ?? _assumeNetworkAvailable;

  final LoginFlow _loginFlow;
  final RefreshTokenStore _tokenStorage;
  final AuthApi _authApi;
  final Future<bool> Function() _isNetworkAvailable;

  static Future<bool> _assumeNetworkAvailable() async => true;
  final DeviceBinding? _deviceBinding;

  String? _accessToken;
  bool _refreshBlocked = false;
  SecretKey? _loginBackupKey;

  int _sessionVersion = 0;
  int _tokenVersion = 0;

  Future<void>? _refreshInFlight;

  // Serializes login, refresh, and logout in this service instance.
  Future<void> _operationTail = Future<void>.value();
  final _stateChanges = StreamController<SessionState>.broadcast(sync: true);
  SessionState _state = const SessionState(phase: SessionPhase.uninitialized);

  String? get accessToken => _accessToken;

  SessionState get state => _state;

  Stream<SessionState> watchState() {
    return Stream<SessionState>.multi((controller) {
      final subscription = _stateChanges.stream.listen(
        controller.add,
        onDone: controller.close,
      );
      controller.onCancel = subscription.cancel;
      controller.add(_state);
    }, isBroadcast: true);
  }

  void _publish(
    SessionPhase phase, {
    SessionIssue? issue,
    LogoutResult? logoutResult,
  }) {
    _state = SessionState(
      phase: phase,
      issue: issue,
      logoutResult: logoutResult,
    );
    if (!_stateChanges.isClosed) {
      _stateChanges.add(_state);
    }
  }

  void _publishRefreshFailure(Object error) {
    if (error is AuthApiException &&
        error.isMaintenance &&
        !_refreshBlocked &&
        _accessToken != null) {
      // Still signed in: maintenance has its own screen.
      _publish(SessionPhase.authenticated);
    } else if (error is RefreshRejectedException) {
      _publish(
        SessionPhase.reauthenticationRequired,
        issue: SessionIssue.refreshRejected,
      );
    } else if (_refreshBlocked || error is RefreshBlockedException) {
      _publish(
        SessionPhase.reauthenticationRequired,
        issue: SessionIssue.refreshUncertain,
      );
    } else {
      _publish(
        SessionPhase.temporarilyUnavailable,
        issue: SessionIssue.refreshUnavailable,
      );
    }
  }

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _operationTail.then((_) => operation());

    _operationTail = result.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return result;
  }

  Future<void> login({
    required String email,
    required String password,
    required String deviceName,
  }) async {
    return _serialize(() async {
      _publish(SessionPhase.signingIn);
      late final LoginTokens tokens;
      try {
        tokens = await _loginFlow.login(
          email: email,
          password: password,
          deviceName: deviceName,
        );
        if (tokens.accessToken.isEmpty || tokens.refreshToken.isEmpty) {
          throw StateError('The backend returned an empty token.');
        }
      } catch (_) {
        _publish(
          accessToken == null
              ? SessionPhase.signedOut
              : SessionPhase.authenticated,
          issue: SessionIssue.loginFailed,
        );
        rethrow;
      }

      try {
        final binding = _deviceBinding;
        if (binding != null) {
          final deviceKey = tokens.deviceKey;
          if (deviceKey == null) {
            throw StateError('The login returned no device key.');
          }
          // Saved first: a refresh token without its device key is useless.
          await binding.store.saveDeviceKey(deviceKey);
        }
        await _tokenStorage.saveRefreshToken(tokens.refreshToken);
        await _tokenStorage.clearRefreshPending();
      } catch (_) {
        _accessToken = null;
        _refreshBlocked = true;
        _sessionVersion++;
        _publish(
          SessionPhase.reauthenticationRequired,
          issue: SessionIssue.refreshUncertain,
        );
        rethrow;
      }
      _refreshBlocked = false;
      _sessionVersion++;
      _tokenVersion++;
      _accessToken = tokens.accessToken;
      _loginBackupKey = tokens.backupKey;
      _publish(SessionPhase.authenticated);
    });
  }

  Future<void> refreshSession() async {
    final existing = _refreshInFlight;
    if (existing != null) {
      return existing;
    }
    final requested = captureSession();

    final operation = _serialize(() async {
      final current = captureSession();
      if (requested != null) {
        if (current == null ||
            current.sessionVersion != requested.sessionVersion) {
          throw const SessionChangedException();
        }
        if (current.tokenVersion != requested.tokenVersion) {
          return;
        }
      } else if (current != null) {
        return;
      }
      await _refreshWithState();
    });
    _refreshInFlight = operation;
    try {
      await operation;
    } finally {
      if (identical(_refreshInFlight, operation)) {
        _refreshInFlight = null;
      }
    }
  }

  Future<void> _refreshWithState() async {
    _publish(SessionPhase.refreshing);
    try {
      await _performRefresh();
      _publish(SessionPhase.authenticated);
    } catch (error) {
      _publishRefreshFailure(error);
      rethrow;
    }
  }

  Future<void> _performRefresh() async {
    if (_refreshBlocked) {
      throw const RefreshBlockedException();
    }
    if (await _tokenStorage.isRefreshPending()) {
      _accessToken = null;
      _refreshBlocked = true;
      throw const RefreshBlockedException();
    }

    final refreshToken = await _tokenStorage.readRefreshToken();

    if (refreshToken == null || refreshToken.isEmpty) {
      throw StateError('No stored refresh token. Please log in.');
    }
    bool networkAvailable;
    try {
      networkAvailable = await _isNetworkAvailable();
    } catch (_) {
      _accessToken = null;
      throw const NetworkUnavailableException();
    }
    if (!networkAvailable) {
      _accessToken = null;
      throw const NetworkUnavailableException();
    }
    final deviceRefreshProof = await _signRefreshProof(refreshToken);
    try {
      await _tokenStorage.markRefreshPending();
    } catch (_) {
      _accessToken = null;
      _refreshBlocked = true;
      rethrow;
    }

    try {
      final tokens = await _authApi.refreshTokens(
        refreshToken: refreshToken,
        deviceRefreshProof: deviceRefreshProof,
      );
      if (tokens.accessToken.isEmpty || tokens.refreshToken.isEmpty) {
        throw StateError('The backend returned an empty token.');
      }
      await _tokenStorage.saveRefreshToken(tokens.refreshToken);
      await _tokenStorage.clearRefreshPending();
      if (accessToken == null) {
        _sessionVersion++;
      }
      _tokenVersion++;
      _accessToken = tokens.accessToken;
    } on AuthApiException catch (error) {
      if (error.isMaintenance) {
        // The token was not used: keep it, and allow the next refresh.
        try {
          await _tokenStorage.clearRefreshPending();
        } catch (_) {
          _accessToken = null;
          _refreshBlocked = true;
          rethrow;
        }
        rethrow;
      }
      _accessToken = null;
      _refreshBlocked = true;
      if (error.statusCode == 401) {
        throw const RefreshRejectedException();
      }

      rethrow;
    } catch (_) {
      _accessToken = null;
      _refreshBlocked = true;
      rethrow;
    }
  }

  Future<bool> restoreSession() {
    return _serialize(() async {
      if (_accessToken != null && _accessToken!.isNotEmpty) {
        _publish(SessionPhase.authenticated);
        return true;
      }
      _publish(SessionPhase.restoring);

      try {
        final refreshToken = await _tokenStorage.readRefreshToken();
        if (refreshToken == null || refreshToken.isEmpty) {
          _publish(SessionPhase.signedOut);
          return false;
        }
        await _performRefresh();
        _publish(SessionPhase.authenticated);
        return true;
      } catch (error) {
        _publishRefreshFailure(error);
        rethrow;
      }
    });
  }

  Future<LogoutResult> logout({required Future<void> Function() revokeRemote}) {
    return _serialize(() async {
      _publish(SessionPhase.signingOut);
      _sessionVersion++;
      _loginBackupKey = null;
      if (_accessToken == null && !_refreshBlocked) {
        try {
          final refreshToken = await _tokenStorage.readRefreshToken();
          if (refreshToken != null && refreshToken.isNotEmpty) {
            await _performRefresh();
          }
        } catch (_) {
          // Backend revocation may be impossible. Continue local cleanup.
        }
      }
      _refreshBlocked = true;
      var markerRecorded = false;
      var remoteAttempted = false;
      var remoteRevoked = false;
      var localTokenDeleted = false;
      var markerCleared = false;
      try {
        await _tokenStorage.markRefreshPending();
        markerRecorded = true;
      } catch (_) {}
      try {
        if (_accessToken != null && _accessToken!.isNotEmpty) {
          remoteAttempted = true;
          await revokeRemote();
          remoteRevoked = true;
        }
      } catch (_) {
        // Continue to local cleanup if the backend call fails.
      }
      _accessToken = null;
      try {
        await _tokenStorage.deleteRefreshToken();
        localTokenDeleted = true;
      } catch (_) {
        // The result below tells the caller that deletion failed.
      }
      try {
        await _deviceBinding?.store.deleteDeviceKey();
      } catch (_) {
        // Without its refresh token the device key can no longer be used.
      }
      if (localTokenDeleted) {
        try {
          await _tokenStorage.clearRefreshPending();
          markerCleared = true;
        } catch (_) {
          // Report incomplete local cleanup.
        }
      }
      final result = LogoutResult(
        remoteAttempted: remoteAttempted,
        remoteRevoked: remoteRevoked,
        localTokenDeleted: localTokenDeleted,
        markerRecorded: markerRecorded,
        markerCleared: markerCleared,
      );
      if (!localTokenDeleted || !markerCleared) {
        _publish(
          SessionPhase.logoutIncomplete,
          issue: SessionIssue.localLogoutIncomplete,
          logoutResult: result,
        );
      } else if (!remoteRevoked) {
        _publish(
          SessionPhase.signedOut,
          issue: SessionIssue.remoteLogoutUnconfirmed,
          logoutResult: result,
        );
      } else {
        _publish(SessionPhase.signedOut, logoutResult: result);
      }
      return result;
    });
  }

  Future<String?> _signRefreshProof(String refreshToken) async {
    final binding = _deviceBinding;
    if (binding == null) {
      return null;
    }
    final deviceKey = await binding.store.readDeviceKey();

    if (deviceKey == null) {
      _accessToken = null;
      _refreshBlocked = true;
      throw const RefreshRejectedException();
    }
    return binding.proofs.refreshProof(
      deviceKey: deviceKey,
      refreshUrl: binding.refreshUrl,
      refreshToken: refreshToken,
    );
  }

  /// The backup key from the last login, until [forgetLoginBackupKey] drops
  /// it or the user signs out. Null after an app restart, when the identity
  /// comes from storage.
  SecretKey? get loginBackupKey => _loginBackupKey;

  /// Drops [key] once the identity it opens is unlocked and saved. It is kept
  /// until then, so an unlock that fails (no network, maintenance) can be
  /// tried again. A newer login's key is left alone.
  void forgetLoginBackupKey(SecretKey key) {
    if (identical(_loginBackupKey, key)) _loginBackupKey = null;
  }

  /// Captures the current session and access token.
  SessionSnapshot? captureSession() {
    final token = _accessToken;

    if (token == null || token.isEmpty) {
      return null;
    }

    return SessionSnapshot(
      sessionVersion: _sessionVersion,
      tokenVersion: _tokenVersion,
      accessToken: token,
    );
  }

  /// Checks whether a snapshot still belongs to the current session.
  bool isCurrentSession(SessionSnapshot snapshot) {
    return _accessToken != null &&
        _accessToken!.isNotEmpty &&
        snapshot.sessionVersion == _sessionVersion;
  }

  /// Refreshes after a 401 only if the rejected token is still current.
  /// If another request already refreshed it, returns the newer snapshot.
  Future<SessionSnapshot> refreshAfterUnauthorized(SessionSnapshot rejected) {
    return _serialize(() async {
      var current = captureSession();
      if (current == null ||
          current.sessionVersion != rejected.sessionVersion) {
        throw const SessionChangedException();
      }
      if (current.tokenVersion == rejected.tokenVersion) {
        await _refreshWithState();
        current = captureSession();
        if (current == null ||
            current.sessionVersion != rejected.sessionVersion) {
          throw const SessionChangedException();
        }
      }
      return current;
    });
  }

  void dispose() {
    _stateChanges.close();
  }
}

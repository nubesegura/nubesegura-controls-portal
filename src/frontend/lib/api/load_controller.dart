import 'package:flutter/foundation.dart';

import '../session/session.dart';
import 'api_client.dart';

sealed class LoadState<T> {
  const LoadState();
}

final class Loading<T> extends LoadState<T> {
  const Loading();
}

final class Loaded<T> extends LoadState<T> {
  const Loaded(this.data);

  final T data;
}

final class Failed<T> extends LoadState<T> {
  const Failed(this.failure);

  final ApiFailure failure;
}

/// One request and its outcome, for a screen.
class LoadController<T> extends ChangeNotifier {
  LoadController(this._fetch, {Future<T> Function()? refetch})
    : _refetch = refetch ?? _fetch;

  final Future<T> Function() _fetch;
  final Future<T> Function() _refetch;
  LoadState<T> _state = Loading<T>();
  bool _disposed = false;
  int _newest = 0;

  LoadState<T> get state => _state;

  Future<void> load() {
    _set(Loading<T>());
    return _run(_fetch);
  }

  /// Asks again and keeps what is shown meanwhile. A failure removes it.
  Future<void> refresh() async {
    if (_state is! Loading<T>) await _run(_refetch);
  }

  /// Only the newest request changes the state.
  Future<void> _run(Future<T> Function() fetch) async {
    final int request = ++_newest;
    final LoadState<T> outcome;
    try {
      outcome = Loaded<T>(await fetch());
    } on ApiFailure catch (failure) {
      if (request == _newest) _set(Failed<T>(failure));
      return;
    } on SessionEnded {
      // The page is leaving or shows the login screens: stay loading.
      return;
    }
    if (request == _newest) _set(outcome);
  }

  void _set(LoadState<T> state) {
    if (_disposed) return;
    _state = state;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../api/load_controller.dart';
import '../api/models.dart';
import '../l10n/app_localizations.dart';
import 'labels.dart';
import 'message_view.dart';
import 'sample_strip.dart';

/// Loading, error and data states of one request. A 403 is drawn by
/// [forbidden].
class LoadView<T> extends StatelessWidget {
  const LoadView({
    super.key,
    required this.controller,
    required this.forbidden,
    required this.builder,
  });

  final LoadController<T> controller;
  final Widget forbidden;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (BuildContext context, _) => switch (controller.state) {
        Loading<T>() => Center(
          child: CircularProgressIndicator(semanticsLabel: l10n.loading),
        ),
        Loaded<T>(:final T data) => builder(data),
        Failed<T>(:final ApiFailure failure) => switch (failure.kind) {
          ApiFailureKind.forbidden => forbidden,
          _ => MessageView(
            icon: Icons.error_outline,
            message: _message(l10n, failure),
            primary: MessageAction(l10n.tryAgain, controller.load),
          ),
        },
      },
    );
  }

  String _message(AppLocalizations l10n, ApiFailure failure) {
    if (failure.kind == ApiFailureKind.tooManyRequests) {
      return l10n.tooManyRequests;
    }
    final String? reference = failure.reference;
    return reference == null
        ? l10n.unexpectedError
        : l10n.unexpectedErrorReference(reference);
  }
}

/// Says which sources are missing and how many records were left out, so an
/// incomplete list is never shown as complete.
class SourceNotices extends StatelessWidget {
  const SourceNotices({
    super.key,
    required this.sources,
    required this.unavailable,
    required this.onRetry,
  });

  final List<DataSource> sources;

  /// The text for a source that did not answer, by its name.
  final String Function(String source) unavailable;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final int leftOut = sources.fold(
      0,
      (int total, DataSource source) => total + source.recordsLeftOut,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (final DataSource source in sources)
          if (!source.available)
            WarningLine(
              unavailable(source.name),
              action: TextButton(
                onPressed: onRetry,
                child: Text(
                  l10n.tryAgain,
                  // Two sources can be down: each button has its own name.
                  semanticsLabel: l10n.tryAgainSource(
                    engineLabel(l10n, source.name),
                  ),
                ),
              ),
            ),
        if (leftOut > 0) WarningLine(l10n.recordsLeftOut(leftOut)),
      ],
    );
  }
}

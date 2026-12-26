import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/load_controller.dart';
import '../api/models.dart';
import '../api/registration_form.dart';
import '../l10n/app_localizations.dart';
import '../session/browser.dart';
import 'load_view.dart';
import 'message_view.dart';
import 'registration_fields.dart';
import 'registration_result.dart';
import 'registration_review.dart';

/// Whether the user may leave the form: back from the review goes to the form,
/// and a form with data asks first.
Future<bool> canLeaveRegistration(
  BuildContext context,
  RegistrationForm form,
) async {
  if (form.sending) return false;
  if (form.step == FormStep.review) {
    form.edit();
    return false;
  }
  if (!form.dirty) return true;
  // A second attempt to leave while the question is open changes nothing.
  if (ModalRoute.of(context)?.isCurrent == false) return false;
  final AppLocalizations l10n = AppLocalizations.of(context);
  final bool? discard = await showDialog<bool>(
    context: context,
    builder: (BuildContext context) => AlertDialog(
      title: Text(l10n.discardTitle),
      content: Text(l10n.discardMessage),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(l10n.discard),
        ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.pop(context, false),
          child: Text(l10n.keepEditing),
        ),
      ],
    ),
  );
  return discard ?? false;
}

/// A new exception: the form, its review and its result on one address.
class RegistrationScreen extends StatefulWidget {
  const RegistrationScreen({
    super.key,
    required this.form,
    required this.onList,
    required this.noAccess,
    required this.browser,
  });

  final RegistrationForm form;
  final VoidCallback onList;

  /// Shown to a user the server does not let in, as the list does.
  final Widget noAccess;

  /// Opens the rules repository.
  final Browser browser;

  @override
  State<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends State<RegistrationScreen> {
  late Timer _midnight;

  @override
  void initState() {
    super.initState();
    _waitForMidnight();
    // Opening tells the frame around this screen, which is being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.form.open();
    });
  }

  /// The first date and the limits change at 00:00 UTC.
  void _waitForMidnight() {
    final DateTime now = widget.form.api.session.clock().toUtc();
    final DateTime next = DateTime.utc(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now), () {
      widget.form.refresh();
      _waitForMidnight();
    });
  }

  @override
  void dispose() {
    _midnight.cancel();
    widget.form.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final RegistrationForm form = widget.form;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[form, form.catalog]),
      builder: (BuildContext context, _) {
        final LoadController<ExceptionList>? list = form.list;
        if (list == null) {
          return Center(
            child: CircularProgressIndicator(semanticsLabel: l10n.loading),
          );
        }
        if (form.denied) return widget.noAccess;
        return LoadView<ExceptionList>(
          controller: list,
          forbidden: widget.noAccess,
          builder: (_) => _step(l10n),
        );
      },
    );
  }

  Widget _step(AppLocalizations l10n) {
    final RegistrationForm form = widget.form;
    final MessageView noControls = MessageView(
      icon: Icons.error_outline,
      message: l10n.formControlsUnavailable,
      primary: MessageAction(l10n.tryAgain, form.catalog.load),
    );
    if (form.step == FormStep.done) {
      return RegistrationResultView(
        form: form,
        browser: widget.browser,
        onList: widget.onList,
      );
    }
    return switch (form.catalog.state) {
      Loading<Catalog>() => Center(
        child: CircularProgressIndicator(semanticsLabel: l10n.loading),
      ),
      Failed<Catalog>() => noControls,
      Loaded<Catalog>() when form.catalogUnavailable => noControls,
      _ when form.rules == null => MessageView(
        icon: Icons.block,
        message: l10n.notAvailableNow,
        primary: MessageAction(l10n.goToExceptions, widget.onList),
      ),
      _ when form.step == FormStep.review => RegistrationReview(form: form),
      _ => RegistrationFields(form: form, onCancel: widget.onList),
    };
  }
}

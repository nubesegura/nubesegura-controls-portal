import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../api/control_query.dart';
import '../api/load_controller.dart';
import '../api/models.dart';
import '../api/registration_form.dart';
import '../l10n/app_localizations.dart';
import '../session/return_address.dart';
import '../session/session.dart';
import '../ui/control_screen.dart';
import '../ui/controls_screen.dart';
import '../ui/exceptions_screen.dart';
import '../ui/message_view.dart';
import '../ui/registration_screen.dart';
import '../ui/sample_strip.dart';
import 'app_theme.dart';
import 'shell.dart';

/// The portal: login screens without a session, the router with one.
class PortalApp extends StatefulWidget {
  const PortalApp({
    super.key,
    required this.session,
    required this.api,
    this.themeMode = ThemeMode.system,
  });

  final Session session;
  final ApiClient api;
  final ThemeMode themeMode;

  @override
  State<PortalApp> createState() => _PortalAppState();
}

class _PortalAppState extends State<PortalApp> {
  LoadController<Catalog>? _catalog;
  GoRouter? _router;
  RegistrationForm? _form;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_dropData);
  }

  @override
  void dispose() {
    widget.session.removeListener(_dropData);
    _router?.dispose();
    _form?.dispose();
    _catalog?.dispose();
    super.dispose();
  }

  /// Without a session nothing of the server stays in memory.
  void _dropData() {
    if (widget.session.phase == SessionPhase.signedIn) return;
    final GoRouter? router = _router;
    final LoadController<Catalog>? catalog = _catalog;
    final RegistrationForm? form = _form;
    _form = null;
    _router = null;
    _catalog = null;
    // At once: the page leaves for the login before the next frame.
    widget.session.browser.askBeforeLeaving(ask: false);
    // After the frame that removes the widgets that listen to them.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      router?.dispose();
      form?.dispose();
      catalog?.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.session,
      builder: (BuildContext context, _) {
        if (widget.session.phase != SessionPhase.signedIn) {
          return PlainApp(
            themeMode: widget.themeMode,
            sample: widget.session.config.sampleData,
            builder: _sessionScreen,
          );
        }
        return MaterialApp.router(
          debugShowCheckedModeBanner: false,
          onGenerateTitle: (BuildContext context) =>
              AppLocalizations.of(context).appTitle,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: widget.themeMode,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: _router ??= _buildRouter(),
        );
      },
    );
  }

  Widget _sessionScreen(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    final MessageAction signIn = MessageAction(
      l10n.signIn,
      widget.session.signIn,
    );
    return switch (widget.session.phase) {
      SessionPhase.signedOut => MessageView(
        icon: Icons.logout,
        message: l10n.signedOutMessage,
        primary: signIn,
      ),
      SessionPhase.ended => MessageView(
        icon: Icons.lock_clock_outlined,
        message: l10n.sessionEndedMessage,
        primary: signIn,
      ),
      SessionPhase.loginFailed => MessageView(
        icon: Icons.error_outline,
        message: l10n.loginFailedMessage,
        primary: signIn,
      ),
      // Starting, or leaving for the login or the logout.
      _ => Center(
        child: CircularProgressIndicator(semanticsLabel: l10n.loading),
      ),
    };
  }

  /// The page of a user who may not see the exceptions.
  Widget _noAccess(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return MessageView(
      icon: Icons.lock_outline,
      message: l10n.noAccessMessage,
      primary: MessageAction(l10n.goToControls, () => context.go(controlsPath)),
      secondary: MessageAction(l10n.signOut, widget.session.signOut),
    );
  }

  GoRouter _buildRouter() {
    final LoadController<Catalog> catalog = _catalog = LoadController(
      widget.api.catalog,
    )..load();
    final RegistrationForm form = _form = RegistrationForm(
      api: widget.api,
      catalog: catalog,
      sampleBuild: widget.session.config.sampleData,
      onUnsent: (bool unsent) =>
          widget.session.browser.askBeforeLeaving(ask: unsent),
    );
    return GoRouter(
      // The session already put the screen to open in the address.
      initialLocation: widget.session.browser.location.fragment,
      overridePlatformDefaultLocation: true,
      onException: (_, _, GoRouter router) => router.go(controlsPath),
      routes: <RouteBase>[
        ShellRoute(
          builder: (BuildContext context, GoRouterState state, Widget child) {
            final String list = ControlQuery.fromUri(state.uri).location();
            return PortalShell(
              session: widget.session,
              catalog: catalog,
              form: form,
              path: state.uri.path,
              onDestination: context.go,
              onBack: () => context.go(list),
              child: child,
            );
          },
          routes: <RouteBase>[
            GoRoute(
              path: controlsPath,
              builder: (BuildContext context, GoRouterState state) {
                final ControlQuery query = ControlQuery.fromUri(state.uri);
                return ControlsScreen(
                  catalog: catalog,
                  query: query,
                  // Typing adds nothing to the history of the browser.
                  onQuery: (ControlQuery next) => Router.neglect(
                    context,
                    () => context.go(next.location()),
                  ),
                  onOpen: (String id) => context.go(query.location(id)),
                );
              },
              routes: <RouteBase>[
                GoRoute(
                  path: ':id',
                  builder: (BuildContext context, GoRouterState state) =>
                      ControlScreen(
                        catalog: catalog,
                        id: state.pathParameters['id']!,
                        browser: widget.session.browser,
                        onList: () => context.go(
                          ControlQuery.fromUri(state.uri).location(),
                        ),
                      ),
                ),
              ],
            ),
            GoRoute(
              path: exceptionsPath,
              // Its address never carries anything.
              redirect: (_, GoRouterState state) =>
                  state.uri.hasQuery ? exceptionsPath : null,
              builder: (BuildContext context, _) => ExceptionsScreen(
                api: widget.api,
                catalog: catalog,
                now: widget.session.clock,
                onOpenControl: (String id) =>
                    context.go(const ControlQuery().location(id)),
                onNew: () => context.go(registrationPath),
                noAccess: _noAccess(context),
              ),
            ),
            GoRoute(
              path: registrationPath,
              redirect: (_, GoRouterState state) =>
                  state.uri.hasQuery ? registrationPath : null,
              onExit: (BuildContext context, _) =>
                  canLeaveRegistration(context, form),
              builder: (BuildContext context, _) => RegistrationScreen(
                form: form,
                onList: () => context.go(exceptionsPath),
                browser: widget.session.browser,
                noAccess: _noAccess(context),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// An app without navigator, so it never rewrites the address: for the screens
/// without a session.
class PlainApp extends StatelessWidget {
  const PlainApp({
    super.key,
    required this.builder,
    this.sample = false,
    this.themeMode = ThemeMode.system,
  });

  final WidgetBuilder builder;
  final bool sample;
  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      onGenerateTitle: (BuildContext context) =>
          AppLocalizations.of(context).appTitle,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (BuildContext context, _) => Scaffold(
        appBar: AppBar(title: Text(AppLocalizations.of(context).appTitle)),
        body: SafeArea(
          child: WithSampleStrip(
            sample: sample,
            child: Builder(builder: builder),
          ),
        ),
      ),
    );
  }
}

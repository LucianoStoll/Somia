import 'package:flutter/material.dart';
import '../core/database/backup_manager.dart';
import '../core/database/backup_lifecycle.dart';
import '../core/di/injection.dart';
import '../core/routing/app_router.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_controller.dart';
import '../core/sync/auto_sync_controller.dart';
import '../core/sync/sync_lifecycle.dart';
import '../core/database/app_database.dart';
import '../features/notifications/data/reminder_controller.dart';

class FinApp extends StatefulWidget {
  const FinApp({super.key});

  @override
  State<FinApp> createState() => _FinAppState();
}

class _FinAppState extends State<FinApp> with WidgetsBindingObserver {
  BackupManager? _manager;
  late final ThemeController _theme = getIt.isRegistered<ThemeController>()
      ? getIt<ThemeController>()
      : ThemeController();
  AutoSyncController? _auto;
  ReminderController? _reminders;
  int _revision = 0;
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _theme.addListener(_themeChanged);
    if (getIt.isRegistered<AutoSyncController>()) {
      _auto = getIt<AutoSyncController>();
    }
    if (getIt.isRegistered<BackupManager>()) {
      _manager = getIt<BackupManager>();
      _revision = _manager!.databaseRevision;
      _manager!.addListener(_databaseChanged);
    }
    if (getIt.isRegistered<ReminderController>()) {
      _reminders = getIt<ReminderController>()
        ..openRequest.addListener(_openReminder)
        ..notice.addListener(_showReminderNotice);
      _reminders!.start(
          changes: getIt.isRegistered<AppDatabase>()
              ? getIt<AppDatabase>().financialChanges
              : null);
    }
  }

  /// Toque num lembrete: abre o Resumo ou a fatura do cartão.
  void _openReminder() {
    final route = _reminders?.openRequest.value;
    if (route == null) return;
    _reminders!.openRequest.value = null;
    if (!(_manager?.restoring ?? false)) appRouter.go(route);
  }

  /// Resultado de "Marcar como pago" vindo da notificação, com "Desfazer".
  void _showReminderNotice() {
    final notice = _reminders?.notice.value;
    if (notice == null) return;
    _reminders!.notice.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _messenger.currentState?.showSnackBar(SnackBar(
        content: Text(notice.text),
        duration: const Duration(seconds: 6),
        action: notice.undo == null
            ? null
            : SnackBarAction(
                label: 'Desfazer', onPressed: () => notice.undo!()),
      ));
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _reminders?.resumed();
  }

  void _databaseChanged() {
    if (_manager!.databaseRevision != _revision) {
      final previous = appRouter;
      appRouter = createAppRouter(
          initialLocation: _manager!.preserveLocation
              ? previous.routeInformationProvider.value.uri.toString()
              : AppRoutes.settingsPath);
      _revision = _manager!.databaseRevision;
      // Base restaurada ou recebida: refaz os lembretes com os dados novos.
      _reminders?.schedule();
      // Descarta páginas, formulários e navegação associados à base anterior.
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    if (_manager!.restoring) FocusManager.instance.primaryFocus?.unfocus();
    setState(() {});
  }

  @override
  void didChangePlatformBrightness() {
    if (_theme.mode == ThemeMode.system) _themeChanged();
  }

  void _themeChanged() => setState(() {});

  /// Tokens do tema efetivo, considerando a escolha do usuário e o sistema.
  SomiaTokens _effectiveTokens() {
    final platform =
        WidgetsBinding.instance.platformDispatcher.platformBrightness;
    final dark = switch (_theme.mode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system => platform == Brightness.dark,
    };
    return dark ? SomiaTokens.dark : SomiaTokens.light;
  }

  /// Telas antigas leem `SomiaColors` fora do `Theme`; ao trocar de tema,
  /// reconstrói a árvore inteira preservando estado (formulários, rolagem).
  void _rebuildEverything() {
    void mark(Element element) {
      element.markNeedsBuild();
      element.visitChildren(mark);
    }

    if (mounted) (context as Element).visitChildren(mark);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _theme.removeListener(_themeChanged);
    _manager?.removeListener(_databaseChanged);
    _reminders?.openRequest.removeListener(_openReminder);
    _reminders?.notice.removeListener(_showReminderNotice);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = _effectiveTokens();
    if (!identical(SomiaColors.active, tokens)) {
      SomiaColors.active = tokens;
      WidgetsBinding.instance.addPostFrameCallback((_) => _rebuildEverything());
    }
    final app = MaterialApp.router(
      key: ValueKey(_revision),
      title: 'Somia',
      scaffoldMessengerKey: _messenger,
      debugShowCheckedModeBanner: false,
      darkTheme: AppTheme.dark,
      theme: AppTheme.light,
      themeMode: _theme.mode,
      routerConfig: appRouter,
      builder: (context, child) => Stack(children: [
        ExcludeFocus(
          excluding: _manager?.restoring ?? false,
          child: child!,
        ),
        if (_manager?.restoring ?? false) ...[
          const ModalBarrier(dismissible: false, color: Colors.black54),
          const Center(
              child: Card(
                  child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Atualizando dados…'),
            ]),
          ))),
        ],
      ]),
    );
    final child =
        _auto == null ? app : SyncLifecycle(controller: _auto!, child: app);
    return _manager != null
        ? BackupLifecycle(manager: _manager!, child: child)
        : child;
  }
}

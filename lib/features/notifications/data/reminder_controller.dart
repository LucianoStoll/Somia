import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../core/database/app_database.dart';
import '../../dashboard/data/sqlite_dashboard_repository.dart';
import '../domain/reminder_planner.dart';
import '../domain/reminder_settings.dart';
import 'notification_gateway.dart';
import 'reminder_settings_store.dart';

typedef DueItemsLoader = Future<List<DueItem>> Function(DateTime through);

/// Pendências, faturas em aberto e transferências agendadas até [through],
/// inclusive as atrasadas. Lançamentos e faturas seguem a regra do
/// "Ainda este mês" do Resumo.
DueItemsLoader dueItemsFromDatabase(AppDatabase db,
        {DateTime Function()? clock}) =>
    (through) async {
      final now = (clock ?? DateTime.now)();
      final end = DateTime.utc(through.year, through.month, through.day + 1)
          .millisecondsSinceEpoch;
      final today =
          DateTime.utc(now.year, now.month, now.day).millisecondsSinceEpoch;
      return db.transaction(() async {
        final upcoming = await loadUpcomingDues(db, end);
        final transfers = await db.customSelect('''
          SELECT f.id, f.description, source.name AS source_name,
            destination.name AS destination_name, source.currency_code,
            f.amount_minor, COALESCE(f.effective_at, f.due_at) AS event_at,
            CASE WHEN f.effective_at IS NULL THEN 1 ELSE 0 END AS can_settle
          FROM transfers f
          JOIN accounts source ON source.id = f.source_account_id
          JOIN accounts destination ON destination.id = f.destination_account_id
          WHERE f.deleted_at IS NULL AND source.deleted_at IS NULL
            AND destination.deleted_at IS NULL
            AND (f.effective_at IS NULL OR f.effective_at >= ?)
            AND COALESCE(f.effective_at, f.due_at) < ?
          ORDER BY event_at, f.id
        ''', variables: [Variable.withInt(today), Variable.withInt(end)]).get();
        return [
          for (final entry in upcoming.entries)
            for (final due in entry.value)
              if (_kind(due.kind) case final kind?)
                DueItem(
                  id: due.id,
                  kind: kind,
                  description: due.description,
                  amountMinor: due.amountMinor,
                  currency: entry.key,
                  date: due.date,
                  cardId: due.cardId,
                  canSettle: due.canSettle,
                ),
          for (final row in transfers)
            DueItem(
              id: row.read<String>('id'),
              kind: DueKind.transfer,
              description: _transferName(
                  row.read<String>('description'),
                  row.read<String>('source_name'),
                  row.read<String>('destination_name')),
              amountMinor: row.read<int>('amount_minor'),
              currency: row.read<String>('currency_code'),
              date: DateTime.fromMillisecondsSinceEpoch(
                  row.read<int>('event_at'),
                  isUtc: true),
              canSettle: row.read<int>('can_settle') == 1,
            ),
        ];
      });
    };

/// A descrição padrão "Transferência" ganha as contas, para dar contexto.
String _transferName(String description, String source, String destination) {
  final text = description.trim();
  return text.isEmpty || text == 'Transferência'
      ? 'Transferência $source → $destination'
      : text;
}

DueKind? _kind(String kind) => switch (kind) {
      'expense' => DueKind.expense,
      'income' => DueKind.income,
      'invoice' => DueKind.invoice,
      _ => null,
    };

/// Mantém os avisos agendados em dia com a base e com as preferências.
///
/// Reagenda ao iniciar, ao salvar alterações financeiras (inclusive as que
/// chegam pela sincronização), ao voltar ao app e ao mudar as preferências.
class ReminderController extends ChangeNotifier {
  ReminderController({
    required this.store,
    required this.gateway,
    required this.loadDue,
    DateTime Function()? clock,
    this.debounce = const Duration(seconds: 2),
    this.horizonDays = 30,
  }) : clock = clock ?? DateTime.now;

  final ReminderSettingsStore store;
  final NotificationGateway gateway;
  final DueItemsLoader loadDue;
  final DateTime Function() clock;
  final Duration debounce;
  final int horizonDays;

  ReminderSettings settings = const ReminderSettings();
  bool loaded = false;

  /// `false` quando o sistema bloqueou as notificações do Somia.
  bool? permission;
  PlannedReminder? next;
  int scheduledCount = 0;
  String? error;

  /// Rota pedida pelo toque num aviso; o app navega e limpa.
  final ValueNotifier<String?> openRequest = ValueNotifier(null);

  StreamSubscription<void>? _changes;
  Timer? _timer;
  Future<void> _running = Future.value();
  bool _disposed = false;

  Future<void> start({Stream<void>? changes}) async {
    settings = await store.load();
    loaded = true;
    try {
      await gateway.initialize(_opened);
      permission = await gateway.permissionGranted();
    } catch (e) {
      error = 'Não foi possível ativar as notificações neste aparelho.';
    }
    _changes = changes?.listen((_) => schedule());
    await reschedule();
  }

  void _opened(String? payload) {
    openRequest.value = switch (payload) {
      final String p when p.startsWith('card:') =>
        '/cards?card=${Uri.encodeQueryComponent(p.substring(5))}',
      _ => '/alerts',
    };
  }

  /// Agrupa alterações seguidas num único reagendamento.
  void schedule() {
    if (_disposed) return;
    _timer?.cancel();
    _timer = Timer(debounce, () => unawaited(reschedule()));
  }

  /// Ao voltar ao app: confere a permissão e refaz a janela de 30 dias.
  Future<void> resumed() async {
    try {
      permission = await gateway.permissionGranted();
    } catch (_) {}
    await reschedule();
  }

  Future<void> reschedule() {
    final run = _running.then((_) => _reschedule());
    _running = run.catchError((Object _) {});
    return run;
  }

  Future<void> _reschedule() async {
    if (_disposed) return;
    try {
      final now = clock();
      final plan = settings.enabled
          ? planReminders(
              items: await loadDue(DateTime(now.year, now.month,
                  now.day + horizonDays + settings.leadDays)),
              settings: settings,
              now: now,
              days: horizonDays)
          : const <PlannedReminder>[];
      await gateway.replace(plan);
      next = plan.isEmpty ? null : plan.first;
      scheduledCount = plan.length;
      error = null;
    } catch (e) {
      error = 'Não foi possível agendar os lembretes.';
    }
    if (!_disposed) notifyListeners();
  }

  /// Salva as preferências. Ao ligar os lembretes, pede a permissão do
  /// sistema; se for negada, mantém desligado e devolve `false`.
  Future<bool> update(ReminderSettings value) async {
    if (value.enabled && !settings.enabled) {
      final granted = await gateway.requestPermission();
      permission = granted;
      if (!granted) {
        notifyListeners();
        return false;
      }
    }
    settings = value;
    notifyListeners();
    await store.save(value);
    await reschedule();
    return true;
  }

  Future<void> sendTest() => gateway.showNow(
      'Aviso de teste do Somia',
      settings.hideValues
          ? hiddenReminderBody
          : 'Os lembretes de vencimento chegam assim, às '
              '${settings.hour.toString().padLeft(2, '0')}:'
              '${settings.minute.toString().padLeft(2, '0')}.');

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    unawaited(_changes?.cancel());
    openRequest.dispose();
    super.dispose();
  }
}

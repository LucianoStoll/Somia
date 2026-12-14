import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../core/database/app_database.dart';
import '../../dashboard/data/sqlite_dashboard_repository.dart';
import '../../planning/data/planning_repository.dart';
import '../../transactions/domain/transactions_repository.dart';
import '../../transfers/domain/transfers_repository.dart';
import '../domain/budget_alerts.dart';
import '../domain/reminder_planner.dart';
import '../domain/reminder_settings.dart';
import 'notification_gateway.dart';
import 'reminder_settings_store.dart';

typedef DueItemsLoader = Future<List<DueItem>> Function(DateTime through);
typedef BudgetUsageLoader = Future<List<BudgetUsage>> Function(DateTime month);

/// Orçamentos do mês com o gasto previsto, pela mesma conta do Planejamento.
BudgetUsageLoader budgetUsageFromDatabase(AppDatabase db,
        {DateTime Function()? clock}) =>
    (month) async => [
          for (final budget
              in await PlanningRepository(db, now: clock).budgets(month))
            BudgetUsage(
              categoryId: budget.categoryId,
              name: budget.name,
              currency: budget.currency,
              limitMinor: budget.amount,
              spentMinor: budget.projected,
            ),
        ];

/// Efetiva o lançamento escolhido no botão da notificação.
abstract class ReminderSettler {
  /// Devolve a mensagem de confirmação, ou `null` se o item já não está
  /// pendente (efetivado, excluído ou com pagamentos vinculados).
  Future<String?> settle(String target, DateTime date);
  Future<void> undo(String target);
}

class DatabaseReminderSettler implements ReminderSettler {
  DatabaseReminderSettler(this.db,
      {required this.transactions, required this.transfers});
  final AppDatabase db;
  final TransactionsRepository Function() transactions;
  final TransfersRepository Function() transfers;

  @override
  Future<String?> settle(String target, DateTime date) async {
    final (kind, id) = _split(target);
    final day = DateTime.utc(date.year, date.month, date.day);
    if (kind == 'transfer') {
      final row = await db.customSelect(
          'SELECT description FROM transfers WHERE id=? AND deleted_at IS NULL '
          'AND effective_at IS NULL',
          variables: [Variable.withString(id)]).getSingleOrNull();
      if (row == null) return null;
      await transfers().setEffective(id, effective: true, effectiveDate: day);
      final name = row.read<String>('description').trim();
      return '${name.isEmpty ? 'Transferência' : name} marcada como feita';
    }
    final row = await db.customSelect('''
        SELECT description, type FROM transaction_events t
        WHERE t.id = ? AND t.deleted_at IS NULL AND t.effective_at IS NULL
          AND t.id NOT LIKE 'settlement:%'
          AND NOT EXISTS(SELECT 1 FROM transaction_settlements s
            WHERE s.transaction_id = t.id AND s.deleted_at IS NULL)
        ''', variables: [Variable.withString(id)]).getSingleOrNull();
    if (row == null) return null;
    await transactions().setEffective(id, effective: true, effectiveDate: day);
    return '${row.read<String>('description')} marcado como '
        '${row.read<String>('type') == 'income' ? 'recebido' : 'pago'}';
  }

  @override
  Future<void> undo(String target) {
    final (kind, id) = _split(target);
    return kind == 'transfer'
        ? transfers().setEffective(id, effective: false)
        : transactions().setEffective(id, effective: false);
  }

  static (String, String) _split(String target) {
    final split = target.indexOf(':');
    return (target.substring(0, split), target.substring(split + 1));
  }
}

/// Mensagem mostrada no app depois de uma ação vinda da notificação.
class ReminderNotice {
  const ReminderNotice(this.text, {this.undo});
  final String text;
  final Future<void> Function()? undo;
}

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
    this.loadBudgets,
    this.sentAlerts,
    this.settler,
    DateTime Function()? clock,
    this.debounce = const Duration(seconds: 2),
    this.horizonDays = 30,
  }) : clock = clock ?? DateTime.now;

  final ReminderSettingsStore store;
  final NotificationGateway gateway;
  final DueItemsLoader loadDue;
  final BudgetUsageLoader? loadBudgets;
  final SentAlertsStore? sentAlerts;
  final ReminderSettler? settler;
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

  /// Resultado de "Marcar como pago"; o app mostra e limpa.
  final ValueNotifier<ReminderNotice?> notice = ValueNotifier(null);
  Set<String>? _sent;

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

  void _opened(String? raw, String? action) {
    final (payload, target) = decodeReminderPayload(raw);
    if (action == settleActionId && target != null) {
      openRequest.value = '/alerts';
      unawaited(settle(target));
      return;
    }
    openRequest.value = switch (payload) {
      final String p when p.startsWith('card:') =>
        '/cards?card=${Uri.encodeQueryComponent(p.substring(5))}',
      'planning' => '/planning',
      _ => '/alerts',
    };
  }

  /// Efetiva pelo botão da notificação, na data de hoje.
  Future<void> settle(String target) async {
    final settler = this.settler;
    if (settler == null) return;
    try {
      final text = await settler.settle(target, clock());
      if (_disposed) return;
      notice.value = text == null
          ? const ReminderNotice('Esse lançamento já não está pendente.')
          : ReminderNotice('$text.', undo: () => settler.undo(target));
    } catch (_) {
      if (!_disposed) {
        notice.value = const ReminderNotice(
            'Não foi possível efetivar. Abra o lançamento para conferir.');
      }
    }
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
      try {
        await _checkBudgets(now);
      } catch (_) {
        // Um alerta de orçamento perdido não impede os lembretes.
      }
    } catch (e) {
      error = 'Não foi possível agendar os lembretes.';
    }
    if (!_disposed) notifyListeners();
  }

  /// Alertas de orçamento do mês: na hora, uma vez por nível e categoria.
  Future<void> _checkBudgets(DateTime now) async {
    final loader = loadBudgets, store = sentAlerts;
    if (loader == null || store == null) return;
    if (!settings.enabled || !settings.budgets || permission == false) return;
    final month = DateTime(now.year, now.month);
    final prefix = '${budgetMonthKey(month)}:';
    final sent = _sent ??= await store.load();
    final alerts = budgetAlerts(
        usages: await loader(month),
        month: month,
        sent: sent,
        hideValues: settings.hideValues);
    final stale = sent.where((k) => !k.startsWith(prefix)).toList();
    if (alerts.isEmpty && stale.isEmpty) return;
    if (alerts.length > 3) {
      // Ao ligar os alertas com vários orçamentos estourados, um aviso só.
      await gateway.showAlert(
          budgetAlertId('${prefix}group'),
          '${alerts.length} orçamentos pedem atenção',
          settings.hideValues
              ? hiddenReminderBody
              : 'Toque para ver no Planejamento');
    } else {
      for (final alert in alerts) {
        await gateway.showAlert(alert.id, alert.title, alert.body);
      }
    }
    sent
      ..removeAll(stale)
      ..addAll([for (final alert in alerts) ...alert.keys]);
    await store.save(sent);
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
    notice.dispose();
    super.dispose();
  }
}

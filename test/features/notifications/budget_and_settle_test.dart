import 'package:drift/native.dart';
import 'package:finapp/core/database/app_database.dart';
import 'package:finapp/features/accounts/data/sqlite_accounts_repository.dart';
import 'package:finapp/features/accounts/domain/account.dart';
import 'package:finapp/features/categories/data/sqlite_categories_repository.dart';
import 'package:finapp/features/categories/domain/category.dart';
import 'package:finapp/features/notifications/data/notification_gateway.dart';
import 'package:finapp/features/notifications/data/reminder_controller.dart';
import 'package:finapp/features/notifications/data/reminder_settings_store.dart';
import 'package:finapp/features/notifications/domain/budget_alerts.dart';
import 'package:finapp/features/notifications/domain/reminder_planner.dart';
import 'package:finapp/features/notifications/domain/reminder_settings.dart';
import 'package:finapp/features/planning/data/planning_repository.dart';
import 'package:finapp/features/transactions/data/sqlite_transactions_repository.dart';
import 'package:finapp/features/transactions/domain/financial_transaction.dart';
import 'package:finapp/features/transfers/data/sqlite_transfers_repository.dart';
import 'package:finapp/features/transfers/domain/transfer.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeSettler implements ReminderSettler {
  _FakeSettler(this.pending);
  final Set<String> pending;
  final settled = <(String, DateTime)>[];
  final undone = <String>[];

  @override
  Future<String?> settle(String target, DateTime date) async {
    if (!pending.remove(target)) return null;
    settled.add((target, date));
    return 'Aluguel marcado como pago';
  }

  @override
  Future<void> undo(String target) async {
    undone.add(target);
    pending.add(target);
  }
}

void main() {
  final december = DateTime(2026, 12);
  BudgetUsage usage(String name, int limit, int spent,
          {String currency = 'BRL'}) =>
      BudgetUsage(
          categoryId: name.toLowerCase(),
          name: name,
          currency: currency,
          limitMinor: limit,
          spentMinor: spent);

  group('alertas de orçamento', () {
    test('avisa ao chegar a 80% e ao passar do limite, uma vez cada', () {
      final first = budgetAlerts(
          usages: [
            usage('Lazer', 90000, 78010),
            usage('Mercado', 100000, 50000),
          ],
          month: december,
          sent: {});
      expect(first.single.title, 'Lazer chegou a 86% do orçamento');
      expect(first.single.body,
          'R\$ 780,10 de R\$ 900,00 em dezembro · restam R\$ 119,90');
      final sent = {...first.single.keys};
      expect(sent, {'2026-12:BRL:lazer:80'});
      expect(
          budgetAlerts(
              usages: [usage('Lazer', 90000, 85000)],
              month: december,
              sent: sent),
          isEmpty);
      final over = budgetAlerts(
          usages: [usage('Lazer', 90000, 102000)], month: december, sent: sent);
      expect(over.single.title, 'Lazer passou do limite');
      expect(over.single.body,
          'R\$ 1.020,00 de R\$ 900,00 em dezembro · R\$ 120,00 acima');
      expect(over.single.id, isNot(first.single.id));
    });

    test('passar direto do limite gera um aviso só; valores podem sumir', () {
      final alerts = budgetAlerts(
          usages: [usage('Alimentação', 100000, 112000)],
          month: december,
          sent: {},
          hideValues: true);
      expect(alerts.single.title, 'Alimentação passou do limite');
      expect(alerts.single.body, hiddenReminderBody);
      expect(alerts.single.keys,
          ['2026-12:BRL:alimentação:80', '2026-12:BRL:alimentação:100']);
      expect(alerts.single.id, inInclusiveRange(100000, 999999));
    });
  });

  group('ação na notificação', () {
    DueItem item(String id, DueKind kind, DateTime date,
            {bool canSettle = true}) =>
        DueItem(
            id: id,
            kind: kind,
            description: id,
            amountMinor: 1000,
            currency: 'BRL',
            date: DateTime.utc(date.year, date.month, date.day),
            canSettle: canSettle);
    const settings = ReminderSettings(enabled: true, leadDays: 0);
    final now = DateTime(2026, 12, 14, 7);
    final today = DateTime(2026, 12, 14);

    test('só aparece quando o aviso trata de um único item', () {
      List<PlannedReminder> plan(List<DueItem> items) =>
          planReminders(items: items, settings: settings, now: now, days: 1);
      expect(plan([item('a', DueKind.expense, today)]).single.settle,
          'transaction:a');
      expect(plan([item('a', DueKind.expense, today)]).single.settleLabel,
          'Marcar como pago');
      expect(plan([item('s', DueKind.income, today)]).single.settleLabel,
          'Marcar como recebido');
      expect(plan([item('t', DueKind.transfer, today)]).single.settle,
          'transfer:t');
      expect(
          plan([
            item('a', DueKind.expense, today),
            item('b', DueKind.expense, today),
          ]).single.settle,
          isNull);
      expect(
          plan([item('a', DueKind.expense, today, canSettle: false)])
              .single
              .settle,
          isNull);
      final overdue = planReminders(
          items: [item('luz', DueKind.expense, DateTime(2026, 12, 12))],
          settings: settings,
          now: now,
          days: 1);
      expect(overdue.single.payload, 'overdue');
      expect(overdue.single.settle, 'transaction:luz');
    });

    test('payload leva o alvo da ação e volta separado', () {
      final reminder = PlannedReminder(
          id: 1,
          at: DateTime(2026),
          title: '',
          body: '',
          payload: 'summary',
          settle: 'transaction:x');
      expect(encodeReminderPayload(reminder), 'summary|transaction:x');
      expect(decodeReminderPayload('summary|transaction:x'),
          ('summary', 'transaction:x'));
      expect(decodeReminderPayload('card:c1'), ('card:c1', null));
      expect(decodeReminderPayload(null), (null, null));
    });
  });

  group('controlador', () {
    final now = DateTime(2026, 12, 14, 9);
    ReminderController controller(
            {required MemoryNotificationGateway gateway,
            required List<BudgetUsage> budgets,
            MemorySentAlertsStore? sent,
            ReminderSettler? settler,
            ReminderSettings settings =
                const ReminderSettings(enabled: true)}) =>
        ReminderController(
            store: MemoryReminderSettingsStore(settings),
            gateway: gateway,
            loadDue: (_) async => const [],
            loadBudgets: (month) async {
              expect(month, december);
              return budgets;
            },
            sentAlerts: sent ?? MemorySentAlertsStore(),
            settler: settler,
            clock: () => now,
            debounce: const Duration(milliseconds: 10));

    test('exibe cada alerta uma vez e limpa os meses anteriores', () async {
      final gateway = MemoryNotificationGateway();
      final sent = MemorySentAlertsStore({'2026-11:BRL:lazer:80'});
      final budgets = [usage('Lazer', 90000, 80000)];
      final c = controller(gateway: gateway, budgets: budgets, sent: sent);
      await c.start();
      expect(
          gateway.alerts.map((a) => a.$2), ['Lazer chegou a 88% do orçamento']);
      expect(sent.keys, {'2026-12:BRL:lazer:80'});
      await c.reschedule();
      expect(gateway.alerts, hasLength(1));
      budgets[0] = usage('Lazer', 90000, 95000);
      await c.reschedule();
      expect(gateway.alerts.last.$2, 'Lazer passou do limite');
      gateway.onOpen!('planning', null);
      expect(c.openRequest.value, '/planning');
      c.dispose();
    });

    test('desligado ou sem permissão não alerta; muitos viram um aviso',
        () async {
      final off = MemoryNotificationGateway();
      final c1 = controller(
          gateway: off,
          budgets: [usage('Lazer', 100, 200)],
          settings: const ReminderSettings(enabled: true, budgets: false));
      await c1.start();
      expect(off.alerts, isEmpty);
      c1.dispose();
      final blocked = MemoryNotificationGateway(granted: false);
      final c2 =
          controller(gateway: blocked, budgets: [usage('Lazer', 100, 200)]);
      await c2.start();
      expect(blocked.alerts, isEmpty);
      c2.dispose();
      final many = MemoryNotificationGateway();
      final sent = MemorySentAlertsStore();
      final c3 = controller(gateway: many, sent: sent, budgets: [
        for (final name in ['A', 'B', 'C', 'D']) usage(name, 100, 200)
      ]);
      await c3.start();
      expect(many.alerts.single.$2, '4 orçamentos pedem atenção');
      expect(sent.keys, hasLength(8));
      c3.dispose();
    });

    test('botão "Marcar como pago" efetiva, abre a central e desfaz', () async {
      final gateway = MemoryNotificationGateway();
      final settler = _FakeSettler({'transaction:rent'});
      final c =
          controller(gateway: gateway, budgets: const [], settler: settler);
      await c.start();
      gateway.onOpen!('summary|transaction:rent', settleActionId);
      expect(c.openRequest.value, '/alerts');
      await pumpEventQueue();
      expect(settler.settled.single, ('transaction:rent', now));
      expect(c.notice.value!.text, 'Aluguel marcado como pago.');
      await c.notice.value!.undo!();
      expect(settler.undone, ['transaction:rent']);
      // Tocar no corpo do aviso só abre a central.
      gateway.onOpen!('summary|transaction:rent', null);
      await pumpEventQueue();
      expect(settler.settled, hasLength(1));
      settler.pending.clear();
      gateway.onOpen!('summary|transaction:rent', settleActionId);
      await pumpEventQueue();
      expect(c.notice.value!.text, 'Esse lançamento já não está pendente.');
      expect(c.notice.value!.undo, isNull);
      c.dispose();
    });
  });

  test('efetiva pela base, recusa o que já foi efetivado e desfaz', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final accounts = SqliteAccountsRepository(db);
    Future<String> account(String name) async =>
        (await accounts.create(AccountDraft(
                name: name,
                type: AccountType.checking,
                currencyCode: 'BRL',
                initialBalanceMinor: 0,
                includeInAnalytics: true)))
            .id;
    final bank = await account('Banco'), savings = await account('Reserva');
    final transactions = SqliteTransactionsRepository(db);
    final transfers = SqliteTransfersRepository(db);
    final rent = (await transactions.create(TransactionDraft(
            description: 'Aluguel',
            type: TransactionType.expense,
            amountMinor: 180000,
            date: DateTime.utc(2026, 12, 1),
            dueDate: DateTime.utc(2026, 12, 14),
            isEffective: false,
            accountId: bank)))
        .id;
    final move = (await transfers.create(TransferDraft(
            sourceAccountId: bank,
            destinationAccountId: savings,
            amountMinor: 5000,
            date: DateTime.utc(2026, 12, 1),
            dueDate: DateTime.utc(2026, 12, 14),
            isEffective: false)))
        .id;
    final settler = DatabaseReminderSettler(db,
        transactions: () => transactions, transfers: () => transfers);
    final day = DateTime(2026, 12, 14, 9);
    expect(await settler.settle('transaction:$rent', day),
        'Aluguel marcado como pago');
    final rows = await db
        .customSelect('SELECT effective_at FROM transaction_events')
        .get();
    expect(rows.single.read<int?>('effective_at'),
        DateTime.utc(2026, 12, 14).millisecondsSinceEpoch);
    expect(await settler.settle('transaction:$rent', day), isNull);
    await settler.undo('transaction:$rent');
    expect(await settler.settle('transaction:$rent', day),
        'Aluguel marcado como pago');
    expect(await settler.settle('transfer:$move', day),
        'Transferência marcada como feita');
    expect(await settler.settle('transfer:$move', day), isNull);
  });

  test('lê os orçamentos do mês com o gasto previsto', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final bank = (await SqliteAccountsRepository(db).create(const AccountDraft(
            name: 'Banco',
            type: AccountType.checking,
            currencyCode: 'BRL',
            initialBalanceMinor: 0,
            includeInAnalytics: true)))
        .id;
    final food = (await SqliteCategoriesRepository(db).create(
            const CategoryDraft(
                name: 'Alimentação', type: CategoryType.expense)))
        .id;
    await PlanningRepository(db).saveBudget(december, food, 'BRL', 100000);
    for (final (amount, paid) in [(60000, true), (25000, false)]) {
      await SqliteTransactionsRepository(db).create(TransactionDraft(
          description: 'Mercado',
          type: TransactionType.expense,
          amountMinor: amount,
          date: DateTime.utc(2026, 12, paid ? 5 : 20),
          isEffective: paid,
          accountId: bank,
          categoryId: food));
    }
    final usages = await budgetUsageFromDatabase(db,
        clock: () => DateTime(2026, 12, 14))(december);
    expect(usages.single.name, 'Alimentação');
    expect(usages.single.limitMinor, 100000);
    expect(usages.single.spentMinor, 85000);
    expect(usages.single.warning, isTrue);
  });
}

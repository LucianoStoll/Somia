import 'dart:async';

import 'package:drift/native.dart';
import 'package:finapp/core/database/app_database.dart';
import 'package:finapp/core/theme/app_theme.dart';
import 'package:finapp/features/accounts/data/sqlite_accounts_repository.dart';
import 'package:finapp/features/accounts/domain/account.dart';
import 'package:finapp/features/cards/data/cards_repository.dart';
import 'package:finapp/features/cards/domain/credit_card.dart';
import 'package:finapp/features/notifications/data/notification_gateway.dart';
import 'package:finapp/features/notifications/data/reminder_controller.dart';
import 'package:finapp/features/notifications/data/reminder_settings_store.dart';
import 'package:finapp/features/notifications/domain/reminder_planner.dart';
import 'package:finapp/features/notifications/domain/reminder_settings.dart';
import 'package:finapp/features/notifications/presentation/notifications_panel.dart';
import 'package:finapp/features/transactions/data/sqlite_transactions_repository.dart';
import 'package:finapp/features/transactions/domain/financial_transaction.dart';
import 'package:finapp/features/transfers/data/sqlite_transfers_repository.dart';
import 'package:finapp/features/transfers/domain/transfer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 14, 7);
  final rent = DueItem(
      id: 'rent',
      kind: DueKind.expense,
      description: 'Aluguel',
      amountMinor: 180000,
      currency: 'BRL',
      date: DateTime.utc(2026, 12, 15));

  ReminderController controller(
      {MemoryReminderSettingsStore? store,
      MemoryNotificationGateway? gateway,
      List<DueItem>? items,
      void Function(DateTime)? onLoad}) {
    final list = items ?? [rent];
    return ReminderController(
        store: store ?? MemoryReminderSettingsStore(),
        gateway: gateway ?? MemoryNotificationGateway(),
        loadDue: (through) async {
          onLoad?.call(through);
          return list;
        },
        clock: () => now,
        debounce: const Duration(milliseconds: 10));
  }

  test('começa desligado e agenda ao ligar, pedindo a permissão', () async {
    final gateway = MemoryNotificationGateway(granted: false);
    final store = MemoryReminderSettingsStore();
    final c = controller(store: store, gateway: gateway);
    await c.start();
    expect(gateway.scheduled, isEmpty);
    expect(c.permission, isFalse);
    expect(
        await c.update(const ReminderSettings(enabled: true, overdue: false)),
        isTrue);
    expect(gateway.requests, 1);
    expect(c.permission, isTrue);
    expect(store.value.enabled, isTrue);
    expect(gateway.scheduled.map((r) => r.title),
        ['Amanhã vence 1 conta', 'Hoje vence 1 conta']);
    expect(c.next!.at, DateTime(2026, 12, 14, 8));
    c.dispose();
  });

  test('permissão negada mantém os lembretes desligados', () async {
    final gateway =
        MemoryNotificationGateway(granted: false, grantOnRequest: false);
    final store = MemoryReminderSettingsStore();
    final c = controller(store: store, gateway: gateway);
    await c.start();
    expect(await c.update(const ReminderSettings(enabled: true)), isFalse);
    expect(c.settings.enabled, isFalse);
    expect(store.value.enabled, isFalse);
    expect(gateway.scheduled, isEmpty);
    c.dispose();
  });

  test('alterações seguidas na base geram um único reagendamento', () async {
    var loads = 0;
    final changes = StreamController<void>.broadcast();
    final c = controller(
        store: MemoryReminderSettingsStore(
            const ReminderSettings(enabled: true, leadDays: 3)),
        onLoad: (through) {
          loads++;
          // 30 dias de janela + 3 de antecedência.
          expect(through, DateTime(2027, 1, 16));
        });
    await c.start(changes: changes.stream);
    expect(loads, 1);
    for (var i = 0; i < 5; i++) {
      changes.add(null);
    }
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(loads, 2);
    c.dispose();
    await changes.close();
  });

  test('desligar cancela os avisos; tocar num aviso pede a rota', () async {
    final gateway = MemoryNotificationGateway();
    final c = controller(
        gateway: gateway,
        store:
            MemoryReminderSettingsStore(const ReminderSettings(enabled: true)));
    await c.start();
    expect(gateway.scheduled, isNotEmpty);
    await c.update(c.settings.copyWith(enabled: false));
    expect(gateway.scheduled, isEmpty);
    expect(c.next, isNull);
    gateway.onOpen!('card:abc', null);
    expect(c.openRequest.value, '/cards?card=abc');
    gateway.onOpen!('summary', null);
    expect(c.openRequest.value, '/alerts');
    gateway.onOpen!('overdue', null);
    expect(c.openRequest.value, '/alerts');
    await c.sendTest();
    expect(gateway.shown.single.$1, 'Aviso de teste do Somia');
    c.dispose();
  });

  test('lê pendências e faturas da base pela regra do Resumo', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final bank = await SqliteAccountsRepository(db).create(const AccountDraft(
        name: 'Banco',
        type: AccountType.checking,
        currencyCode: 'BRL',
        initialBalanceMinor: 0,
        includeInAnalytics: true));
    final tx = SqliteTransactionsRepository(db);
    for (final (name, type, effective) in [
      ('Aluguel', TransactionType.expense, false),
      ('Salário', TransactionType.income, false),
      ('Pago', TransactionType.expense, true),
    ]) {
      await tx.create(TransactionDraft(
          description: name,
          type: type,
          amountMinor: 10000,
          date: DateTime.utc(2026, 12, 1),
          dueDate: DateTime.utc(2026, 12, 20),
          isEffective: effective,
          effectiveDate: effective ? DateTime.utc(2026, 12, 1) : null,
          accountId: bank.id));
    }
    final cards = CardsRepository(db);
    final card = await cards.save(CardDraft(
        name: 'Nubank', paymentAccountId: bank.id, closingDay: 25, dueDay: 5));
    await cards.createPurchase(TransactionDraft(
        description: 'Mercado',
        type: TransactionType.expense,
        amountMinor: 5000,
        date: DateTime.utc(2026, 12, 2),
        isEffective: true,
        accountId: bank.id,
        cardId: card,
        cardInvoiceMonth: DateTime.utc(2027, 1)));
    final savings = await SqliteAccountsRepository(db).create(
        const AccountDraft(
            name: 'Reserva',
            type: AccountType.savings,
            currencyCode: 'BRL',
            initialBalanceMinor: 0,
            includeInAnalytics: true));
    final transfers = SqliteTransfersRepository(db);
    await transfers.create(TransferDraft(
        sourceAccountId: bank.id,
        destinationAccountId: savings.id,
        amountMinor: 30000,
        date: DateTime.utc(2026, 12, 1),
        dueDate: DateTime.utc(2026, 12, 18),
        isEffective: false));
    await transfers.create(TransferDraft(
        description: 'Já feita',
        sourceAccountId: bank.id,
        destinationAccountId: savings.id,
        amountMinor: 1000,
        date: DateTime.utc(2026, 12, 1),
        effectiveDate: DateTime.utc(2026, 12, 1),
        isEffective: true));
    final items = await dueItemsFromDatabase(db,
        clock: () => DateTime(2026, 12, 14))(DateTime(2027, 2, 28));
    expect(items.map((i) => (i.kind, i.description, i.amountMinor)).toSet(), {
      (DueKind.expense, 'Aluguel', 10000),
      (DueKind.income, 'Salário', 10000),
      (DueKind.invoice, 'Fatura Nubank', 5000),
      (DueKind.transfer, 'Transferência Banco → Reserva', 30000),
    });
    expect(items.where((i) => i.canSettle).map((i) => i.description).toSet(),
        {'Aluguel', 'Salário', 'Transferência Banco → Reserva'});
    expect(items.firstWhere((i) => i.kind == DueKind.invoice).cardId, card);
  });

  testWidgets('tela liga os lembretes e mostra a prévia sem valores',
      (tester) async {
    final gateway = MemoryNotificationGateway(granted: false);
    final c = controller(gateway: gateway);
    await c.start();
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark.copyWith(platform: TargetPlatform.android),
        home: Scaffold(
            body: ListView(children: [NotificationsPanel(controller: c)]))));
    expect(find.text('Bloqueado nas configurações do Android'), findsOneWidget);
    expect(find.byKey(const ValueKey('reminders-test')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('reminders-enabled')));
    await tester.pumpAndSettle();
    expect(c.settings.enabled, isTrue);
    expect(find.text('Permitido nas configurações do Android'), findsOneWidget);
    expect(
        tester.widget<Text>(find.byKey(const ValueKey('reminders-next'))).data,
        'Hoje, 08:00 · Amanhã vence 1 conta');
    await tester
        .ensureVisible(find.byKey(const ValueKey('reminders-hide-values')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reminders-hide-values')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('reminders-preview')))
            .data,
        hiddenReminderBody);
    expect(gateway.scheduled.first.body, hiddenReminderBody);
    await tester.ensureVisible(find.text('3 dias antes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 dias antes'));
    await tester.pumpAndSettle();
    expect(c.settings.leadDays, 3);
    expect(tester.takeException(), isNull);
    c.dispose();
  });
}

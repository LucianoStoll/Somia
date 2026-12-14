import 'package:finapp/core/di/injection.dart';
import 'package:finapp/core/theme/app_theme.dart';
import 'package:finapp/features/dashboard/domain/entities/dashboard_summary.dart';
import 'package:finapp/features/notifications/domain/budget_alerts.dart';
import 'package:finapp/features/notifications/domain/reminder_planner.dart';
import 'package:finapp/features/notifications/presentation/alerts_bell.dart';
import 'package:finapp/features/notifications/presentation/alerts_page.dart';
import 'package:finapp/features/transactions/domain/transactions_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTransactions implements TransactionsRepository {
  final settled = <(String, DateTime?)>[];

  @override
  Future<void> setEffective(String id,
      {required bool effective, DateTime? effectiveDate}) async {
    settled.add((id, effectiveDate));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  // A efetivação no dia do vencimento usa a data real, sem perguntar.
  final today = DateUtils.dateOnly(DateTime.now());
  DateTime day(int offset) =>
      DateTime.utc(today.year, today.month, today.day + offset);
  DueItem item(String id, DueKind kind, int amount, int offset,
          {bool canSettle = true, String? card}) =>
      DueItem(
          id: id,
          kind: kind,
          description: id,
          amountMinor: amount,
          currency: 'BRL',
          date: day(offset),
          cardId: card,
          canSettle: canSettle);

  testWidgets('central separa vencidas, hoje e amanhã e efetiva no dia',
      (tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final transactions = _FakeTransactions();
    getIt.registerSingleton<TransactionsRepository>(transactions);
    addTearDown(() => getIt.unregister<TransactionsRepository>());
    var items = [
      item('Luz', DueKind.expense, 20000, -2),
      item('Aluguel', DueKind.expense, 180000, 0),
      item('Salário', DueKind.income, 650000, 0),
      item('Fatura Nubank', DueKind.invoice, 128455, 0, card: 'c1'),
      item('Academia', DueKind.expense, 9990, 1),
      item('Reserva', DueKind.transfer, 50000, 4),
    ];
    var loads = 0;
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark,
        home: AlertsPage(loader: (through) async {
          loads++;
          expect(through, DateTime(today.year, today.month, today.day + 7));
          return items;
        })));
    await tester.pumpAndSettle();
    expect(
        tester.widget<Text>(find.byKey(const ValueKey('alerts-headline'))).data,
        '3 vencem hoje · 1 vencida');
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('alerts-pay-today')))
            .data,
        '− R\$ 3.084,55');
    expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('alerts-receive-today')))
            .data,
        '+ R\$ 6.500,00');
    for (final (section, id) in [
      ('alerts-overdue', 'Luz'),
      ('alerts-today', 'Aluguel'),
      ('alerts-tomorrow', 'Academia'),
    ]) {
      expect(
          find.descendant(
              of: find.byKey(ValueKey(section)),
              matching: find.byKey(ValueKey('alert-$id'))),
          findsOneWidget);
    }
    expect(find.text('Venceu em ${_ddmm(day(-2))}'), findsOneWidget);
    // Amanhã é só lembrete: sem botão.
    expect(find.byKey(const ValueKey('alert-action-Academia')), findsNothing);
    expect(find.text('Receber'), findsOneWidget);
    expect(find.text('Pagar'), findsOneWidget);
    expect(find.byKey(const ValueKey('alerts-next-days')), findsOneWidget);

    items = items.where((i) => i.id != 'Aluguel').toList();
    await tester.tap(find.byKey(const ValueKey('alert-action-Aluguel')));
    await tester.pumpAndSettle();
    expect(transactions.settled, [('Aluguel', today)]);
    expect(loads, 2);
    expect(find.byKey(const ValueKey('alert-Aluguel')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('sem pendências mostra o estado vazio', (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: AlertsPage(loader: (_) async => const [])));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('alerts-empty')), findsOneWidget);
    expect(
        tester.widget<Text>(find.byKey(const ValueKey('alerts-headline'))).data,
        'Nada vence hoje');
  });

  testWidgets('orçamentos acima de 80% aparecem na central', (tester) async {
    BudgetUsage usage(String name, int limit, int spent) => BudgetUsage(
        categoryId: name,
        name: name,
        currency: 'BRL',
        limitMinor: limit,
        spentMinor: spent);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark,
        home: AlertsPage(
            loader: (_) async => const [],
            budgetLoader: (month) async {
              expect(month, DateTime(today.year, today.month));
              return [
                usage('Lazer', 90000, 78010),
                usage('Mercado', 100000, 10000),
                usage('Alimentação', 100000, 112000),
              ];
            })));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('alerts-empty')), findsNothing);
    final section = find.byKey(const ValueKey('alerts-budgets'));
    expect(find.descendant(of: section, matching: find.text('Mercado')),
        findsNothing);
    expect(find.text('Passou do limite em R\$ 120,00'), findsOneWidget);
    expect(find.text('Restam R\$ 119,90 até o limite'), findsOneWidget);
    // O mais estourado vem primeiro.
    expect(tester.getTopLeft(find.text('Alimentação')).dy,
        lessThan(tester.getTopLeft(find.text('Lazer')).dy));
  });

  test('sino conta o que vence hoje ou venceu, só no mês atual', () {
    final now = DateTime(2026, 12, 14, 10);
    DashboardDue due(int dayOfMonth) => DashboardDue(
        id: '$dayOfMonth',
        description: 'x',
        date: DateTime.utc(2026, 12, dayOfMonth),
        amountMinor: 100,
        kind: 'expense');
    DashboardSummary summary(DateTime month) =>
        DashboardSummary(month: month, recent: const [], currencies: [
          DashboardCurrencySummary(
              currencyCode: 'BRL',
              currentBalanceMinor: 0,
              projectedBalanceMinor: 0,
              incomeMinor: 0,
              expenseMinor: 0,
              upcoming: [due(10), due(14), due(15), due(20)])
        ]);
    expect(alertsBadgeCount(summary(DateTime(2026, 12)), now: now), 2);
    expect(alertsBadgeCount(summary(DateTime(2027, 1)), now: now), 0);
    expect(alertsBadgeCount(null, now: now), 0);
  });
}

String _ddmm(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

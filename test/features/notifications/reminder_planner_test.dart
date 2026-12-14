import 'package:finapp/features/notifications/domain/reminder_planner.dart';
import 'package:finapp/features/notifications/domain/reminder_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Os testes de resumo deixam os avisos de vencidas de fora; eles têm
  // testes próprios abaixo.
  const on = ReminderSettings(enabled: true, overdue: false);
  // Segunda, 14/12/2026, 07:00: o aviso das 8h de hoje ainda vai sair.
  final now = DateTime(2026, 12, 14, 7);
  DueItem item(String name, DueKind kind, int amount, DateTime date,
          {String currency = 'BRL', String? card}) =>
      DueItem(
          id: name,
          kind: kind,
          description: name,
          amountMinor: amount,
          currency: currency,
          date: DateTime.utc(date.year, date.month, date.day),
          cardId: card);
  final today = DateTime(2026, 12, 14), tomorrow = DateTime(2026, 12, 15);

  test('resumo do dia separa a pagar e a receber, com nomes e totais', () {
    final plan = planReminders(items: [
      item('Aluguel', DueKind.expense, 180000, today),
      item('Internet', DueKind.expense, 11990, today),
      item('Salário', DueKind.income, 650000, today),
    ], settings: on, now: now);
    final first = plan.first;
    expect(first.at, DateTime(2026, 12, 14, 8));
    expect(first.title, 'Hoje: 2 contas a pagar e 1 a receber');
    expect(first.body,
        'Aluguel, Internet e Salário\nA pagar − R\$ 1.919,90 · A receber + R\$ 6.500,00');
    expect(first.payload, 'summary');
    expect(first.id, 202612140);
  });

  test('avisa 1 dia antes e no dia; no dia mostra também o de amanhã', () {
    final plan = planReminders(items: [
      item('Academia', DueKind.expense, 9990, tomorrow),
      item('Condomínio', DueKind.expense, 64000, today),
    ], settings: on, now: now);
    expect(plan.map((p) => (p.at.day, p.title)), [
      (14, 'Hoje vence 1 conta'),
      (15, 'Hoje vence 1 conta'),
    ]);
    expect(plan.first.body.split('\n').last,
        'Amanhã vence 1 conta · A pagar − R\$ 99,90');
  });

  test('só com itens adiante, o título fala de amanhã ou de 3 dias', () {
    final tomorrowOnly = planReminders(
        items: [item('Academia', DueKind.expense, 9990, tomorrow)],
        settings: on,
        now: now);
    expect(tomorrowOnly.first.title, 'Amanhã vence 1 conta');
    final threeDays = planReminders(items: [
      item('Aluguel', DueKind.expense, 180000, DateTime(2026, 12, 17)),
      item('Luz', DueKind.expense, 20000, DateTime(2026, 12, 17)),
    ], settings: on.copyWith(leadDays: 3), now: now);
    expect(threeDays.first.at.day, 14);
    expect(threeDays.first.title, 'Em 3 dias vencem 2 contas');
    expect(threeDays.last.at.day, 17);
    expect(threeDays.last.title, 'Hoje vencem 2 contas');
  });

  test('só no dia não avisa antes', () {
    final plan = planReminders(
        items: [item('Academia', DueKind.expense, 9990, tomorrow)],
        settings: on.copyWith(leadDays: 0),
        now: now);
    expect(plan.single.at, DateTime(2026, 12, 15, 8));
  });

  test('fatura sai em aviso próprio e abre o cartão', () {
    final plan = planReminders(items: [
      item('Fatura Nubank', DueKind.invoice, 128455, tomorrow, card: 'c1'),
      item('Aluguel', DueKind.expense, 180000, tomorrow),
    ], settings: on, now: now);
    final invoices = plan.where((p) => p.payload == 'card:c1').toList();
    expect(invoices.map((p) => p.title),
        ['Fatura Nubank vence amanhã', 'Fatura Nubank vence hoje']);
    expect(invoices.first.body, 'R\$ 1.284,55 em aberto');
    expect(plan.where((p) => p.payload == 'summary').first.title,
        'Amanhã vence 1 conta');
    expect(plan.map((p) => p.id).toSet().length, plan.length);
  });

  test('ocultar valores tira nomes e valores do texto', () {
    final plan = planReminders(items: [
      item('Aluguel', DueKind.expense, 180000, today),
      item('Fatura Nubank', DueKind.invoice, 128455, today, card: 'c1'),
    ], settings: on.copyWith(hideValues: true), now: now);
    expect(plan.map((p) => p.body).toSet(), {hiddenReminderBody});
    expect(plan.first.title, 'Hoje vence 1 conta');
  });

  test('horário passado, vencidos, tipos desligados e lembretes desligados',
      () {
    final items = [
      item('Atrasada', DueKind.expense, 1000, DateTime(2026, 12, 10)),
      item('Hoje', DueKind.expense, 1000, today),
      item('Receita', DueKind.income, 1000, DateTime(2026, 12, 20)),
    ];
    final afterEight = planReminders(
        items: items, settings: on, now: DateTime(2026, 12, 14, 9));
    expect(afterEight.map((p) => p.at.day), [19, 20]);
    expect(
        planReminders(
            items: items,
            settings: on.copyWith(incomes: false),
            now: DateTime(2026, 12, 14, 9)),
        isEmpty);
    expect(
        planReminders(
            items: items, settings: const ReminderSettings(), now: now),
        isEmpty);
  });

  test('mais de três nomes resume o restante; moedas ficam separadas', () {
    final plan = planReminders(items: [
      for (final name in ['A', 'B', 'C', 'D', 'E'])
        item(name, DueKind.expense, 1000, today),
      item('Assinatura', DueKind.expense, 500, today, currency: 'USD'),
    ], settings: on, now: now);
    expect(
        plan.first.body, 'A, B, C e mais 3\nA pagar − R\$ 50,00 e − USD 5,00');
  });

  test('conta vencida gera um aviso por dia, por até 7 dias', () {
    const late = ReminderSettings(enabled: true);
    final plan = planReminders(items: [
      item('Luz', DueKind.expense, 20000, DateTime(2026, 12, 12)),
      item('Fatura Inter', DueKind.invoice, 30000, DateTime(2026, 12, 13),
          card: 'c2'),
      item('Salário', DueKind.income, 650000, DateTime(2026, 12, 12)),
    ], settings: late, now: now);
    final overdue = plan.where((p) => p.payload == 'overdue').toList();
    // A Luz venceu dia 12: avisa de 14 a 19; a fatura (dia 13), até o dia 20.
    expect(overdue.map((p) => p.at.day), [14, 15, 16, 17, 18, 19, 20]);
    expect(overdue.first.title, 'Você tem 2 contas vencidas');
    expect(overdue.first.body, 'Luz e Fatura Inter · − R\$ 500,00');
    expect(overdue.first.id, 202612149);
    expect(overdue.last.title, 'Você tem 1 conta vencida');
    expect(
        planReminders(items: [
          item('Luz', DueKind.expense, 20000, DateTime(2026, 12, 12))
        ], settings: late.copyWith(hideValues: true), now: now)
            .map((p) => p.body)
            .toSet(),
        {hiddenReminderBody});
    expect(
        planReminders(items: [
          item('Luz', DueKind.expense, 20000, DateTime(2026, 12, 12))
        ], settings: late.copyWith(overdue: false), now: now),
        isEmpty);
  });

  test('transferências agendadas entram no resumo e podem ser desligadas', () {
    final only = planReminders(items: [
      item('Reserva', DueKind.transfer, 50000, today),
    ], settings: on, now: now);
    expect(only.single.title, 'Hoje: 1 transferência agendada');
    expect(only.single.body, 'Reserva\nTransferências R\$ 500,00');
    final mixed = planReminders(items: [
      item('Aluguel', DueKind.expense, 180000, today),
      item('Reserva', DueKind.transfer, 50000, today),
    ], settings: on, now: now);
    expect(mixed.first.title, 'Hoje: 1 conta a pagar e 1 transferência');
    expect(
        planReminders(items: [
          item('Reserva', DueKind.transfer, 50000, today),
        ], settings: on.copyWith(transfers: false), now: now),
        isEmpty);
  });

  test('preferências inválidas no arquivo voltam ao padrão', () {
    final settings = ReminderSettings.fromJson(
        {'enabled': true, 'leadDays': 2, 'hour': 30, 'hideValues': 'x'});
    expect(settings.enabled, isTrue);
    expect(settings.leadDays, 1);
    expect(settings.hour, 8);
    expect(settings.hideValues, isFalse);
    expect(ReminderSettings.fromJson(settings.toJson()), settings);
  });
}

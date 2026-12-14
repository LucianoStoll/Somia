import '../../accounts/domain/money_minor.dart';
import 'reminder_settings.dart';

enum DueKind { expense, income, invoice }

/// Algo pendente com vencimento: lançamento ou fatura em aberto.
class DueItem {
  const DueItem({
    required this.id,
    required this.kind,
    required this.description,
    required this.amountMinor,
    required this.currency,
    required this.date,
    this.cardId,
  });
  final String id, description, currency;
  final DueKind kind;
  final int amountMinor;

  /// Dia do vencimento; só ano, mês e dia são considerados.
  final DateTime date;
  final String? cardId;

  DateTime get day => DateTime(date.year, date.month, date.day);
}

/// Um aviso pronto para agendar no sistema.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.at,
    required this.title,
    required this.body,
    required this.payload,
  });
  final int id;
  final DateTime at;
  final String title, body;

  /// `summary` abre o Resumo; `card:<id>` abre a fatura do cartão.
  final String payload;

  @override
  String toString() => 'PlannedReminder($id, $at, $title | $body)';
}

/// Texto usado quando "Ocultar valores nas notificações" está ligado.
const hiddenReminderBody = 'Toque para ver no Somia';

/// Monta os avisos dos próximos [days] dias.
///
/// Um resumo por dia, no horário escolhido, com os lançamentos que vencem no
/// dia e, com antecedência, os que vencem em [ReminderSettings.leadDays] dias.
/// Cada fatura de cartão sai num aviso próprio. Horários já passados e itens
/// vencidos ficam de fora. Os ids derivam da data, então um aviso já exibido
/// nunca é reutilizado por outro dia.
List<PlannedReminder> planReminders({
  required Iterable<DueItem> items,
  required ReminderSettings settings,
  required DateTime now,
  int days = 30,
}) {
  if (!settings.enabled) return const [];
  bool wanted(DueItem item) => switch (item.kind) {
        DueKind.expense => settings.expenses,
        DueKind.income => settings.incomes,
        DueKind.invoice => settings.invoices,
      };
  final byDay = <DateTime, List<DueItem>>{};
  for (final item in items.where(wanted)) {
    if (item.amountMinor <= 0) continue;
    byDay.putIfAbsent(item.day, () => []).add(item);
  }
  final lead = settings.leadDays;
  final result = <PlannedReminder>[];
  for (var offset = 0; offset < days; offset++) {
    final day = DateTime(now.year, now.month, now.day + offset);
    final at =
        DateTime(day.year, day.month, day.day, settings.hour, settings.minute);
    if (!at.isAfter(now)) continue;
    final today = byDay[day] ?? const <DueItem>[];
    final ahead = lead > 0
        ? byDay[DateTime(day.year, day.month, day.day + lead)] ??
            const <DueItem>[]
        : const <DueItem>[];
    final base = (day.year * 10000 + day.month * 100 + day.day) * 10;
    final summary = _summary(
        today.where((i) => i.kind != DueKind.invoice).toList(),
        ahead.where((i) => i.kind != DueKind.invoice).toList(),
        lead,
        settings.hideValues);
    if (summary != null) {
      result.add(PlannedReminder(
          id: base,
          at: at,
          title: summary.$1,
          body: summary.$2,
          payload: 'summary'));
    }
    var slot = 1;
    for (final (invoices, label) in [
      (today, 'hoje'),
      (ahead, _whenAhead(lead)),
    ]) {
      for (final invoice in invoices.where((i) => i.kind == DueKind.invoice)) {
        if (slot > 9) break;
        result.add(PlannedReminder(
          id: base + slot++,
          at: at,
          title: '${invoice.description} vence $label',
          body: settings.hideValues
              ? hiddenReminderBody
              : '${money(invoice.amountMinor, invoice.currency)} em aberto',
          payload:
              invoice.cardId == null ? 'summary' : 'card:${invoice.cardId}',
        ));
      }
    }
  }
  return result;
}

String _whenAhead(int lead) => lead == 1 ? 'amanhã' : 'em $lead dias';

/// Valor com separador de milhar, como no restante do app.
String money(int minor, String currency) => MoneyMinor.display(minor, currency)
    .replaceAllMapped(RegExp(r'\d{1,3}(?=(\d{3})+,)'), (m) => '${m[0]}.');

(String, String)? _summary(
    List<DueItem> today, List<DueItem> ahead, int lead, bool hide) {
  if (today.isEmpty && ahead.isEmpty) return null;
  final main = today.isNotEmpty ? today : ahead;
  final prefix = today.isNotEmpty ? 'Hoje' : _capitalize(_whenAhead(lead));
  final title = _countTitle(prefix, main);
  if (hide) return (title, hiddenReminderBody);
  final lines = [_names(main), _totals(main)];
  if (today.isNotEmpty && ahead.isNotEmpty) {
    lines.add('${_countTitle(_capitalize(_whenAhead(lead)), ahead)} · '
        '${_totals(ahead)}');
  }
  return (title, lines.join('\n'));
}

String _capitalize(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

String _countTitle(String prefix, List<DueItem> items) {
  final pay = items.where((i) => i.kind == DueKind.expense).length;
  final receive = items.where((i) => i.kind == DueKind.income).length;
  if (pay > 0 && receive > 0) {
    return '$prefix: $pay ${pay == 1 ? 'conta' : 'contas'} a pagar '
        'e $receive a receber';
  }
  if (pay > 0) {
    return pay == 1 ? '$prefix vence 1 conta' : '$prefix vencem $pay contas';
  }
  return '$prefix: $receive ${receive == 1 ? 'receita' : 'receitas'} '
      'a receber';
}

String _names(List<DueItem> items) {
  final names = items.map((i) => i.description.trim()).toList();
  if (names.length <= 3) {
    return names.length == 1
        ? names.single
        : '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';
  }
  return '${names.take(3).join(', ')} e mais ${names.length - 3}';
}

String _totals(List<DueItem> items) {
  final parts = <String>[];
  for (final (kind, label, sign) in [
    (DueKind.expense, 'A pagar', '−'),
    (DueKind.income, 'A receber', '+'),
  ]) {
    final byCurrency = <String, int>{};
    for (final item in items.where((i) => i.kind == kind)) {
      byCurrency.update(item.currency, (v) => v + item.amountMinor,
          ifAbsent: () => item.amountMinor);
    }
    if (byCurrency.isEmpty) continue;
    final values = [
      for (final entry in byCurrency.entries)
        '$sign ${money(entry.value, entry.key)}'
    ];
    parts.add('$label ${values.join(' e ')}');
  }
  return parts.join(' · ');
}

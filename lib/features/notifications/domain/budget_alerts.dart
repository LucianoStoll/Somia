import 'reminder_planner.dart';

/// Uso de um orçamento no mês: limite e gasto previsto, como no Planejamento.
class BudgetUsage {
  const BudgetUsage({
    required this.categoryId,
    required this.name,
    required this.currency,
    required this.limitMinor,
    required this.spentMinor,
  });
  final String categoryId, name, currency;
  final int limitMinor, spentMinor;

  int get percent =>
      limitMinor <= 0 ? 0 : (spentMinor * 100 / limitMinor).floor();
  bool get over => spentMinor > limitMinor;
  bool get warning => spentMinor * 100 >= limitMinor * 80;
}

/// Um alerta de orçamento pronto para exibir agora.
class BudgetAlert {
  const BudgetAlert({
    required this.id,
    required this.keys,
    required this.title,
    required this.body,
  });
  final int id;

  /// Chaves gravadas no registro para não repetir o alerta no mês.
  final List<String> keys;
  final String title, body;

  @override
  String toString() => 'BudgetAlert($id, $title | $body)';
}

const _months = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro'
];

/// Prefixo das chaves de um mês, usado também para limpar meses antigos.
String budgetMonthKey(DateTime month) =>
    '${month.year}-${month.month.toString().padLeft(2, '0')}';

/// Alertas novos do mês: ao chegar a 80% e ao passar do limite, uma vez
/// cada. Se o orçamento passa direto do limite, sai só o alerta de limite.
List<BudgetAlert> budgetAlerts({
  required Iterable<BudgetUsage> usages,
  required DateTime month,
  required Set<String> sent,
  bool hideValues = false,
}) {
  final prefix = budgetMonthKey(month);
  final monthName = _months[month.month - 1];
  final result = <BudgetAlert>[];
  for (final usage in usages) {
    if (usage.limitMinor <= 0 || !usage.warning) continue;
    final base = '$prefix:${usage.currency}:${usage.categoryId}';
    final warnKey = '$base:80', overKey = '$base:100';
    final spent = money(usage.spentMinor, usage.currency);
    final limit = money(usage.limitMinor, usage.currency);
    if (usage.over) {
      if (sent.contains(overKey)) continue;
      result.add(BudgetAlert(
        id: budgetAlertId(overKey),
        keys: [warnKey, overKey],
        title: '${usage.name} passou do limite',
        body: hideValues
            ? hiddenReminderBody
            : '$spent de $limit em $monthName · '
                '${money(usage.spentMinor - usage.limitMinor, usage.currency)} '
                'acima',
      ));
    } else if (!sent.contains(warnKey)) {
      result.add(BudgetAlert(
        id: budgetAlertId(warnKey),
        keys: [warnKey],
        title: '${usage.name} chegou a ${usage.percent}% do orçamento',
        body: hideValues
            ? hiddenReminderBody
            : '$spent de $limit em $monthName · restam '
                '${money(usage.limitMinor - usage.spentMinor, usage.currency)}',
      ));
    }
  }
  return result;
}

/// Id estável entre 100.000 e 999.999: não colide com os lembretes
/// agendados (derivados da data) nem com o aviso de teste.
int budgetAlertId(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
  }
  return 100000 + hash % 900000;
}

/// Preferências dos lembretes de vencimento deste aparelho.
///
/// Ficam fora da base financeira: não sincronizam nem entram no backup,
/// porque cada aparelho decide se quer ser avisado.
class ReminderSettings {
  const ReminderSettings({
    this.enabled = false,
    this.expenses = true,
    this.invoices = true,
    this.incomes = true,
    this.transfers = true,
    this.overdue = true,
    this.budgets = true,
    this.leadDays = 1,
    this.hour = 8,
    this.minute = 0,
    this.hideValues = false,
  });

  /// Antecedências oferecidas: só no dia, 1 dia antes ou 3 dias antes.
  static const leadOptions = [0, 1, 3];

  final bool enabled, expenses, invoices, incomes, hideValues;

  /// Transferências agendadas entram no resumo do dia.
  final bool transfers;

  /// Aviso diário de contas e faturas vencidas, por até 7 dias.
  final bool overdue;

  /// Alerta na hora ao chegar a 80% e ao passar do limite de um orçamento.
  final bool budgets;

  /// Dias de antecedência do aviso extra; 0 avisa só no dia.
  final int leadDays;
  final int hour, minute;

  ReminderSettings copyWith({
    bool? enabled,
    bool? expenses,
    bool? invoices,
    bool? incomes,
    bool? transfers,
    bool? overdue,
    bool? budgets,
    int? leadDays,
    int? hour,
    int? minute,
    bool? hideValues,
  }) =>
      ReminderSettings(
        enabled: enabled ?? this.enabled,
        expenses: expenses ?? this.expenses,
        invoices: invoices ?? this.invoices,
        incomes: incomes ?? this.incomes,
        transfers: transfers ?? this.transfers,
        overdue: overdue ?? this.overdue,
        budgets: budgets ?? this.budgets,
        leadDays: leadDays ?? this.leadDays,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
        hideValues: hideValues ?? this.hideValues,
      );

  Map<String, Object> toJson() => {
        'enabled': enabled,
        'expenses': expenses,
        'invoices': invoices,
        'incomes': incomes,
        'transfers': transfers,
        'overdue': overdue,
        'budgets': budgets,
        'leadDays': leadDays,
        'hour': hour,
        'minute': minute,
        'hideValues': hideValues,
      };

  /// Valores ausentes ou inválidos voltam ao padrão, sem perder os demais.
  factory ReminderSettings.fromJson(Map<String, dynamic> json) {
    const d = ReminderSettings();
    bool flag(String key, bool fallback) =>
        json[key] is bool ? json[key] as bool : fallback;
    int number(String key, int fallback, bool Function(int) valid) {
      final value = json[key];
      return value is int && valid(value) ? value : fallback;
    }

    return ReminderSettings(
      enabled: flag('enabled', d.enabled),
      expenses: flag('expenses', d.expenses),
      invoices: flag('invoices', d.invoices),
      incomes: flag('incomes', d.incomes),
      transfers: flag('transfers', d.transfers),
      overdue: flag('overdue', d.overdue),
      budgets: flag('budgets', d.budgets),
      leadDays: number('leadDays', d.leadDays, leadOptions.contains),
      hour: number('hour', d.hour, (v) => v >= 0 && v < 24),
      minute: number('minute', d.minute, (v) => v >= 0 && v < 60),
      hideValues: flag('hideValues', d.hideValues),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReminderSettings &&
      other.enabled == enabled &&
      other.expenses == expenses &&
      other.invoices == invoices &&
      other.incomes == incomes &&
      other.transfers == transfers &&
      other.overdue == overdue &&
      other.budgets == budgets &&
      other.leadDays == leadDays &&
      other.hour == hour &&
      other.minute == minute &&
      other.hideValues == hideValues;

  @override
  int get hashCode => Object.hash(enabled, expenses, invoices, incomes,
      transfers, overdue, budgets, leadDays, hour, minute, hideValues);
}

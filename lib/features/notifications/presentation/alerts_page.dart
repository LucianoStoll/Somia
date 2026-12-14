import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/app_database.dart';
import '../../../core/di/injection.dart';
import '../../../core/filters/reference_month.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/theme/somia_tokens.dart';
import '../../../core/widgets/effectuation_date_dialog.dart';
import '../../transactions/domain/transactions_repository.dart';
import '../../transfers/domain/transfers_repository.dart';
import '../data/reminder_controller.dart';
import '../domain/budget_alerts.dart';
import '../domain/reminder_planner.dart';

/// Central de avisos (protótipo P-60): vencidas, hoje, amanhã e o resumo
/// dos próximos dias, com efetivação direta.
class AlertsPage extends StatefulWidget {
  const AlertsPage({super.key, this.loader, this.budgetLoader, this.clock});

  /// Nos testes, uma fonte fixa; no app, a base local.
  final DueItemsLoader? loader;

  /// Orçamentos do mês; sem fonte própria nos testes, a seção não aparece.
  final BudgetUsageLoader? budgetLoader;
  final DateTime Function()? clock;

  @override
  State<AlertsPage> createState() => _AlertsPageState();
}

class _AlertsPageState extends State<AlertsPage> {
  List<DueItem>? _items;
  List<BudgetUsage> _budgets = const [];
  String? _error;
  final _busy = <String>{};

  DateTime get _now => (widget.clock ?? DateTime.now)();
  DateTime get _today => DateUtils.dateOnly(_now);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final loader = widget.loader ??
          dueItemsFromDatabase(getIt<AppDatabase>(), clock: widget.clock);
      final budgetLoader = widget.budgetLoader ??
          (widget.loader == null
              ? budgetUsageFromDatabase(getIt<AppDatabase>(),
                  clock: widget.clock)
              : null);
      final items = await loader(_today.add(const Duration(days: 7)));
      final budgets = budgetLoader == null
          ? const <BudgetUsage>[]
          : ((await budgetLoader(DateTime(_today.year, _today.month)))
              .where((b) => b.limitMinor > 0 && b.warning)
              .toList()
            ..sort((a, b) => (b.spentMinor * a.limitMinor)
                .compareTo(a.spentMinor * b.limitMinor)));
      if (mounted) {
        setState(() {
          _items = items;
          _budgets = budgets;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Não foi possível carregar.');
    }
  }

  Future<void> _settle(DueItem item) async {
    final date = await chooseEffectuationDate(context, item.day);
    if (date == null || !mounted) return;
    setState(() => _busy.add(item.id));
    try {
      if (item.kind == DueKind.transfer) {
        await getIt<TransfersRepository>()
            .setEffective(item.id, effective: true, effectiveDate: date);
      } else {
        await getIt<TransactionsRepository>()
            .setEffective(item.id, effective: true, effectiveDate: date);
      }
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Não foi possível efetivar. Abra o lançamento para '
                'conferir seus vínculos e pagamentos.')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(item.id));
    }
  }

  void _open(DueItem item) {
    referenceMonth.select(item.day);
    context.go(switch (item.kind) {
      DueKind.invoice => '${AppRoutes.cardsPath}?card=${item.cardId}'
          '&month=${item.date.year}-${item.date.month.toString().padLeft(2, '0')}-01',
      DueKind.transfer => AppRoutes.transfersPath,
      DueKind.income => AppRoutes.incomePath,
      DueKind.expense => AppRoutes.expensesPath,
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(
            onPressed: () => context.canPop()
                ? context.pop()
                : context.go(AppRoutes.dashboardPath)),
        title: const Text('Avisos'),
        actions: [
          if (getIt.isRegistered<ReminderController>())
            IconButton(
              key: const ValueKey('alerts-settings'),
              tooltip: 'Configurar notificações',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () =>
                  context.go('${AppRoutes.settingsPath}?section=notifications'),
            ),
        ],
      ),
      body: _error != null
          ? Center(child: Text(_error!))
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                        children: _content(items),
                      ),
                    ),
                  ),
                ),
    );
  }

  List<Widget> _content(List<DueItem> items) {
    final today = _today, tomorrow = today.add(const Duration(days: 1));
    final week = today.add(const Duration(days: 8));
    final overdue = items.where((i) => i.day.isBefore(today)).toList();
    final todays = items.where((i) => i.day == today).toList();
    final tomorrows = items.where((i) => i.day == tomorrow).toList();
    final later = items
        .where((i) => i.day.isAfter(tomorrow) && i.day.isBefore(week))
        .toList();
    final t = context.somia;
    return [
      _Hero(today: today, todays: todays, overdue: overdue.length),
      if (overdue.isEmpty &&
          todays.isEmpty &&
          tomorrows.isEmpty &&
          _budgets.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 24, 8, 0),
          child: Text('Tudo em dia. Nada vencido nem vencendo até amanhã.',
              key: const ValueKey('alerts-empty'),
              style: TextStyle(color: t.muted)),
        ),
      if (overdue.isNotEmpty)
        _Section(
          key: const ValueKey('alerts-overdue'),
          title: 'Vencidas',
          color: t.expense,
          trailing: _signedTotal(overdue),
          border: t.expense.withValues(alpha: .35),
          children: [for (final i in overdue) _row(i, overdue: true)],
        ),
      if (todays.isNotEmpty)
        _Section(
            key: const ValueKey('alerts-today'),
            title: 'Hoje',
            children: [for (final i in todays) _row(i)]),
      if (tomorrows.isNotEmpty)
        _Section(
            key: const ValueKey('alerts-tomorrow'),
            title: 'Amanhã',
            children: [for (final i in tomorrows) _row(i, action: false)]),
      if (_budgets.isNotEmpty)
        _Section(
          key: const ValueKey('alerts-budgets'),
          title: 'Orçamentos de ${_Hero._months[today.month - 1]}',
          children: [for (final b in _budgets) _budgetRow(b)],
        ),
      if (later.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Material(
            color: t.surface,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
                side:
                    t.isDark ? BorderSide.none : BorderSide(color: t.outline)),
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              key: const ValueKey('alerts-next-days'),
              minTileHeight: 60,
              title: const Text('Próximos 7 dias',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${later.length} '
                  '${later.length == 1 ? 'lançamento' : 'lançamentos'} · '
                  '${_totals(later)}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go(AppRoutes.transactionsPath),
            ),
          ),
        ),
    ];
  }

  String _signedTotal(List<DueItem> items) {
    final byCurrency = <String, int>{};
    for (final i in items) {
      final value = i.kind == DueKind.income
          ? i.amountMinor
          : i.kind == DueKind.transfer
              ? 0
              : -i.amountMinor;
      byCurrency.update(i.currency, (v) => v + value, ifAbsent: () => value);
    }
    return byCurrency.entries
        .map(
            (e) => '${e.value < 0 ? '− ' : '+ '}${money(e.value.abs(), e.key)}')
        .join(' · ');
  }

  String _totals(List<DueItem> items) {
    final pay = items
        .where((i) => i.kind == DueKind.expense || i.kind == DueKind.invoice);
    final receive = items.where((i) => i.kind == DueKind.income);
    String sum(Iterable<DueItem> list, String sign) {
      final byCurrency = <String, int>{};
      for (final i in list) {
        byCurrency.update(i.currency, (v) => v + i.amountMinor,
            ifAbsent: () => i.amountMinor);
      }
      return byCurrency.entries
          .map((e) => '$sign ${money(e.value, e.key)}')
          .join(' e ');
    }

    return [
      if (pay.isNotEmpty) sum(pay, '−'),
      if (receive.isNotEmpty) sum(receive, '+'),
      if (pay.isEmpty && receive.isEmpty) 'só transferências',
    ].join(' · ');
  }

  Widget _budgetRow(BudgetUsage budget) {
    final t = context.somia;
    final color = budget.over ? t.expense : t.accent;
    final ratio = (budget.spentMinor / budget.limitMinor).clamp(0.0, 1.0);
    return InkWell(
      key: ValueKey('alert-budget-${budget.currency}-${budget.categoryId}'),
      onTap: () => context.go(AppRoutes.planningPath),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(budget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w600)),
            ),
            Text('${budget.percent}%',
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: budget.over ? t.expense : t.ink)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              color: color,
              backgroundColor: t.outline,
            ),
          ),
          const SizedBox(height: 8),
          Text(
              budget.over
                  ? 'Passou do limite em '
                      '${money(budget.spentMinor - budget.limitMinor, budget.currency)}'
                  : 'Restam '
                      '${money(budget.limitMinor - budget.spentMinor, budget.currency)}'
                      ' até o limite',
              style: TextStyle(
                  fontSize: 12, color: budget.over ? t.expense : t.muted)),
        ]),
      ),
    );
  }

  Widget _row(DueItem item, {bool overdue = false, bool action = true}) {
    final t = context.somia;
    final (icon, color) = switch (item.kind) {
      DueKind.expense => (Icons.arrow_downward, t.expense),
      DueKind.income => (Icons.arrow_upward, t.income),
      DueKind.invoice => (Icons.credit_card, t.transfer),
      DueKind.transfer => (Icons.swap_horiz, t.transfer),
    };
    final date = '${item.day.day.toString().padLeft(2, '0')}/'
        '${item.day.month.toString().padLeft(2, '0')}';
    final subtitle = overdue
        ? 'Venceu em $date'
        : switch (item.kind) {
            DueKind.expense => 'Despesa',
            DueKind.income => 'Receita',
            DueKind.invoice => 'Fatura em aberto',
            DueKind.transfer => 'Transferência agendada',
          };
    final sign = switch (item.kind) {
      DueKind.income => '+ ',
      DueKind.transfer => '',
      _ => '− ',
    };
    final label = switch (item.kind) {
      DueKind.invoice => 'Pagar',
      DueKind.income => 'Receber',
      _ => 'Efetivar',
    };
    final canAct = action && (item.kind == DueKind.invoice || item.canSettle);
    final busy = _busy.contains(item.id);
    return InkWell(
      key: ValueKey('alert-${item.id}'),
      onTap: () => _open(item),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: (overdue ? t.expense : color).withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(12)),
              child: Icon(overdue ? Icons.warning_amber_rounded : icon,
                  size: 20, color: overdue ? t.expense : color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: TextStyle(
                            fontSize: 12,
                            color: overdue ? t.expense : t.muted)),
                  ]),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('$sign${money(item.amountMinor, item.currency)}',
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color:
                              item.kind == DueKind.income ? t.income : t.ink)),
                ),
                if (canAct) ...[
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 32,
                    child: OutlinedButton(
                      key: ValueKey('alert-action-${item.id}'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        foregroundColor: t.accent,
                        side: BorderSide(color: t.accent),
                        textStyle: Theme.of(context)
                            .textTheme
                            .labelLarge
                            ?.copyWith(
                                fontSize: 12, fontWeight: FontWeight.w700),
                      ),
                      onPressed: busy
                          ? null
                          : item.kind == DueKind.invoice
                              ? () => _open(item)
                              : () => _settle(item),
                      child: Text(label),
                    ),
                  ),
                ],
              ],
            ),
          ]),
        ),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero(
      {required this.today, required this.todays, required this.overdue});
  final DateTime today;
  final List<DueItem> todays;
  final int overdue;

  static const _months = [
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

  String _sum(Iterable<DueItem> list, String sign) {
    final byCurrency = <String, int>{};
    for (final i in list) {
      byCurrency.update(i.currency, (v) => v + i.amountMinor,
          ifAbsent: () => i.amountMinor);
    }
    if (byCurrency.isEmpty) return '$sign ${money(0, 'BRL')}';
    return byCurrency.entries
        .map((e) => '$sign ${money(e.value, e.key)}')
        .join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    final count = todays.where((i) => i.kind != DueKind.transfer).length;
    final parts = [
      count == 0
          ? 'Nada vence hoje'
          : count == 1
              ? '1 vence hoje'
              : '$count vencem hoje',
      if (overdue > 0) overdue == 1 ? '1 vencida' : '$overdue vencidas',
    ];
    Widget tile(String label, String value, Color color, Key key) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
                border: Border.all(color: t.outline),
                borderRadius: BorderRadius.circular(14)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: t.muted)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    key: key,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: color)),
              ),
            ]),
          ),
        );
    return Material(
      color: t.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: t.isDark ? BorderSide.none : BorderSide(color: t.outline)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Hoje, ${today.day} de ${_months[today.month - 1]}',
              style: TextStyle(fontSize: 14, color: t.muted)),
          const SizedBox(height: 6),
          Text(parts.join(' · '),
              key: const ValueKey('alerts-headline'),
              style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4)),
          const SizedBox(height: 12),
          Row(children: [
            tile(
                'A pagar hoje',
                _sum(
                    todays.where((i) =>
                        i.kind == DueKind.expense || i.kind == DueKind.invoice),
                    '−'),
                t.ink,
                const ValueKey('alerts-pay-today')),
            const SizedBox(width: 10),
            tile(
                'A receber hoje',
                _sum(todays.where((i) => i.kind == DueKind.income), '+'),
                t.income,
                const ValueKey('alerts-receive-today')),
          ]),
        ]),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    super.key,
    required this.title,
    required this.children,
    this.color,
    this.trailing,
    this.border,
  });
  final String title;
  final List<Widget> children;
  final Color? color, border;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) rows.add(Divider(height: 1, color: t.outline));
      rows.add(children[i]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 24, 8, 10),
        child: Row(children: [
          Expanded(
            child: Text(title,
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w700, color: color)),
          ),
          if (trailing != null)
            Text(trailing!, style: TextStyle(fontSize: 13, color: t.muted)),
        ]),
      ),
      Material(
        color: t.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: border != null
                ? BorderSide(color: border!)
                : t.isDark
                    ? BorderSide.none
                    : BorderSide(color: t.outline)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: rows),
      ),
    ]);
  }
}

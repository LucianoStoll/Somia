import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'planning_widgets.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/month_selector.dart';
import '../../../core/widgets/module_surface.dart';
import '../../accounts/domain/account.dart';
import '../../accounts/domain/money_minor.dart';
import '../../categories/domain/category.dart';
import '../../categories/presentation/category_visuals.dart';
import '../domain/planning.dart';
import 'planning_entries_sheet.dart';
import 'planning_comparison_panel.dart';
import 'planning_indicators.dart';

String _money(int amount, String code) => MoneyMinor.display(amount, code)
    .replaceAllMapped(RegExp(r'\d{1,3}(?=(\d{3})+,)'), (m) => '${m[0]}.');

class PlanningOverview extends StatefulWidget {
  const PlanningOverview(
      {super.key,
      required this.month,
      required this.accounts,
      required this.categories,
      required this.spending,
      required this.budgets,
      required this.onRefresh,
      this.loadEntries,
      this.previousSpending = const []});
  final DateTime month;
  final List<Account> accounts;
  final List<FinanceCategory> categories;
  final List<MonthlySpend> spending;
  final List<MonthlySpend> previousSpending;
  final List<BudgetLimit> budgets;
  final Future<void> Function() onRefresh;
  final PlanningEntriesLoader? loadEntries;
  @override
  State<PlanningOverview> createState() => _PlanningOverviewState();
}

class _PlanningOverviewState extends State<PlanningOverview> {
  String? currency;
  String type = 'expense';

  bool showAccounts = false;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    final codes = <String>{
      ...widget.accounts.map((a) => a.currencyCode),
      ...widget.spending.map((s) => s.currency),
      ...widget.budgets.map((b) => b.currency),
    }.toList()
      ..sort();
    final code = codes.contains(currency)
        ? currency!
        : codes.contains('BRL')
            ? 'BRL'
            : codes.firstOrNull ?? 'BRL';
    final accounts = widget.accounts
        .where((a) => a.currencyCode == code && a.includeInBalance)
        .toList();
    final rows = widget.spending.where((s) => s.currency == code).toList();
    final income = rows
        .where((s) => s.type == 'income')
        .fold<int>(0, (sum, s) => sum + s.projected);
    final expense = rows
        .where((s) => s.type == 'expense')
        .fold<int>(0, (sum, s) => sum + s.projected);
    final total =
        accounts.fold<int>(0, (sum, a) => sum + a.projectedBalanceMinor);
    final warnings = widget.budgets
        .where((b) => b.currency == code && b.projected * 100 >= b.amount * 80)
        .toList()
      ..sort((a, b) {
        final ratio =
            (b.projected * a.amount).compareTo(a.projected * b.amount);
        return ratio != 0 ? ratio : a.name.compareTo(b.name);
      });
    final lastDay = DateTime(widget.month.year, widget.month.month + 1, 0);
    Widget tile(String label, String value, Color color) => Expanded(
          child: Material(
            color: t.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(SomiaRadius.md),
              side: t.isDark ? BorderSide.none : BorderSide(color: t.outline),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: PlanningFigure(
                  label: label, value: value, color: color, size: 17),
            ),
          ),
        );
    return RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: ListView(
            key: const PageStorageKey('planning-overview'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              if (codes.length > 1)
                Wrap(spacing: 8, children: [
                  for (final value in codes)
                    ChoiceChip(
                        label: Text(value),
                        selected: value == code,
                        onSelected: (_) => setState(() => currency = value)),
                ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          'Saldo previsto em ${monthNames[widget.month.month - 1].toLowerCase()}',
                          style: TextStyle(fontSize: 14, color: t.muted)),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(_money(total, code),
                            key: const ValueKey('planning-forecast-total'),
                            style: TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1,
                                color: total < 0 ? t.expense : t.ink)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                          'Contas até ${lastDay.day}/${widget.month.month}/${widget.month.year}',
                          style: TextStyle(fontSize: 13, color: t.muted)),
                    ]),
              ),
              const SizedBox(height: 12),
              PlanningSection(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  InkWell(
                    onTap: () => setState(() => showAccounts = !showAccounts),
                    child: SizedBox(
                      height: 48,
                      child: Row(children: [
                        Expanded(
                            child: Text('Ver contas (${accounts.length})',
                                style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600))),
                        Icon(
                            showAccounts
                                ? Icons.expand_less
                                : Icons.expand_more,
                            color: t.muted),
                      ]),
                    ),
                  ),
                  if (showAccounts) ...[
                    if (accounts.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text('Nenhuma conta incluída no saldo.',
                            style: TextStyle(color: t.muted)),
                      ),
                    for (final a in accounts)
                      Container(
                        decoration: BoxDecoration(
                            border: Border(top: BorderSide(color: t.outline))),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Row(children: [
                          Expanded(
                              child: Text(a.name,
                                  style: const TextStyle(fontSize: 14))),
                          Text(_money(a.projectedBalanceMinor, code),
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Row(children: [
                tile('Receitas previstas', '+ ${_money(income, code)}',
                    t.income),
                const SizedBox(width: 10),
                tile('Despesas previstas', '− ${_money(expense, code)}', t.ink),
              ]),
              const SizedBox(height: 14),
              PlanningSection(
                title: 'Por categoria',
                trailing: PlanningPills<String>(
                    options: const [
                      ('expense', 'Despesas'),
                      ('income', 'Receitas')
                    ],
                    selected: type,
                    onChanged: (value) => setState(() => type = value)),
                children: [
                  const SizedBox(height: 16),
                  PlanningCategoryChart(
                      month: widget.month,
                      previousSpending: widget.previousSpending,
                      spending: rows.where((s) => s.type == type).toList(),
                      onSubcategory: widget.loadEntries == null
                          ? null
                          : (id, name) {
                              final month = widget.month;
                              final selectedType = type;
                              final loader = widget.loadEntries!;
                              showModalBottomSheet<void>(
                                  context: context,
                                  isScrollControlled: true,
                                  useSafeArea: true,
                                  builder: (_) => PlanningEntriesSheet(
                                      title: name,
                                      month: month,
                                      currency: code,
                                      type: selectedType,
                                      load: () => loader(
                                          month, selectedType, code, id)));
                            },
                      categories: widget.categories,
                      currency: code,
                      label: type == 'income' ? 'Receitas' : 'Despesas'),
                ],
              ),
              const SizedBox(height: 14),
              PlanningSection(
                title: 'Atenção aos limites',
                trailing: TextButton(
                    onPressed: () =>
                        DefaultTabController.of(context).animateTo(1),
                    child: const Text('Ver todos')),
                children: [
                  if (warnings.isEmpty)
                    Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('Nenhum limite em atenção neste mês.',
                            style: TextStyle(color: t.muted))),
                  for (var i = 0; i < math.min(3, warnings.length); i++)
                    Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: _BudgetWarning(budget: warnings[i]),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              PlanningIndicators(
                  month: widget.month,
                  currency: code,
                  spending: widget.spending),
              const SizedBox(height: 14),
              _MonthComparison(
                month: widget.month,
                currency: code,
                current: rows.where((s) => s.type == 'expense').toList(),
                previous: widget.previousSpending
                    .where((s) => s.currency == code && s.type == 'expense')
                    .toList(),
                categories: widget.categories,
              ),
            ]));
  }
}

class _BudgetWarning extends StatelessWidget {
  const _BudgetWarning({required this.budget});
  final BudgetLimit budget;
  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    final b = budget;
    final over = b.projected > b.amount;
    final left = b.amount - b.projected;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
            child: Text(b.name,
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600))),
        const SizedBox(width: 8),
        Text('${b.amount <= 0 ? 0 : (b.projected * 100 / b.amount).round()}%',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ]),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
            value: b.amount <= 0 ? 0 : (b.projected / b.amount).clamp(0.0, 1.0),
            color: over ? t.expense : t.accent,
            backgroundColor: t.outline,
            minHeight: 8),
      ),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: Text(
              'Previsto ${_money(b.projected, b.currency)} de ${_money(b.amount, b.currency)}',
              style: TextStyle(fontSize: 12, color: t.muted)),
        ),
        Text(
            left < 0
                ? 'Excedido em ${_money(-left, b.currency)}'
                : 'Resta ${_money(left, b.currency)}',
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: left < 0 ? t.expense : t.ink)),
      ]),
    ]);
  }
}

/// Comparação do previsto de despesas com o mês anterior, por categoria.
class _MonthComparison extends StatelessWidget {
  const _MonthComparison(
      {required this.month,
      required this.currency,
      required this.current,
      required this.previous,
      required this.categories});
  final DateTime month;
  final String currency;
  final List<MonthlySpend> current, previous;
  final List<FinanceCategory> categories;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    Map<String?, int> group(List<MonthlySpend> rows) {
      final map = <String?, int>{};
      for (final r in rows) {
        map.update(r.parentId ?? r.categoryId, (v) => v + r.projected,
            ifAbsent: () => r.projected);
      }
      return map;
    }

    final now = group(current), before = group(previous);
    final totalNow = now.values.fold<int>(0, (s, v) => s + v);
    final totalBefore = before.values.fold<int>(0, (s, v) => s + v);
    if (totalNow == 0 && totalBefore == 0) return const SizedBox.shrink();
    final diff = totalNow - totalBefore;
    final changes = {...now.keys, ...before.keys}
        .map((id) => (id, before[id] ?? 0, now[id] ?? 0))
        .where((c) => c.$2 != c.$3)
        .toList()
      ..sort((a, b) => (b.$3 - b.$2).abs().compareTo((a.$3 - a.$2).abs()));
    final previousMonth = DateTime(month.year, month.month - 1);
    final percent = totalBefore > 0 ? diff * 100 / totalBefore : null;
    return PlanningSection(
      key: const ValueKey('planning-month-comparison'),
      title: 'Comparação do previsto',
      children: [
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(
            child: Text(
                'Despesas contra ${monthNames[previousMonth.month - 1].toLowerCase()}',
                style: TextStyle(fontSize: 13, color: t.muted)),
          ),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text.rich(TextSpan(children: [
                TextSpan(
                    text: diff == 0
                        ? 'Sem variação'
                        : '${diff > 0 ? '+ ' : '− '}${_money(diff.abs(), currency)}',
                    style: const TextStyle(
                        fontSize: 17, fontWeight: FontWeight.w800)),
                if (percent != null && diff != 0)
                  TextSpan(
                      text:
                          ' (${percent > 0 ? '+' : ''}${percent.toStringAsFixed(1).replaceAll('.', ',')}%)',
                      style: TextStyle(
                          fontSize: 13,
                          color: t.muted,
                          fontWeight: FontWeight.w600)),
              ])),
            ),
          ),
        ]),
        if (changes.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 14, 0, 4),
            child: Text('Maiores mudanças',
                style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w600, color: t.muted)),
          ),
          for (final (id, was, isNow) in changes.take(3))
            Container(
              decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: t.outline))),
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(children: [
                Expanded(
                  child: Text(
                      categories.where((c) => c.id == id).firstOrNull?.name ??
                          'Sem categoria',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(_money(was, currency),
                          style: TextStyle(fontSize: 14, color: t.muted)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child:
                            Icon(Icons.arrow_forward, size: 14, color: t.muted),
                      ),
                      Text(_money(isNow, currency),
                          style: const TextStyle(
                              fontSize: 14, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ),
              ]),
            ),
        ],
      ],
    );
  }
}

class PlanningCategoryChart extends StatelessWidget {
  const PlanningCategoryChart(
      {super.key,
      required this.spending,
      required this.categories,
      required this.currency,
      required this.label,
      this.onSubcategory,
      this.month,
      this.previousSpending = const []});
  final List<MonthlySpend> spending;
  final List<FinanceCategory> categories;
  final String currency, label;
  final DateTime? month;
  final List<MonthlySpend> previousSpending;
  final void Function(String? id, String name)? onSubcategory;

  @override
  Widget build(BuildContext context) {
    final grouped = <String?, int>{};
    for (final row in spending) {
      final key = row.parentId ?? row.categoryId;
      grouped.update(key, (sum) => sum + row.projected,
          ifAbsent: () => row.projected);
    }
    // Cores da paleta do Somia pela ordem de valor, como no Resumo.
    final palette = context.somia.categories;
    final sortedEntries = grouped.entries.where((e) => e.value != 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final all = [
      for (final (i, entry) in sortedEntries.indexed)
        _CategorySlice(
            categories.where((c) => c.id == entry.key).firstOrNull?.name ??
                'Sem categoria',
            entry.value,
            entry.key == null
                ? context.somia.muted
                : palette[i % palette.length],
            categoryId: entry.key),
    ];
    final positive = all.where((s) => s.amount > 0).toList();
    final credits = all.where((s) => s.amount < 0).toList();
    final total = positive.fold<int>(0, (sum, s) => sum + s.amount);
    final slices = positive.length <= 6
        ? positive
        : [
            ...positive.take(5),
            _CategorySlice(
                'Outras',
                positive.skip(3).fold<int>(0, (sum, s) => sum + s.amount),
                SomiaColors.muted,
                isOther: true),
          ];
    if (all.isEmpty) {
      return Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(
              'Nenhuma ${label == 'Receitas' ? 'receita' : 'despesa'} neste mês.',
              style: TextStyle(color: SomiaColors.muted)));
    }
    void subcategories(_CategorySlice selected) {
      final amounts = <String?, int>{};
      for (final row in spending.where((r) =>
          r.currency == currency &&
          (r.parentId ?? r.categoryId) == selected.categoryId)) {
        amounts.update(row.categoryId, (sum) => sum + row.projected,
            ifAbsent: () => row.projected);
      }
      final parts = amounts.entries.where((e) => e.value != 0).map((entry) {
        final category = categories.where((c) => c.id == entry.key).firstOrNull;
        return _CategorySlice(
            entry.key == selected.categoryId
                ? 'Sem subcategoria'
                : category?.name ?? 'Subcategoria indisponível',
            entry.value,
            category == null ? selected.color : categoryDisplayColor(category),
            categoryId: entry.key);
      }).toList()
        ..sort((a, b) => b.amount.compareTo(a.amount));
      showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (sheet) => SingleChildScrollView(
              key: const ValueKey('planning-subcategories'),
              padding: const EdgeInsets.all(20),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(selected.name,
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 4),
                    Text('$label · Previsto no mês',
                        style: TextStyle(color: SomiaColors.muted)),
                    if (month == null)
                      ModuleValueRow(
                          label: 'Total da categoria',
                          value: _money(selected.amount, currency))
                    else
                      PlanningComparisonPanel(
                          month: month!,
                          currency: currency,
                          type: label == 'Receitas' ? 'income' : 'expense',
                          categoryId: selected.categoryId,
                          current: spending,
                          previous: previousSpending,
                          categories: categories),
                    const Divider(),
                    if (parts.isEmpty)
                      const Text('Sem valores em subcategorias neste mês.'),
                    for (final part in parts)
                      ListTile(
                          key: ValueKey(
                              'planning-subcategory-${part.categoryId}'),
                          contentPadding: EdgeInsets.zero,
                          onTap: onSubcategory == null
                              ? null
                              : () =>
                                  onSubcategory!(part.categoryId, part.name),
                          trailing: onSubcategory == null
                              ? null
                              : const Icon(Icons.chevron_right),
                          title: Text(part.name,
                              style: TextStyle(color: part.color)),
                          subtitle: Text(_money(part.amount, currency))),
                    TextButton(
                        onPressed: () => Navigator.pop(sheet),
                        child: const Text('Fechar')),
                  ])));
    }

    void details([List<_CategorySlice>? selection]) {
      final items = selection ?? all;
      showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (sheet) => SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('$label por categoria',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    for (final item in items)
                      ListTile(
                          key: ValueKey(
                              'planning-category-detail-${item.categoryId}'),
                          contentPadding: EdgeInsets.zero,
                          title: Text(item.name,
                              style: TextStyle(color: item.color)),
                          subtitle: Text(_money(item.amount, currency)),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => subcategories(item)),
                    TextButton(
                        onPressed: () => Navigator.pop(sheet),
                        child: const Text('Fechar')),
                  ])));
    }

    Widget categoryRow(_CategorySlice item) => InkWell(
        key: ValueKey(
            'planning-category-${item.isOther ? 'other' : item.categoryId}'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => item.isOther
            ? details(positive.skip(5).toList())
            : subcategories(item),
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Container(
                  width: 10,
                  height: 10,
                  decoration:
                      BoxDecoration(color: item.color, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Expanded(
                  child: Text(item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w500))),
              const SizedBox(width: 6),
              Text(
                  total <= 0
                      ? _money(item.amount, currency)
                      : '${(item.amount * 100 / total).round()}%',
                  style: TextStyle(fontSize: 13, color: context.somia.muted)),
            ])));

    final legend = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final item in slices) categoryRow(item)]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (total > 0)
        LayoutBuilder(builder: (context, box) {
          final side = box.maxWidth >= 320 &&
              MediaQuery.textScalerOf(context).scale(12) <= 15;
          final diameter = side ? 140.0 : 176.0;
          final chart = Semantics(
              label: '$label: ${_money(total, currency)}',
              child: SizedBox(
                  width: diameter,
                  height: diameter,
                  child: CustomPaint(
                      painter: _CategoryRing(slices, total),
                      child: Center(
                          child: SizedBox(
                              width: diameter * .62,
                              child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text('Previsto no mês',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            fontSize: 11,
                                            color: context.somia.muted)),
                                    const SizedBox(height: 4),
                                    FittedBox(
                                        child: Text(_money(total, currency),
                                            style: const TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w800))),
                                  ]))))));
          return side
              ? Row(children: [
                  chart,
                  const SizedBox(width: 14),
                  Expanded(child: legend)
                ])
              : Column(children: [chart, const SizedBox(height: 12), legend]);
        }),
      if (credits.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final item in credits) categoryRow(item),
      ],
      Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.only(top: 12),
        decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.somia.outline))),
        child: Row(children: [
          Expanded(
            child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: 'Total líquido ',
                      style: TextStyle(color: context.somia.muted)),
                  TextSpan(
                      text: _money(all.fold<int>(0, (sum, s) => sum + s.amount),
                          currency),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                style: const TextStyle(fontSize: 13)),
          ),
          OutlinedButton(
              onPressed: () => details(), child: const Text('Ver categorias')),
        ]),
      ),
    ]);
  }
}

class _CategorySlice {
  const _CategorySlice(this.name, this.amount, this.color,
      {this.categoryId, this.isOther = false});
  final String? categoryId;
  final bool isOther;
  final String name;
  final int amount;
  final Color color;
}

class _CategoryRing extends CustomPainter {
  const _CategoryRing(this.slices, this.total);
  final List<_CategorySlice> slices;
  final int total;
  @override
  void paint(Canvas canvas, Size size) {
    if (total <= 0) return;
    final stroke = size.width * .16;
    final rect = Rect.fromLTWH(
        stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    var start = -math.pi / 2;
    for (final s in slices) {
      final angle = s.amount * math.pi * 2 / total;
      canvas.drawArc(
          rect,
          start,
          angle,
          false,
          Paint()
            ..color = s.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = stroke);
      start += angle;
    }
  }

  @override
  bool shouldRepaint(covariant _CategoryRing oldDelegate) =>
      slices != oldDelegate.slices || total != oldDelegate.total;
}

import '../../../core/widgets/module_surface.dart';
import 'planning_overview.dart';
import 'planning_widgets.dart';
import '../../../core/theme/app_theme.dart';
import '../../categories/presentation/category_visuals.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../../core/database/app_database.dart';
import '../../../core/di/injection.dart';
import '../../../core/filters/reference_month.dart';
import '../../../core/routing/somia_shell.dart';
import '../../../core/widgets/month_selector.dart';
import '../../../core/widgets/monetary_calculator.dart';
import '../../../core/widgets/movement_form_frame.dart';
import '../../../core/widgets/unsaved_changes_guard.dart';
import '../../accounts/domain/account.dart';
import '../../accounts/domain/accounts_repository.dart';
import '../../accounts/domain/money_minor.dart';
import '../../categories/domain/category.dart';
import '../../categories/domain/categories_repository.dart';
import '../data/planning_repository.dart';
import '../domain/planning.dart';

class PlanningPage extends StatefulWidget {
  const PlanningPage({super.key});
  @override
  State<PlanningPage> createState() => _PlanningPageState();
}

class _PlanningPageState extends State<PlanningPage> {
  final repo = getIt<PlanningRepository>();
  List<BudgetLimit> budgets = [];
  List<PlanningGoal> goals = [];
  List<MonthlySpend> spending = [];
  List<MonthlySpend> previousSpending = [];
  List<Account> forecast = [];
  List<FinanceCategory> categories = [];
  bool loading = true, busy = false;
  Object? error;
  int generation = 0;
  StreamSubscription<void>? subscription;
  @override
  void initState() {
    super.initState();
    referenceMonth.addListener(load);
    if (getIt.isRegistered<AppDatabase>()) {
      subscription =
          getIt<AppDatabase>().financialChanges.listen((_) => load());
    }
    load();
  }

  @override
  void dispose() {
    referenceMonth.removeListener(load);
    subscription?.cancel();
    super.dispose();
  }

  Future<void> load() async {
    final request = ++generation, period = referenceMonth.value;
    if (mounted) setState(() => loading = true);
    try {
      final b = await repo.budgets(period),
          g = await repo.goals(),
          s = await repo.spending(period),
          previous =
              await repo.spending(DateTime(period.year, period.month - 1)),
          a = await repo.forecastAccounts(period),
          c = await getIt<CategoriesRepository>().list();
      if (mounted && request == generation) {
        setState(() {
          budgets = b;
          goals = g;
          spending = s;
          previousSpending = previous;
          forecast = a;
          categories = c;
          loading = false;
          error = null;
        });
      }
    } catch (e) {
      if (mounted && request == generation) {
        setState(() {
          error = e;
          loading = false;
        });
      }
    }
  }

  Future<void> act(Future<void> Function() action) async {
    if (busy) {
      return;
    }
    setState(() => busy = true);
    try {
      await action();
      await load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e is FormatException ? e.message : '$e')));
      }
    } finally {
      if (mounted) {
        setState(() => busy = false);
      }
    }
  }

  Future<bool> confirm(String text) async =>
      await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
                  title: const Text('Confirmar exclusão'),
                  content: Text(text),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancelar')),
                    FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Excluir'))
                  ])) ??
      false;
  Future<void> budgetForm([BudgetLimit? current]) async {
    final period = referenceMonth.value;
    final categories = await getIt<CategoriesRepository>().list();
    final accounts = await getIt<AccountsRepository>().list();
    if (!mounted) {
      return;
    }
    final draft = await showMovementForm<(String, String, int)>(
        context,
        (_) => BudgetForm(
            categories: categories,
            currencies: {'BRL', ...accounts.map((a) => a.currencyCode)},
            current: current,
            period: period));
    if (draft != null) {
      await act(() => repo.saveBudget(period, draft.$1, draft.$2, draft.$3,
          id: current?.id));
    }
  }

  Future<void> goalForm(String kind, [PlanningGoal? current]) async {
    final accounts = await getIt<AccountsRepository>().list();
    final categories = await getIt<CategoriesRepository>().list();
    if (!mounted) {
      return;
    }
    final draft = await showMovementForm<GoalDraft>(
        context,
        (_) => GoalForm(
            kind: kind,
            accounts: accounts,
            categories: categories,
            current: current));
    if (draft != null) {
      await act(() async {
        await repo.saveGoal(draft, id: current?.id);
      });
    }
  }

  String money(int n, String code) => MoneyMinor.display(n, code)
      .replaceAllMapped(RegExp(r'\d{1,3}(?=(\d{3})+,)'), (m) => '${m[0]}.');

  Widget _menu(List<(String, String)> items, void Function(String) onSelected,
          String tooltip) =>
      PopupMenuButton<String>(
          enabled: !busy,
          tooltip: tooltip,
          icon: Icon(Icons.more_vert, color: context.somia.muted),
          onSelected: onSelected,
          itemBuilder: (_) => [
                for (final (value, label) in items)
                  PopupMenuItem(value: value, child: Text(label)),
              ]);

  Widget budgetCard(BudgetLimit b) {
    final t = context.somia;
    final over = b.projected > b.amount;
    final ratio = b.amount <= 0 ? 0.0 : b.projected / b.amount;
    final real = b.amount <= 0 ? 0.0 : (b.realized / b.amount).clamp(0.0, 1.0);
    final projected = ratio.clamp(0.0, 1.0);
    final category = categories.where((c) => c.id == b.categoryId).firstOrNull;
    final available = b.amount - b.projected;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PlanningSection(
        padding: const EdgeInsets.fromLTRB(18, 10, 6, 16),
        children: [
          Row(children: [
            Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                    color: category == null
                        ? t.muted
                        : categoryDisplayColor(category),
                    shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Expanded(
                child: Text(b.name,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700))),
            Text('${(ratio * 100).round()}%',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            _menu(const [('edit', 'Editar'), ('delete', 'Excluir')], (v) {
              if (v == 'edit') {
                budgetForm(b);
              } else {
                act(() async {
                  if (await confirm(
                      'Excluir o limite deste mês? Os lançamentos serão mantidos.')) {
                    await repo.deleteBudget(b.id);
                  }
                });
              }
            }, 'Ações do limite'),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 4, 12, 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 8,
                child: Stack(children: [
                  Positioned.fill(child: ColoredBox(color: t.outline)),
                  FractionallySizedBox(
                      widthFactor: projected,
                      heightFactor: 1,
                      child: ColoredBox(
                          color: over
                              ? t.expense
                              : t.accent
                                  .withValues(alpha: t.isDark ? .38 : .32))),
                  FractionallySizedBox(
                      widthFactor: real,
                      heightFactor: 1,
                      child: ColoredBox(color: over ? t.expense : t.accent)),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: PlanningGrid(children: [
              PlanningFigure(
                  label: 'Limite', value: money(b.amount, b.currency)),
              PlanningFigure(
                  label: 'Realizado', value: money(b.realized, b.currency)),
              PlanningFigure(
                  label: 'Previsto total',
                  value: money(b.projected, b.currency)),
              PlanningFigure(
                  label: 'Disponível no previsto',
                  value:
                      '${available < 0 ? '− ' : ''}${money(available.abs(), b.currency)}',
                  color: available < 0 ? t.expense : null),
            ]),
          ),
          if (over || b.projected * 100 >= b.amount * 80)
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 12, 12, 0),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  border: Border.all(color: over ? t.expense : t.accent),
                  borderRadius: BorderRadius.circular(SomiaRadius.sm),
                ),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.warning_amber_rounded,
                          size: 18, color: over ? t.expense : t.accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                            over
                                ? 'O previsto ultrapassa o limite em ${money(-available, b.currency)}.'
                                : 'Atenção: previsto a partir de 80% do limite.',
                            style: const TextStyle(fontSize: 13)),
                      ),
                    ]),
              ),
            ),
        ],
      ),
    );
  }

  Widget goalCard(PlanningGoal g) {
    final t = context.somia;
    final left = math.max(0, g.target - g.saved), today = DateTime.now();
    final months = g.deadline == null
        ? 0
        : math.max(
            1,
            (g.deadline!.year - today.year) * 12 +
                g.deadline!.month -
                today.month +
                1);
    final done = g.target > 0 && left == 0;
    final expired = g.deadline != null &&
        DateTime(g.deadline!.year, g.deadline!.month, g.deadline!.day)
            .isBefore(DateTime(today.year, today.month, today.day));
    final linked = forecast
        .where((a) => g.accounts.contains(a.id))
        .map((a) => a.name)
        .join(', ');
    final kind = g.kind == 'reserve'
        ? 'Reserva, ${g.months} meses de cobertura'
        : 'Meta';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: PlanningSection(
        padding: const EdgeInsets.fromLTRB(18, 12, 6, 18),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(g.name,
                          style: const TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w700)),
                      Text(g.archived ? '$kind, arquivada' : kind,
                          style: TextStyle(fontSize: 13, color: t.muted)),
                    ]),
              ),
            ),
            _menu([
              ('edit', 'Editar'),
              ('archive', g.archived ? 'Reativar' : 'Arquivar'),
              ('delete', 'Excluir'),
            ], (v) {
              if (v == 'edit') {
                goalForm(g.kind, g);
              } else {
                act(() async {
                  if (v == 'archive') {
                    await repo.archiveGoal(g);
                  } else if (await confirm(
                      'Excluir esta meta? O dinheiro permanece nas contas.')) {
                    await repo.deleteGoal(g.id);
                  }
                });
              }
            }, 'Ações da meta'),
          ]),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: PlanningFigure(
                    label: 'Saldo atual vinculado',
                    value: money(g.saved, g.currency),
                    size: 24),
              ),
              const SizedBox(width: 12),
              Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('Objetivo',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: t.muted)),
                Text(money(g.target, g.currency),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
              ]),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 12, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(5),
              child: LinearProgressIndicator(
                  minHeight: 10,
                  value:
                      g.target <= 0 ? 0 : (g.saved / g.target).clamp(0.0, 1.0),
                  color: done ? t.income : t.accent,
                  backgroundColor: t.outline),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 12, 0),
            child: Text(
              [
                if (g.kind == 'reserve')
                  '${g.months} meses × ${money(g.monthlyEssential, g.currency)} de gastos essenciais médios.',
                if (g.kind == 'reserve' && g.target == 0)
                  'Sem base de gastos essenciais nos três meses completos anteriores. Revise as categorias e o histórico.',
                if (linked.isNotEmpty) 'Contas vinculadas: $linked.',
              ].join(' '),
              style: TextStyle(fontSize: 13, color: t.muted, height: 1.45),
            ),
          ),
          if (g.target > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: done
                        ? null
                        : t.accent.withValues(alpha: t.isDark ? .14 : .12),
                    border: done ? Border.all(color: t.income) : null,
                    borderRadius: BorderRadius.circular(SomiaRadius.pill),
                  ),
                  child: Text(
                      done
                          ? 'Objetivo alcançado'
                          : 'Faltam ${money(left, g.currency)}',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: done ? t.income : t.ink)),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 12, 0),
            child: Divider(height: 1, color: t.outline),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 10, 12, 0),
            child: PlanningGrid(children: [
              PlanningFigure(
                  label: 'Prazo',
                  value: g.deadline == null
                      ? 'Sem prazo'
                      : '${g.deadline!.day.toString().padLeft(2, '0')}/${g.deadline!.month.toString().padLeft(2, '0')}/${g.deadline!.year}'),
              PlanningFigure(
                  label: 'Referência mensal até o prazo',
                  value: g.archived || g.deadline == null || left == 0
                      ? 'Sem referência'
                      : expired
                          ? 'Prazo vencido. Revise a meta.'
                          : money((left + months - 1) ~/ months, g.currency),
                  color: expired && left > 0 ? t.expense : null),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _actions(List<Widget> children) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: children,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return DefaultTabController(
        length: 3,
        child: ModuleSurface(
            child: Scaffold(
                appBar: AppBar(
                    leading: somiaMenuLeading(context),
                    title: const Text('Planejamento'),
                    bottom: PreferredSize(
                      preferredSize: const Size.fromHeight(58),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        child: Container(
                          height: 46,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: t.surface,
                            borderRadius:
                                BorderRadius.circular(SomiaRadius.pill),
                          ),
                          child: TabBar(
                            dividerHeight: 0,
                            labelPadding:
                                const EdgeInsets.symmetric(horizontal: 4),
                            indicatorSize: TabBarIndicatorSize.tab,
                            indicator: BoxDecoration(
                              color: t.ink,
                              borderRadius:
                                  BorderRadius.circular(SomiaRadius.pill),
                            ),
                            labelColor: t.background,
                            unselectedLabelColor: t.ink,
                            labelStyle: const TextStyle(
                                fontFamily: somiaFontFamily,
                                fontSize: 14,
                                fontWeight: FontWeight.w700),
                            unselectedLabelStyle: const TextStyle(
                                fontFamily: somiaFontFamily,
                                fontSize: 14,
                                fontWeight: FontWeight.w600),
                            tabs: const [
                              Tab(text: 'Visão geral'),
                              Tab(text: 'Orçamentos'),
                              Tab(text: 'Metas')
                            ],
                          ),
                        ),
                      ),
                    )),
                body: loading
                    ? const Center(child: CircularProgressIndicator())
                    : error != null
                        ? Center(
                            child: TextButton(
                                onPressed: load,
                                child: const Text('Tentar carregar novamente')))
                        : Column(children: [
                            Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 4, 16, 0),
                                child: MonthSelector(
                                    trailingArrows: true,
                                    month: referenceMonth.value,
                                    onChanged: referenceMonth.select)),
                            Expanded(
                                child: TabBarView(children: [
                              PlanningOverview(
                                  month: referenceMonth.value,
                                  accounts: forecast,
                                  categories: categories,
                                  spending: spending,
                                  previousSpending: previousSpending,
                                  budgets: budgets,
                                  onRefresh: load,
                                  loadEntries:
                                      (month, type, currency, categoryId) =>
                                          repo.entries(month,
                                              type: type,
                                              currency: currency,
                                              categoryId: categoryId)),
                              RefreshIndicator(
                                  onRefresh: load,
                                  child: ListView(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 0, 16, 24),
                                      children: [
                                        _actions([
                                          FilledButton.icon(
                                              onPressed: busy
                                                  ? null
                                                  : () => budgetForm(),
                                              icon: const Icon(Icons.add),
                                              label: const Text('Novo limite')),
                                          OutlinedButton(
                                              onPressed: busy
                                                  ? null
                                                  : () => act(() =>
                                                      repo.copyPrevious(
                                                          referenceMonth
                                                              .value)),
                                              child: const Text(
                                                  'Copiar mês anterior')),
                                          const PlanningHelpButton(
                                              label:
                                                  'Como funcionam os limites',
                                              text:
                                                  'Limites independentes por mês. Previsto total inclui o realizado e os lançamentos pendentes. Categoria principal já inclui suas subcategorias.'),
                                        ]),
                                        if (budgets.isEmpty)
                                          Padding(
                                              padding: const EdgeInsets.all(20),
                                              child: Text(
                                                  'Nenhum limite neste mês. Adicione uma categoria para começar.',
                                                  style: TextStyle(
                                                      color: t.muted))),
                                        ...budgets.map(budgetCard),
                                        if (budgets.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                                8, 2, 8, 0),
                                            child: Text(
                                                'Barra cheia mostra o realizado; a parte clara, o que ainda está previsto até o fim do mês.',
                                                style: TextStyle(
                                                    fontSize: 13,
                                                    color: t.muted,
                                                    height: 1.45)),
                                          ),
                                      ])),
                              RefreshIndicator(
                                  onRefresh: load,
                                  child: ListView(
                                      padding: const EdgeInsets.fromLTRB(
                                          16, 0, 16, 24),
                                      children: [
                                        _actions([
                                          FilledButton.icon(
                                              onPressed: busy
                                                  ? null
                                                  : () => goalForm('goal'),
                                              icon: const Icon(Icons.add),
                                              label: const Text('Nova meta')),
                                          OutlinedButton(
                                              onPressed: busy
                                                  ? null
                                                  : () => goalForm('reserve'),
                                              child: const Text(
                                                  'Reserva de emergência')),
                                          const PlanningHelpButton(
                                              label: 'Como funcionam as metas',
                                              text:
                                                  'Progresso pelo saldo atual das contas vinculadas, independente do mês selecionado. Vincular não transfere ou bloqueia dinheiro. Use contas separadas para cada meta.'),
                                        ]),
                                        if (goals.isEmpty)
                                          Padding(
                                              padding: const EdgeInsets.all(20),
                                              child: Text(
                                                  'Crie sua primeira meta ou reserva.',
                                                  style: TextStyle(
                                                      color: t.muted))),
                                        ...goals.map(goalCard),
                                      ])),
                            ])),
                          ]))));
  }
}

class BudgetForm extends StatefulWidget {
  const BudgetForm(
      {super.key,
      required this.categories,
      required this.currencies,
      required this.period,
      this.current});
  final List<FinanceCategory> categories;
  final Set<String> currencies;
  final DateTime period;
  final BudgetLimit? current;
  @override
  State<BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<BudgetForm> {
  final key = GlobalKey<FormState>();
  late String? category = widget.current?.categoryId;
  late String currency = widget.current?.currency ?? 'BRL';
  late final amount = TextEditingController(
      text: MoneyMinor.plain(widget.current?.amount ?? 0));
  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
      value: () => (category, currency, amount.text),
      builder: (context, cancel) => MovementFormFrame(
          title: 'Limite mensal',
          saveLabel: 'Salvar limite',
          compact: true,
          onCancel: cancel,
          onSave: () {
            if (key.currentState!.validate()) {
              Navigator.pop(context,
                  (category!, currency, MoneyMinor.parse(amount.text)));
            }
          },
          child: Form(
              key: key,
              child: Column(children: [
                Text(
                    '${monthNames[widget.period.month - 1]} ${widget.period.year}'),
                DropdownButtonFormField<String>(
                    initialValue: category,
                    isExpanded: true,
                    menuMaxHeight: 280,
                    decoration: const InputDecoration(labelText: 'Categoria'),
                    items: widget.categories
                        .where((c) =>
                            c.type == CategoryType.expense &&
                            (!c.isArchived || c.id == category))
                        .map((c) => DropdownMenuItem(
                            value: c.id,
                            child: Text(
                                '${c.parentId == null ? '' : '↳ '}${c.name}',
                                overflow: TextOverflow.ellipsis)))
                        .toList(),
                    validator: (v) => v == null ? 'Escolha a categoria.' : null,
                    onChanged: (v) => setState(() => category = v)),
                DropdownButtonFormField<String>(
                    initialValue: currency,
                    menuMaxHeight: 280,
                    decoration: const InputDecoration(labelText: 'Moeda'),
                    items: {currency, ...widget.currencies}
                        .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                        .toList(),
                    onChanged: (v) => setState(() => currency = v!)),
                MonetaryCalculatorField(
                    controller: amount,
                    currencyCode: currency,
                    labelText: 'Limite'),
              ]))));
}

class GoalForm extends StatefulWidget {
  const GoalForm(
      {super.key,
      required this.kind,
      required this.accounts,
      required this.categories,
      this.current});
  final String kind;
  final List<Account> accounts;
  final List<FinanceCategory> categories;
  final PlanningGoal? current;
  @override
  State<GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<GoalForm> {
  final key = GlobalKey<FormState>();
  late final name = TextEditingController(
      text: widget.current?.name ??
          (widget.kind == 'reserve' ? 'Reserva de emergência' : ''));
  late final amount = TextEditingController(
      text: MoneyMinor.plain(widget.current?.target ?? 0));
  late String currency = widget.current?.currency ?? 'BRL';
  late int months = widget.current?.months ?? 6;
  late DateTime? deadline = widget.current?.deadline;
  late final selected = widget.current?.accounts.toSet() ?? <String>{};
  late final essential = widget.current?.essential.toSet() ?? <String>{};
  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => UnsavedChangesGuard(
      value: () => (
            name.text,
            amount.text,
            currency,
            months,
            deadline,
            selected.join(','),
            essential.join(',')
          ),
      builder: (context, cancel) => MovementFormFrame(
          title: widget.kind == 'reserve' ? 'Reserva de emergência' : 'Meta',
          saveLabel: 'Salvar meta',
          compact: true,
          onCancel: cancel,
          onSave: () {
            if (!key.currentState!.validate()) {
              return;
            }
            if (selected.isEmpty ||
                (widget.kind == 'reserve' && essential.isEmpty)) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text(
                      'Selecione contas e, na reserva, categorias essenciais.')));
              return;
            }
            Navigator.pop(
                context,
                GoalDraft(
                    name: name.text,
                    kind: widget.kind,
                    currency: currency,
                    target: widget.kind == 'reserve'
                        ? 0
                        : MoneyMinor.parse(amount.text),
                    accounts: selected.toList(),
                    essential: essential.toList(),
                    months: months,
                    deadline: deadline));
          },
          child: Form(
              key: key,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextFormField(
                        controller: name,
                        autofocus: true,
                        decoration: const InputDecoration(labelText: 'Nome'),
                        validator: (v) => v == null || v.trim().isEmpty
                            ? 'Informe o nome.'
                            : null),
                    DropdownButtonFormField<String>(
                        initialValue: currency,
                        menuMaxHeight: 280,
                        decoration: const InputDecoration(labelText: 'Moeda'),
                        items: {
                          currency,
                          'BRL',
                          ...widget.accounts.map((a) => a.currencyCode)
                        }
                            .map((c) =>
                                DropdownMenuItem(value: c, child: Text(c)))
                            .toList(),
                        onChanged: (v) => setState(() {
                              currency = v!;
                              selected.clear();
                            })),
                    if (widget.kind == 'goal')
                      MonetaryCalculatorField(
                          controller: amount,
                          currencyCode: currency,
                          labelText: 'Valor objetivo'),
                    ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Prazo (opcional)'),
                        subtitle: Text(deadline == null
                            ? 'Sem prazo'
                            : '${deadline!.day}/${deadline!.month}/${deadline!.year}'),
                        trailing: deadline == null
                            ? const Icon(Icons.calendar_today)
                            : IconButton(
                                tooltip: 'Remover prazo',
                                onPressed: () =>
                                    setState(() => deadline = null),
                                icon: const Icon(Icons.close)),
                        onTap: () async {
                          final date = await showDatePicker(
                              context: context,
                              initialDate: deadline ?? DateTime.now(),
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100, 12, 31));
                          if (date != null && mounted) {
                            setState(() => deadline = date);
                          }
                        }),
                    if (widget.kind == 'reserve') ...[
                      DropdownButtonFormField<int>(
                          initialValue: months,
                          menuMaxHeight: 280,
                          decoration: const InputDecoration(
                              labelText: 'Meses de cobertura'),
                          items: List.generate(
                              36,
                              (i) => DropdownMenuItem(
                                  value: i + 1, child: Text('${i + 1} meses'))),
                          onChanged: (v) => setState(() => months = v!)),
                      const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                              'Base: média dos gastos essenciais realizados nos três meses completos anteriores, incluindo meses sem gastos.')),
                      ExpansionTile(
                          title: Text(
                              'Categorias essenciais (${essential.length})'),
                          children: widget.categories
                              .where((c) =>
                                  c.type == CategoryType.expense &&
                                  (!c.isArchived || essential.contains(c.id)))
                              .map((c) => CheckboxListTile(
                                  title: Text(
                                      '${c.parentId == null ? '' : '↳ '}${c.name}'),
                                  value: essential.contains(c.id),
                                  onChanged: (v) => setState(() {
                                        if (v == true) {
                                          essential.removeWhere((id) =>
                                              id == c.parentId ||
                                              widget.categories.any((x) =>
                                                  x.id == id &&
                                                  x.parentId == c.id));
                                          essential.add(c.id);
                                        } else {
                                          essential.remove(c.id);
                                        }
                                      })))
                              .toList()),
                    ],
                    ExpansionTile(
                        title: Text('Contas vinculadas (${selected.length})'),
                        initiallyExpanded: true,
                        children: widget.accounts
                            .where((a) =>
                                a.currencyCode == currency &&
                                (!a.isArchived || selected.contains(a.id)))
                            .map((a) => CheckboxListTile(
                                title: Text(a.name),
                                subtitle: Text(MoneyMinor.display(
                                    a.currentBalanceMinor, currency)),
                                value: selected.contains(a.id),
                                onChanged: (v) => setState(() => v == true
                                    ? selected.add(a.id)
                                    : selected.remove(a.id))))
                            .toList()),
                    const Text(
                        'Uma conta por meta ativa. Seu saldo continua pertencendo à conta e ao patrimônio.'),
                  ]))));
}

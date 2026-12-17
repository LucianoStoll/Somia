import '../../../core/widgets/module_surface.dart';
import 'package:flutter/material.dart';
import '../../../core/widgets/section_tabs.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/di/injection.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/routing/somia_shell.dart';
import '../../../core/widgets/movement_form_frame.dart';
import '../../accounts/domain/money_minor.dart';
import '../domain/investment.dart';
import 'investment_forms.dart';
import 'investments_cubit.dart';
import '../../../core/theme/app_theme.dart';
import '../../planning/presentation/planning_widgets.dart';

class InvestmentsPage extends StatelessWidget {
  const InvestmentsPage({super.key});
  @override
  Widget build(BuildContext context) => BlocProvider(
        create: (_) => InvestmentsCubit(getIt<InvestmentsRepository>()),
        child: const _InvestmentsView(),
      );
}

class _InvestmentsView extends StatelessWidget {
  const _InvestmentsView();
  Future<void> _edit(
    BuildContext context,
    InvestmentOverview overview, [
    Investment? item,
  ]) async {
    final cubit = context.read<InvestmentsCubit>();
    final saved = await showMovementForm<bool>(
      context,
      (_) => InvestmentForm(
        repository: cubit.repository,
        overview: overview,
        investment: item,
      ),
    );
    if (saved == true && !cubit.isClosed) await cubit.load();
  }

  Future<void> _operation(
    BuildContext context,
    InvestmentOverview overview,
    Investment item,
    InvestmentAction action,
  ) async {
    final cubit = context.read<InvestmentsCubit>();
    final saved = await showMovementForm<bool>(
      context,
      (_) => InvestmentOperationForm(
        repository: cubit.repository,
        investment: item,
        accounts: overview.accounts,
        action: action,
      ),
    );
    if (saved == true && !cubit.isClosed) await cubit.load();
  }

  Future<void> _archive(BuildContext context, Investment item) async {
    final cubit = context.read<InvestmentsCubit>();
    final archived = item.account.isArchived;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(archived ? 'Reativar aplicação?' : 'Arquivar aplicação?'),
        content: Text(
          archived
              ? 'A conta vinculada será reativada para novos movimentos.'
              : 'A conta vinculada também será arquivada. O saldo e o histórico serão preservados.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    if (confirmed != true || cubit.isClosed) return;
    try {
      await cubit.repository.setArchived(item.id, !archived);
      await cubit.load();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(investmentError(e))));
      }
    }
  }

  Future<void> _delete(BuildContext context, Investment item) async {
    final cubit = context.read<InvestmentsCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Excluir aplicação?'),
        content: Text(
          'Excluir “${item.name}” libera o vínculo com a conta ${item.account.name}. A conta, o saldo e todas as movimentações serão preservados. Se estiver arquivada, reative a conta em Contas para voltar a utilizá-la.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Excluir aplicação'),
          ),
        ],
      ),
    );
    if (confirmed != true || cubit.isClosed) return;
    try {
      await cubit.repository.delete(item.id);
      await cubit.load();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(investmentError(e))));
      }
    }
  }

  List<Widget> _content(BuildContext context, InvestmentOverview overview) {
    final t = context.somia;
    final active =
        overview.investments.where((i) => !i.account.isArchived).length;
    final outside = overview.financialAssetsMinor - overview.investedMinor;
    return [
      PlanningHeadline(
        label: 'Saldo atual das aplicações',
        value: MoneyMinor.grouped(overview.investedMinor, 'BRL'),
        valueKey: const ValueKey('investments-total'),
        caption:
            active == 1 ? '1 aplicação ativa' : '$active aplicações ativas',
      ),
      const SizedBox(height: 12),
      PlanningExpander(title: 'Como o saldo é calculado', children: [
        PlanningValueLine(
            label: 'Aplicações',
            value: MoneyMinor.grouped(overview.investedMinor, 'BRL')),
        PlanningValueLine(
            label: 'Outras contas', value: MoneyMinor.grouped(outside, 'BRL')),
        const SizedBox(height: 4),
        Text(
            'Soma os saldos das contas em reais, incluindo as aplicações e '
            'as contas fora do saldo do mês.',
            style: TextStyle(fontSize: 13, color: t.muted)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: PlanningTile(
              label: 'Total em contas (BRL)',
              value: MoneyMinor.grouped(overview.financialAssetsMinor, 'BRL'),
              valueKey: const ValueKey('investments-accounts-total')),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: PlanningTile(
              label: 'Fora das aplicações',
              value: MoneyMinor.grouped(outside, 'BRL'),
              color: t.muted),
        ),
      ]),
      Padding(
        padding: const EdgeInsets.fromLTRB(8, 24, 8, 10),
        child: Text('Suas aplicações',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      if (overview.investments.isEmpty)
        PlanningSection(children: [
          Text(
              'Cadastre um CDB, uma conta remunerada pelo CDI ou uma poupança. '
              'Você pode vincular uma conta que já utiliza no Somia.',
              style: TextStyle(color: t.muted)),
        ]),
      for (final item in overview.investments)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: _investmentCard(context, overview, item),
        ),
    ];
  }

  Widget _investmentCard(
      BuildContext context, InvestmentOverview overview, Investment item) {
    final t = context.somia;
    final maturity = item.maturityDate;
    return PlanningSection(
      key: ValueKey('investment-${item.id}'),
      padding: const EdgeInsets.fromLTRB(18, 10, 6, 16),
      children: [
        Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 8),
              Text(item.name,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                  [
                    item.kind.label,
                    if (item.institution.isNotEmpty) item.institution,
                    if (item.account.isArchived) 'Arquivada',
                  ].join(' · '),
                  style: TextStyle(fontSize: 13, color: t.muted)),
            ]),
          ),
          PopupMenuButton<String>(
            tooltip: 'Opções da aplicação',
            icon: Icon(Icons.more_vert, color: t.muted),
            onSelected: (value) => switch (value) {
              'edit' => _edit(context, overview, item),
              'archive' => _archive(context, item),
              _ => _delete(context, item),
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'edit', child: Text('Editar aplicação')),
              PopupMenuItem(
                  value: 'archive',
                  child:
                      Text(item.account.isArchived ? 'Reativar' : 'Arquivar')),
              const PopupMenuItem(
                  value: 'delete', child: Text('Excluir aplicação')),
            ],
          ),
        ]),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: PlanningGrid(children: [
            PlanningFigure(
                label: 'Saldo',
                value:
                    MoneyMinor.grouped(item.account.currentBalanceMinor, 'BRL'),
                size: 20),
            maturity == null
                ? PlanningFigure(label: 'Conta', value: item.account.name)
                : PlanningFigure(
                    label: 'Vencimento',
                    value: '${maturity.day.toString().padLeft(2, '0')}/'
                        '${maturity.month.toString().padLeft(2, '0')}/'
                        '${maturity.year}'),
          ]),
        ),
        if (maturity != null) ...[
          const SizedBox(height: 8),
          Text('Conta: ${item.account.name}',
              style: TextStyle(fontSize: 13, color: t.muted)),
        ],
        if (item.notes.isNotEmpty) ...[
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(item.notes,
                style: TextStyle(fontSize: 13, color: t.muted)),
          ),
        ],
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          if (!item.account.isArchived)
            PopupMenuButton<InvestmentAction>(
              tooltip: 'Movimentar aplicação',
              onSelected: (action) =>
                  _operation(context, overview, item, action),
              itemBuilder: (_) => [
                for (final action in InvestmentAction.values)
                  PopupMenuItem(value: action, child: Text(action.label))
              ],
              child: IgnorePointer(
                child: PlanningPillButton(
                    label: 'Movimentar',
                    icon: Icons.swap_vert,
                    onPressed: () {}),
              ),
            ),
          PlanningPillButton(
            label: 'Ver extrato',
            icon: Icons.receipt_long_outlined,
            onPressed: () =>
                context.go('${AppRoutes.accountsPath}/${item.account.id}'),
          ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<InvestmentsCubit, InvestmentsState>(
        builder: (context, state) {
          final overview = state.overview;
          return ModuleSurface(
              child: Scaffold(
            appBar: AppBar(
              title: const Text('Patrimônio'),
              leading: somiaMenuLeading(context),
              bottom: const SomiaSectionTabs.patrimony(
                  current: AppRoutes.investmentsPath),
              actions: [
                IconButton(
                  tooltip: 'Atualizar aplicações',
                  onPressed: state.loading
                      ? null
                      : context.read<InvestmentsCubit>().load,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            floatingActionButton: overview == null
                ? null
                : FloatingActionButton(
                    shape: const CircleBorder(),
                    onPressed:
                        state.loading ? null : () => _edit(context, overview),
                    tooltip: 'Nova aplicação',
                    child: const Icon(Icons.add),
                  ),
            body: overview == null && state.loading
                ? const Center(child: CircularProgressIndicator())
                : state.error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(state.error!),
                            TextButton(
                              onPressed: context.read<InvestmentsCubit>().load,
                              child: const Text('Tentar novamente'),
                            ),
                          ],
                        ),
                      )
                    : overview == null
                        ? const SizedBox.shrink()
                        : RefreshIndicator(
                            onRefresh: context.read<InvestmentsCubit>().load,
                            child: ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding:
                                  const EdgeInsets.fromLTRB(16, 4, 16, 100),
                              children: _content(context, overview),
                            ),
                          ),
          ));
        },
      );
}

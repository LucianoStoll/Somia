import '../../../core/widgets/module_surface.dart';
import 'package:flutter/material.dart';
import '../../../core/routing/app_router.dart';
import '../../../core/widgets/section_tabs.dart';
import '../../../core/di/injection.dart';
import '../../../core/routing/somia_shell.dart';
import '../../../core/widgets/movement_form_frame.dart';
import '../../accounts/domain/money_minor.dart';
import '../../investments/presentation/investment_forms.dart'
    show investmentError;
import '../domain/asset.dart';
import 'asset_form.dart';
import '../../../core/theme/app_theme.dart';
import '../../planning/presentation/planning_widgets.dart';

class AssetsPage extends StatefulWidget {
  const AssetsPage({super.key});
  @override
  State<AssetsPage> createState() => _AssetsPageState();
}

class _AssetsPageState extends State<AssetsPage> {
  late final _repo = getIt<AssetsRepository>();
  AssetOverview? _overview;
  String? _error;
  bool _busy = false;
  int _request = 0;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _busy = true);
    try {
      final data = await _repo.load();
      if (mounted && request == _request) {
        setState(() {
          _overview = data;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted && request == _request) {
        setState(() => _error = investmentError(e));
      }
    } finally {
      if (mounted && request == _request) setState(() => _busy = false);
    }
  }

  Future<void> _edit({Asset? asset, bool valuation = false}) async {
    final saved = await showMovementForm<bool>(
        context,
        (_) => AssetForm(
            repository: _repo, asset: asset, valuationOnly: valuation));
    if (saved == true && mounted) await _load();
  }

  Future<void> _archive(Asset asset) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                title: Text(asset.archived
                    ? 'Reincluir no patrimônio?'
                    : 'Retirar do patrimônio?'),
                content: const Text(
                    'O histórico será preservado. O valor do bem sai do resumo, mas seu financiamento continua até ser informado como quitado. Registre recebimentos e pagamentos separadamente.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancelar')),
                  FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Confirmar'))
                ]));
    if (yes != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _repo.archive(asset.id, !asset.archived);
      if (mounted) await _load();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(investmentError(e))));
      }
    }
  }

  final _details = <String>{};

  static String _money(int value) => MoneyMinor.grouped(value, 'BRL');

  List<Widget> _content(AssetOverview data) {
    final t = context.somia;
    final count = data.assets.where((a) => !a.archived).length;
    return [
      PlanningHeadline(
        label: 'Patrimônio líquido cadastrado',
        value: _money(data.netMinor),
        valueKey: const ValueKey('assets-net'),
        color: data.netMinor < 0 ? t.expense : null,
        caption:
            count == 1 ? '1 bem no patrimônio' : '$count bens no patrimônio',
      ),
      const SizedBox(height: 12),
      PlanningExpander(title: 'Composição do patrimônio', children: [
        PlanningValueLine(label: 'Bens', value: _money(data.assetsMinor)),
        PlanningValueLine(
            label: 'Financiamentos dos bens',
            value: _money(-data.assetDebtMinor)),
        PlanningValueLine(
            label: 'Contas e investimentos (BRL)',
            value: _money(data.accountsMinor)),
        if (data.cardCreditMinor > 0)
          PlanningValueLine(
              label: 'Créditos dos cartões',
              value: _money(data.cardCreditMinor)),
        PlanningValueLine(
            label: 'Outras dívidas e empréstimos',
            value: _money(-data.otherDebtMinor)),
        PlanningValueLine(
            label: 'Dívidas dos cartões', value: _money(-data.cardDebtMinor)),
        const SizedBox(height: 4),
        Text(
            'Investimentos entram pelas contas. Financiamentos vinculados '
            'substituem o saldo manual do bem; outras dívidas cadastradas '
            'entram uma vez.',
            style: TextStyle(fontSize: 13, color: t.muted)),
      ]),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
            child: PlanningTile(
                label: 'Bens',
                value: _money(data.assetsMinor),
                color: t.income)),
        const SizedBox(width: 10),
        Expanded(
            child: PlanningTile(
                label: 'Financiamentos',
                value: '− ${_money(data.assetDebtMinor)}')),
      ]),
      const Padding(
        padding: EdgeInsets.fromLTRB(8, 24, 8, 10),
        child: Text('Seus bens',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      if (data.assets.isEmpty)
        PlanningSection(children: [
          Text(
              'Cadastre veículos, imóveis e outros bens para acompanhar seu '
              'patrimônio.',
              style: TextStyle(color: t.muted)),
        ]),
      for (final asset in data.assets)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _assetCard(asset)),
    ];
  }

  Widget _assetCard(Asset asset) {
    final t = context.somia;
    final open = _details.contains(asset.id);
    final creditor = asset.managedCreditor ?? asset.current?.creditor;
    return PlanningSection(
      key: ValueKey('asset-${asset.id}'),
      padding: const EdgeInsets.fromLTRB(18, 10, 6, 6),
      children: [
        Row(children: [
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 8),
              Text(asset.name,
                  style: const TextStyle(
                      fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(
                  '${asset.kind.label}'
                  '${asset.archived ? ' · Fora do patrimônio' : ''}',
                  style: TextStyle(fontSize: 13, color: t.muted)),
            ]),
          ),
          PopupMenuButton<String>(
            tooltip: 'Opções do bem',
            enabled: !_busy,
            icon: Icon(Icons.more_vert, color: t.muted),
            onSelected: (value) =>
                value == 'edit' ? _edit(asset: asset) : _archive(asset),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'edit', child: Text('Editar bem')),
              PopupMenuItem(
                  value: 'archive',
                  child: Text(asset.archived
                      ? 'Reincluir no patrimônio'
                      : 'Retirar do patrimônio')),
            ],
          ),
        ]),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: PlanningGrid(children: [
            PlanningFigure(
                label: 'Valor atual',
                value: _money(asset.valueMinor),
                size: 20),
            PlanningFigure(
                label: 'Valor líquido',
                value: _money(asset.valueMinor - asset.debtMinor),
                size: 20),
            if (asset.debtMinor > 0)
              PlanningFigure(
                  label: 'Saldo do financiamento',
                  value: '− ${_money(asset.debtMinor)}'),
          ]),
        ),
        const SizedBox(height: 14),
        Align(
          alignment: Alignment.centerLeft,
          child: PlanningPillButton(
              label: 'Atualizar avaliação',
              icon: Icons.price_change_outlined,
              onPressed:
                  _busy ? null : () => _edit(asset: asset, valuation: true)),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Divider(height: 1, color: t.outline),
        ),
        InkWell(
          key: ValueKey('asset-details-${asset.id}'),
          onTap: () => setState(
              () => open ? _details.remove(asset.id) : _details.add(asset.id)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(0, 12, 12, 8),
            child: Row(children: [
              const Expanded(
                  child: Text('Dados e histórico de avaliações',
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600))),
              Icon(open ? Icons.expand_less : Icons.expand_more,
                  color: t.muted),
            ]),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 0, 12, 10),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PlanningValueLine(
                      label: 'Aquisição · ${assetDate(asset.acquiredAt)}',
                      value: _money(asset.acquisitionMinor)),
                  if (asset.current != null)
                    PlanningValueLine(
                        label: 'Última avaliação',
                        value: assetDate(asset.current!.date)),
                  if (creditor?.isNotEmpty ?? false)
                    PlanningValueLine(label: 'Credor', value: creditor!),
                  if (asset.notes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(asset.notes,
                          style: TextStyle(fontSize: 13, color: t.muted)),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(0, 14, 0, 4),
                    child: Text('Avaliações',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: t.muted)),
                  ),
                  for (final v in asset.history)
                    Container(
                      decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: t.outline))),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(children: [
                              Expanded(
                                  child: Text(assetDate(v.date),
                                      style: const TextStyle(fontSize: 14))),
                              Text(_money(v.valueMinor),
                                  style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700)),
                            ]),
                            const SizedBox(height: 2),
                            Text(
                                'Financiamento: ${_money(v.debtMinor)}'
                                '${v.creditor.isEmpty ? '' : ' · ${v.creditor}'}'
                                '${v.notes.isEmpty ? '' : '\n${v.notes}'}',
                                style: TextStyle(fontSize: 12, color: t.muted)),
                          ]),
                    ),
                ]),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _overview;
    return ModuleSurface(
        child: Scaffold(
            appBar: AppBar(
                title: const Text('Patrimônio'),
                leading: somiaMenuLeading(context),
                bottom: const SomiaSectionTabs.patrimony(
                    current: AppRoutes.assetsPath),
                actions: [
                  IconButton(
                      tooltip: 'Atualizar patrimônio',
                      onPressed: _busy ? null : _load,
                      icon: const Icon(Icons.refresh))
                ]),
            floatingActionButton: FloatingActionButton(
                shape: const CircleBorder(),
                onPressed: _busy ? null : () => _edit(),
                tooltip: 'Novo bem',
                child: const Icon(Icons.add)),
            body: data == null
                ? _busy
                    ? const Center(child: CircularProgressIndicator())
                    : Center(
                        child: TextButton(
                            onPressed: _load,
                            child: Text(_error ?? 'Tentar novamente')))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          if (_busy) const LinearProgressIndicator(),
                          if (_error != null)
                            Text(_error!,
                                style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.error)),
                          ..._content(data),
                        ]))));
  }
}

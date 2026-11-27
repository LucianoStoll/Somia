import 'package:flutter/material.dart';
import '../../../core/theme/app_theme.dart';
import '../../accounts/domain/money_minor.dart';
import '../domain/planning.dart';
import 'planning_widgets.dart';

class PlanningIndicators extends StatefulWidget {
  const PlanningIndicators(
      {super.key,
      required this.month,
      required this.currency,
      required this.spending});
  final DateTime month;
  final String currency;
  final List<MonthlySpend> spending;

  @override
  State<PlanningIndicators> createState() => _PlanningIndicatorsState();
}

class _PlanningIndicatorsState extends State<PlanningIndicators> {
  bool projected = false;

  @override
  Widget build(BuildContext context) {
    final data = PlanningMonthIndicators.fromSpending(widget.spending,
        currency: widget.currency, projected: projected);
    final hasRows = widget.spending.any((s) => s.currency == widget.currency);
    String money(int value) => MoneyMinor.display(value, widget.currency)
        .replaceAllMapped(RegExp(r'\d{1,3}(?=(\d{3})+,)'), (m) => '${m[0]}.');
    final rate = data.savingRate;
    final t = context.somia;
    final kind = projected ? 'previstas' : 'realizadas';
    final share = data.income > 0 ? data.expense * 100 / data.income : null;
    final message = !hasRows
        ? 'Sem movimentos nesta moeda e neste mês.'
        : data.result < 0
            ? 'Despesas $kind acima das receitas.'
            : share != null
                ? 'Despesas $kind somam ${share.round()}% das receitas do mês.'
                : rate == null
                    ? 'Sem receitas positivas para calcular o percentual.'
                    : null;
    const about =
        'Realizado considera os valores efetivados. Previsto inclui o realizado e os lançamentos previstos do mês.\n\n'
        'Resultado = receitas menos despesas do mês. O saldo das contas também considera meses anteriores.\n\n'
        'Sobra da renda = resultado dividido pelas receitas. Sem receitas positivas, o percentual fica indisponível. Não representa aportes em investimentos.\n\n'
        'Transferências entre contas não entram como renda ou despesa. Compras no cartão seguem o mês da fatura; o pagamento não duplica a despesa. Estornos reduzem despesas e reembolsos permanecem receitas separadas.';
    return PlanningSection(
      title: 'Indicadores do mês',
      trailing: PlanningPills<bool>(
          options: const [(false, 'Realizado'), (true, 'Previsto')],
          selected: projected,
          onChanged: (value) => setState(() => projected = value)),
      children: [
        const SizedBox(height: 16),
        PlanningGrid(gap: 14, children: [
          PlanningFigure(
              label: 'Receitas',
              value: '+ ${money(data.income)}',
              color: t.income,
              size: 18),
          PlanningFigure(
              label: 'Despesas', value: '− ${money(data.expense)}', size: 18),
          PlanningFigure(
              label: 'Resultado do mês',
              value:
                  '${data.result < 0 ? '− ' : data.result > 0 ? '+ ' : ''}${money(data.result.abs())}',
              valueKey: const ValueKey('planning-indicator-result'),
              color: data.result < 0
                  ? t.expense
                  : data.result > 0
                      ? t.income
                      : t.muted,
              size: 18),
          PlanningFigure(
              label: 'Sobra da renda',
              value: rate == null
                  ? '—'
                  : '${rate.toStringAsFixed(1).replaceAll('.', ',')}%',
              size: 18),
        ]),
        if (message != null)
          Container(
            margin: const EdgeInsets.only(top: 14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: data.result < 0
                  ? t.expense.withValues(alpha: .12)
                  : t.accent.withValues(alpha: t.isDark ? .14 : .12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(message,
                style: const TextStyle(fontSize: 13, height: 1.45)),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Tooltip(
              message: 'Como os indicadores são calculados',
              child: const PlanningHelpButton(
                  label: 'Sobre os indicadores', text: about),
            ),
          ),
        ),
      ],
    );
  }
}

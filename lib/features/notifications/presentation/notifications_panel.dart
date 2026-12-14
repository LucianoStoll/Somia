import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../data/reminder_controller.dart';
import '../domain/reminder_planner.dart';
import '../domain/reminder_settings.dart';

/// Configurações › Notificações (protótipo P-59).
class NotificationsPanel extends StatelessWidget {
  const NotificationsPanel({super.key, required this.controller});
  final ReminderController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _Content(controller: controller));
}

class _Content extends StatelessWidget {
  const _Content({required this.controller});
  final ReminderController controller;

  ReminderSettings get s => controller.settings;

  Future<void> _set(BuildContext context, ReminderSettings value) async {
    final ok = await controller.update(value);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('O Android não permitiu notificações. Libere nas '
              'configurações do aparelho para receber os lembretes.')));
    }
  }

  Future<void> _pickTime(BuildContext context) async {
    final picked = await showTimePicker(
        context: context,
        initialTime: TimeOfDay(hour: s.hour, minute: s.minute),
        helpText: 'Horário dos lembretes',
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
            child: child!));
    if (picked != null && context.mounted) {
      await _set(context, s.copyWith(hour: picked.hour, minute: picked.minute));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    final on = s.enabled;
    final time = '${s.hour.toString().padLeft(2, '0')}:'
        '${s.minute.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 16),
          child: Text('Lembretes de vencimentos neste aparelho',
              style: TextStyle(fontSize: 14, color: t.muted)),
        ),
        _Card(children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                  color: t.accent.withValues(alpha: t.isDark ? .14 : .12),
                  borderRadius: BorderRadius.circular(14)),
              child: Icon(Icons.notifications_none, color: t.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Lembretes',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    Text('Um resumo por dia do que vence',
                        style: TextStyle(fontSize: 13, color: t.muted)),
                  ]),
            ),
            Switch(
                key: const ValueKey('reminders-enabled'),
                value: on,
                onChanged: controller.loaded
                    ? (value) => _set(context, s.copyWith(enabled: value))
                    : null),
          ]),
          if (Theme.of(context).platform == TargetPlatform.android &&
              controller.permission != null) ...[
            const SizedBox(height: 12),
            Row(children: [
              Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: controller.permission! ? t.income : t.expense)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    controller.permission!
                        ? 'Permitido nas configurações do Android'
                        : 'Bloqueado nas configurações do Android',
                    key: const ValueKey('reminders-permission'),
                    style: TextStyle(fontSize: 13, color: t.muted)),
              ),
            ]),
          ],
          if (controller.error != null) ...[
            const SizedBox(height: 12),
            Text(controller.error!,
                style: TextStyle(fontSize: 13, color: t.expense)),
          ],
          if (on) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                  border: Border.all(color: t.outline),
                  borderRadius: BorderRadius.circular(14)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Próximo aviso',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: t.muted)),
                    const SizedBox(height: 2),
                    Text(_next(controller.next),
                        key: const ValueKey('reminders-next'),
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w700)),
                  ]),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                key: const ValueKey('reminders-test'),
                onPressed: () async {
                  await controller.sendTest();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Aviso de teste enviado.')));
                  }
                },
                icon: const Icon(Icons.send_outlined, size: 18),
                label: const Text('Enviar aviso de teste'),
              ),
            ),
          ],
        ]),
        _Heading('O que avisar'),
        _Card(padding: EdgeInsets.zero, children: [
          _TypeRow(
              keyName: 'expenses',
              icon: Icons.arrow_downward,
              color: t.expense,
              label: 'Despesas a pagar',
              sub: 'Inclui recorrentes, parcelas e dívidas',
              value: s.expenses,
              onChanged:
                  on ? (v) => _set(context, s.copyWith(expenses: v)) : null),
          _TypeRow(
              keyName: 'invoices',
              icon: Icons.credit_card,
              color: t.transfer,
              label: 'Faturas de cartão',
              sub: 'Valor em aberto no vencimento',
              value: s.invoices,
              divider: true,
              onChanged:
                  on ? (v) => _set(context, s.copyWith(invoices: v)) : null),
          _TypeRow(
              keyName: 'incomes',
              icon: Icons.arrow_upward,
              color: t.income,
              label: 'Receitas a receber',
              sub: 'O que deve entrar nas contas',
              value: s.incomes,
              divider: true,
              onChanged:
                  on ? (v) => _set(context, s.copyWith(incomes: v)) : null),
          _TypeRow(
              keyName: 'transfers',
              icon: Icons.swap_horiz,
              color: t.transfer,
              label: 'Transferências agendadas',
              sub: 'Entre suas contas, na data marcada',
              value: s.transfers,
              divider: true,
              onChanged:
                  on ? (v) => _set(context, s.copyWith(transfers: v)) : null),
          _TypeRow(
              keyName: 'overdue',
              icon: Icons.warning_amber_rounded,
              color: t.expense,
              label: 'Lembrar contas vencidas',
              sub: 'Um aviso por dia, por até 7 dias',
              value: s.overdue,
              divider: true,
              onChanged:
                  on ? (v) => _set(context, s.copyWith(overdue: v)) : null),
          _TypeRow(
              keyName: 'budgets',
              icon: Icons.donut_large_outlined,
              color: t.accent,
              label: 'Orçamentos',
              sub: 'Ao chegar a 80% e ao passar do limite',
              value: s.budgets,
              divider: true,
              onChanged:
                  on ? (v) => _set(context, s.copyWith(budgets: v)) : null),
        ]),
        _Heading('Quando avisar'),
        _Card(children: [
          Text('Antecedência',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: t.muted)),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<int>(
              key: const ValueKey('reminders-lead'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, label: Text('Só no dia')),
                ButtonSegment(value: 1, label: Text('1 dia antes')),
                ButtonSegment(value: 3, label: Text('3 dias antes')),
              ],
              selected: {s.leadDays},
              onSelectionChanged: on
                  ? (v) => _set(context, s.copyWith(leadDays: v.single))
                  : null,
            ),
          ),
          if (s.leadDays > 0) ...[
            const SizedBox(height: 6),
            Text('Sempre avisa também no dia do vencimento.',
                style: TextStyle(fontSize: 13, color: t.muted)),
          ],
          const SizedBox(height: 14),
          Material(
            color: Colors.transparent,
            shape: RoundedRectangleBorder(
                side: BorderSide(color: t.outline),
                borderRadius: BorderRadius.circular(14)),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('reminders-time'),
              onTap: on ? () => _pickTime(context) : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(children: [
                    Icon(Icons.schedule, size: 20, color: t.muted),
                    const SizedBox(width: 12),
                    const Expanded(
                        child: Text('Horário',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600))),
                    Text(time,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                  ]),
                ),
              ),
            ),
          ),
        ]),
        _Heading('Privacidade'),
        _Card(children: [
          Row(children: [
            Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Ocultar valores nas notificações',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w600)),
                    Text('Os valores continuam visíveis dentro do app',
                        style: TextStyle(fontSize: 13, color: t.muted)),
                  ]),
            ),
            Switch(
                key: const ValueKey('reminders-hide-values'),
                value: s.hideValues,
                onChanged: on
                    ? (v) => _set(context, s.copyWith(hideValues: v))
                    : null),
          ]),
          const SizedBox(height: 12),
          Text('Como aparece',
              style: TextStyle(
                  fontSize: 12, fontWeight: FontWeight.w600, color: t.muted)),
          const SizedBox(height: 6),
          _Preview(hide: s.hideValues),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 20, 4, 0),
          child: Text(
              'Os lembretes são agendados neste aparelho e funcionam sem '
              'internet. São atualizados ao abrir o app, ao salvar e após cada '
              'sincronização. Tocar num aviso abre a central de avisos ou a '
              'fatura do cartão. Quando o aviso trata de uma só conta, o botão '
              '"Marcar como pago" efetiva com a data de hoje. Os alertas de '
              'orçamento saem na hora, uma vez por mês em cada nível.',
              style: TextStyle(fontSize: 13, height: 1.5, color: t.muted)),
        ),
      ],
    );
  }

  String _next(PlannedReminder? next) {
    if (next == null) return 'Nada vence nos próximos 30 dias';
    final now = controller.clock();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(next.at.year, next.at.month, next.at.day);
    final diff = day.difference(today).inDays;
    final when = switch (diff) {
      0 => 'Hoje',
      1 => 'Amanhã',
      _ => '${day.day.toString().padLeft(2, '0')}/'
          '${day.month.toString().padLeft(2, '0')}',
    };
    final hour = '${next.at.hour.toString().padLeft(2, '0')}:'
        '${next.at.minute.toString().padLeft(2, '0')}';
    return '$when, $hour · ${next.title}';
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 26, 4, 10),
      child: Text(text,
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)));
}

class _Card extends StatelessWidget {
  const _Card(
      {required this.children, this.padding = const EdgeInsets.all(18)});
  final List<Widget> children;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return Material(
      color: t.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: t.isDark ? BorderSide.none : BorderSide(color: t.outline)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );
  }
}

class _TypeRow extends StatelessWidget {
  const _TypeRow({
    required this.keyName,
    required this.icon,
    required this.color,
    required this.label,
    required this.sub,
    required this.value,
    required this.onChanged,
    this.divider = false,
  });
  final String keyName, label, sub;
  final IconData icon;
  final Color color;
  final bool value, divider;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return Container(
      decoration: BoxDecoration(
          border: divider ? Border(top: BorderSide(color: t.outline)) : null),
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
              color: color.withValues(alpha: .16),
              borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 20, color: color),
        ),
        const SizedBox(width: 14),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            Text(sub, style: TextStyle(fontSize: 13, color: t.muted)),
          ]),
        ),
        Switch(
            key: ValueKey('reminders-$keyName'),
            value: value,
            onChanged: onChanged),
      ]),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.hide});
  final bool hide;
  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
          color: t.chartArea, borderRadius: BorderRadius.circular(16)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: t.accent, borderRadius: BorderRadius.circular(9)),
          child: Text('S',
              style: TextStyle(
                  color: t.onAccent,
                  fontWeight: FontWeight.w800,
                  fontSize: 14)),
        ),
        const SizedBox(width: 12),
        Expanded(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Hoje: 2 contas a pagar e 1 a receber',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(
                hide
                    ? hiddenReminderBody
                    : 'A pagar − R\$ 3.084,55 · A receber + R\$ 6.500,00',
                key: const ValueKey('reminders-preview'),
                style: TextStyle(fontSize: 13, color: t.muted)),
          ]),
        ),
      ]),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/app_router.dart';
import '../../../core/theme/somia_tokens.dart';
import '../../dashboard/domain/entities/dashboard_summary.dart';

/// Quantos lançamentos vencem hoje ou já venceram, no mês atual.
///
/// Em outros meses o resumo não mostra o que está pendente agora, então o
/// sino fica sem número.
int alertsBadgeCount(DashboardSummary? summary, {DateTime? now}) {
  if (summary == null) return 0;
  final today = DateUtils.dateOnly(now ?? DateTime.now());
  if (summary.month.year != today.year || summary.month.month != today.month) {
    return 0;
  }
  var count = 0;
  for (final currency in summary.currencies) {
    for (final item in currency.upcoming) {
      final day = DateTime(item.date.year, item.date.month, item.date.day);
      if (!day.isAfter(today)) count++;
    }
  }
  return count;
}

/// Sino do cabeçalho do Resumo que abre a central de avisos.
class AlertsBellButton extends StatelessWidget {
  const AlertsBellButton({super.key, required this.count, this.color});
  final int count;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return IconButton(
      key: const ValueKey('alerts-bell'),
      tooltip: count == 0
          ? 'Avisos'
          : 'Avisos: $count ${count == 1 ? 'pendente' : 'pendentes'} até hoje',
      color: color ?? t.muted,
      onPressed: () => context.push(AppRoutes.alertsPath),
      icon: Badge(
        isLabelVisible: count > 0,
        backgroundColor: t.expense,
        textColor: Colors.white,
        label: Text(count > 9 ? '9+' : '$count',
            key: const ValueKey('alerts-bell-count')),
        child: const Icon(Icons.notifications_none_rounded),
      ),
    );
  }
}

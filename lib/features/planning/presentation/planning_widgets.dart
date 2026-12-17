import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Bloco de superfície do Planejamento (protótipos P-41 a P-43).
class PlanningSection extends StatelessWidget {
  const PlanningSection({
    super.key,
    this.title,
    this.trailing,
    required this.children,
    this.padding = const EdgeInsets.all(18),
  });
  final String? title;
  final Widget? trailing;
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return Material(
      color: t.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SomiaRadius.lg),
        side: t.isDark ? BorderSide.none : BorderSide(color: t.outline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null || trailing != null)
              LayoutBuilder(
                  builder: (context, box) => Row(
                        children: [
                          if (title != null)
                            Expanded(
                              child: Text(title!,
                                  style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700)),
                            )
                          else
                            const Spacer(),
                          if (trailing != null) ...[
                            const SizedBox(width: SomiaSpace.sm),
                            ConstrainedBox(
                                constraints:
                                    BoxConstraints(maxWidth: box.maxWidth * .6),
                                child: trailing!),
                          ],
                        ],
                      )),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Opções em pílula (Despesas/Receitas, Realizado/Previsto).
class PlanningPills<T> extends StatelessWidget {
  const PlanningPills({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });
  final List<(T, String)> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          border: Border.all(color: t.outline),
          borderRadius: BorderRadius.circular(SomiaRadius.pill),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (value, label) in options)
              Semantics(
                selected: value == selected,
                button: true,
                child: Material(
                  color: value == selected ? t.ink : Colors.transparent,
                  shape: const StadiumBorder(),
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    onTap: value == selected ? null : () => onChanged(value),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 32),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Center(
                          widthFactor: 1,
                          child: Text(label,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: value == selected
                                      ? t.background
                                      : t.ink)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Rótulo pequeno sobre um valor, usado nas grades dos cartões.
class PlanningFigure extends StatelessWidget {
  const PlanningFigure(
      {super.key,
      required this.label,
      required this.value,
      this.color,
      this.size = 15,
      this.valueKey});
  final String label, value;
  final Color? color;
  final double size;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w600, color: t.muted)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value,
              key: valueKey,
              style: TextStyle(
                  fontSize: size,
                  fontWeight: size > 16 ? FontWeight.w800 : FontWeight.w700,
                  color: color ?? t.ink)),
        ),
      ],
    );
  }
}

/// Grade de duas colunas que vira uma coluna em telas estreitas.
class PlanningGrid extends StatelessWidget {
  const PlanningGrid({super.key, required this.children, this.gap = 12});
  final List<Widget> children;
  final double gap;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final columns = box.maxWidth < 240 ||
                MediaQuery.textScalerOf(context).scale(14) > 21
            ? 1
            : 2;
        final width = (box.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final child in children) SizedBox(width: width, child: child)
          ],
        );
      });
}

/// Botão de texto com ícone de informação que abre uma explicação.
class PlanningHelpButton extends StatelessWidget {
  const PlanningHelpButton(
      {super.key, required this.label, required this.text});
  final String label, text;

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: () => showDialog<void>(
          context: context,
          builder: (dialog) => AlertDialog(
            title: Text(label),
            content: SingleChildScrollView(child: Text(text)),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dialog),
                  child: const Text('Entendi')),
            ],
          ),
        ),
        icon: const Icon(Icons.info_outline, size: 18),
        label: Text(label),
      );
}

/// Número principal sem cartão, como o "Saldo previsto" do Planejamento.
class PlanningHeadline extends StatelessWidget {
  const PlanningHeadline({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.color,
    this.valueKey,
    this.trailing,
  });
  final String label, value;
  final String? caption;
  final Color? color;
  final Key? valueKey;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child:
                  Text(label, style: TextStyle(fontSize: 14, color: t.muted))),
          if (trailing != null) trailing!,
        ]),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value,
              key: valueKey,
              style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1,
                  color: color ?? t.ink)),
        ),
        if (caption != null) ...[
          const SizedBox(height: 4),
          Text(caption!, style: TextStyle(fontSize: 13, color: t.muted)),
        ],
      ]),
    );
  }
}

/// Cartão pequeno com um valor, como "Receitas previstas".
class PlanningTile extends StatelessWidget {
  const PlanningTile(
      {super.key,
      required this.label,
      required this.value,
      this.color,
      this.valueKey});
  final String label, value;
  final Color? color;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return Material(
      color: t.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(SomiaRadius.md),
        side: t.isDark ? BorderSide.none : BorderSide(color: t.outline),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: PlanningFigure(
            label: label,
            value: value,
            color: color,
            size: 17,
            valueKey: valueKey),
      ),
    );
  }
}

/// Bloco que abre e fecha, como "Ver contas" no Planejamento.
class PlanningExpander extends StatefulWidget {
  const PlanningExpander(
      {super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  State<PlanningExpander> createState() => _PlanningExpanderState();
}

class _PlanningExpanderState extends State<PlanningExpander> {
  bool open = false;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return PlanningSection(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: () => setState(() => open = !open),
            child: SizedBox(
              height: 48,
              child: Row(children: [
                Expanded(
                    child: Text(widget.title,
                        style: const TextStyle(
                            fontSize: 14, fontWeight: FontWeight.w600))),
                Icon(open ? Icons.expand_less : Icons.expand_more,
                    color: t.muted),
              ]),
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: widget.children),
          ),
      ],
    );
  }
}

/// Linha de rótulo e valor dentro de um [PlanningExpander].
class PlanningValueLine extends StatelessWidget {
  const PlanningValueLine(
      {super.key, required this.label, required this.value, this.color});
  final String label, value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    return Container(
      decoration:
          BoxDecoration(border: Border(top: BorderSide(color: t.outline))),
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(children: [
        Expanded(child: Text(label, style: const TextStyle(fontSize: 14))),
        const SizedBox(width: 12),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(value,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: color ?? t.ink)),
          ),
        ),
      ]),
    );
  }
}

/// Botão em pílula com contorno, para as ações dos blocos.
class PlanningPillButton extends StatelessWidget {
  const PlanningPillButton(
      {super.key, required this.label, this.icon, required this.onPressed});
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.somia;
    final style = OutlinedButton.styleFrom(
      foregroundColor: t.ink,
      side: BorderSide(color: t.outline),
      shape: const StadiumBorder(),
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      textStyle: Theme.of(context)
          .textTheme
          .labelLarge
          ?.copyWith(fontSize: 13, fontWeight: FontWeight.w700),
    );
    return icon == null
        ? OutlinedButton(style: style, onPressed: onPressed, child: Text(label))
        : OutlinedButton.icon(
            style: style,
            onPressed: onPressed,
            icon: Icon(icon, size: 18),
            label: Text(label));
  }
}

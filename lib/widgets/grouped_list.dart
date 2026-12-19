import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../utils/app_theme.dart';
import '../utils/layout.dart';
import '../utils/theme_colors.dart';

/// Grupo de filas en una tarjeta redondeada, con un título arriba y una nota
/// abajo, como en los ajustes de iOS.
class GroupedSection extends StatelessWidget {
  const GroupedSection({
    super.key,
    this.header,
    this.footer,
    required this.children,
    this.dividerIndent = 60,
  });

  final String? header;
  final String? footer;
  final List<Widget> children;

  /// Dónde empieza la línea entre filas (después del ícono).
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (header != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 24, 32, 8),
            child: Semantics(
              header: true,
              child: Text(
                header!.toUpperCase(),
                style: AppText.footnote.copyWith(color: context.textMuted, letterSpacing: 0.4),
              ),
            ),
          )
        else
          const SizedBox(height: 20),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Material(
              color: context.groupedCard,
              child: Column(
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    children[i],
                    if (i < children.length - 1)
                      Divider(height: 0.5, thickness: 0.5, indent: dividerIndent, color: context.separator),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 8, 32, 0),
            child: Text(footer!, style: AppText.footnote.copyWith(color: context.textMuted)),
          ),
      ],
    );
  }
}

/// Fila de ajustes: ícono, título, subtítulo y a la derecha un valor, un control o una flecha.
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    this.value,
    this.trailing,
    this.onTap,
    this.showChevron = false,
    this.destructive = false,
  });

  final Widget? icon;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool showChevron;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final titleColor = destructive ? Theme.of(context).colorScheme.error : null;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              if (icon != null) ...[icon!, const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(title, style: AppText.body.copyWith(color: titleColor)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: AppText.footnote.copyWith(color: context.textMuted)),
                    ],
                  ],
                ),
              ),
              if (value != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: Text(value!, style: AppText.body.copyWith(color: context.textMuted)),
                ),
              if (trailing != null)
                Padding(padding: const EdgeInsetsDirectional.only(start: 8), child: trailing!),
              if (showChevron)
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 4),
                  child: Icon(Icons.chevron_right_rounded, size: 22, color: context.textFaint),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fila de ajustes con un interruptor. Toda la fila lo cambia.
class SettingsSwitchRow extends StatelessWidget {
  const SettingsSwitchRow({
    super.key,
    this.icon,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final Widget? icon;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: SettingsRow(
        icon: icon,
        title: title,
        subtitle: subtitle,
        onTap: onChanged == null ? null : () => onChanged!(!value),
        trailing: CupertinoSwitch(
          value: value,
          onChanged: onChanged,
          activeTrackColor: kSwitchOn,
        ),
      ),
    );
  }
}

/// Lista de grupos sobre el fondo gris de ajustes.
class GroupedListView extends StatelessWidget {
  const GroupedListView({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: context.groupedBackground,
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: readableSides(context, constraints.maxWidth).copyWith(bottom: bottom + 32),
          children: children,
        ),
      ),
    );
  }
}

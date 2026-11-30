import 'package:flutter/material.dart';
import '../app/theme.dart';
import 'agri_farm_background.dart';

/// Shared page primitives keep every workspace consistent at any window size.
class AgriPageHeader extends StatelessWidget {
  const AgriPageHeader(
      {super.key,
      required this.title,
      required this.subtitle,
      required this.icon,
      this.action});
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: AgriFarmBackground(
          banner: true,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Theme(
              data: Theme.of(context).copyWith(
                filledButtonTheme: FilledButtonThemeData(
                    style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AgriTheme.darkGreen,
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                )),
                textButtonTheme: TextButtonThemeData(
                    style: TextButton.styleFrom(foregroundColor: Colors.white)),
                outlinedButtonTheme: OutlinedButtonThemeData(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Color(0xFFCCE1CA)))),
              ),
              child: LayoutBuilder(builder: (context, constraints) {
                final heading = Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: .14),
                              borderRadius: BorderRadius.circular(16)),
                          child: Icon(icon, color: Colors.white, size: 25)),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(title,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(color: Colors.white)),
                            const SizedBox(height: 5),
                            Text(subtitle,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: const Color(0xFFE8F3DE))),
                          ])),
                    ]);
                if (action == null) return heading;
                if (constraints.maxWidth < 600) {
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        heading,
                        const SizedBox(height: 14),
                        action!,
                      ]);
                }
                return Row(children: [
                  Expanded(child: heading),
                  const SizedBox(width: 16),
                  action!
                ]);
              }),
            ),
          ),
        ),
      );
}

class AgriEmptyState extends StatelessWidget {
  const AgriEmptyState(
      {super.key,
      required this.title,
      required this.message,
      this.icon = Icons.inbox_outlined,
      this.action});
  final String title;
  final String message;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
          child: Padding(
        padding: const EdgeInsets.all(28),
        child: SizedBox(
            width: double.infinity,
            child: Column(children: [
              CircleAvatar(
                  radius: 28,
                  backgroundColor: AgriTheme.paleGreen,
                  child: Icon(icon, color: AgriTheme.darkGreen, size: 28)),
              const SizedBox(height: 16),
              Text(title,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(message,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AgriTheme.muted)),
              if (action != null) ...[const SizedBox(height: 16), action!],
            ])),
      ));
}

/// Fixed minimum height avoids the very short cards produced by aspect ratios
/// on phones. Height grows with accessibility text scaling.
class AgriResponsiveGrid extends StatelessWidget {
  const AgriResponsiveGrid(
      {super.key,
      required this.children,
      this.minItemWidth = 210,
      this.itemHeight = 160});
  final List<Widget> children;
  final double minItemWidth;
  final double itemHeight;

  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final columns =
            (constraints.maxWidth / minItemWidth).floor().clamp(1, 4);
        final height =
            itemHeight + (MediaQuery.textScalerOf(context).scale(16) - 16) * 4;
        return GridView(
          primary: false,
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              mainAxisExtent: height),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: children,
        );
      });
}

class AgriPanel extends StatelessWidget {
  const AgriPanel(
      {super.key,
      required this.title,
      required this.child,
      this.subtitle,
      this.action});
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
          child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                if (action != null) action!,
              ]),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: const TextStyle(color: AgriTheme.muted))
          ],
          const SizedBox(height: 20),
          child,
        ]),
      ));
}

class AgriQuickAction extends StatelessWidget {
  const AgriQuickAction(
      {super.key,
      required this.label,
      required this.icon,
      required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(icon, color: AgriTheme.darkGreen),
                      const Spacer(),
                      const Icon(Icons.arrow_outward,
                          size: 17, color: AgriTheme.muted)
                    ]),
                    const Spacer(),
                    Text(label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall),
                  ]),
            )),
      );
}

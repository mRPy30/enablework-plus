import 'package:flutter/material.dart';

/// Decorative portrait beside guidance. The message retains its reading order.
class CompanionMessage extends StatelessWidget {
  const CompanionMessage({required this.message, this.title, super.key});
  final String message;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final copy = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (title != null) ...[
          Semantics(
            header: true,
            child: Text(title!, style: theme.textTheme.titleLarge),
          ),
          const SizedBox(height: 4),
        ],
        Text(message, style: theme.textTheme.bodyMedium),
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: .5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: LayoutBuilder(
          builder: (context, box) {
            final narrow =
                box.maxWidth < 200 ||
                MediaQuery.textScalerOf(context).scale(16) >= 28;
            final portrait = Image.asset(
              'assets/guide/human-guide.png',
              width: narrow ? 56 : 78,
              height: narrow ? 56 : 84,
              excludeFromSemantics: true,
              fit: BoxFit.contain,
            );
            return narrow
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [portrait, const SizedBox(height: 8), copy],
                  )
                : Row(
                    children: [
                      portrait,
                      const SizedBox(width: 12),
                      Expanded(child: copy),
                    ],
                  );
          },
        ),
      ),
    );
  }
}

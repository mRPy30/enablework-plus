import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

enum BadgeTone { neutral, highlighted, attention }

class WorkspaceBadge extends StatelessWidget {
  const WorkspaceBadge(
    this.label, {
    required this.icon,
    this.tone = BadgeTone.neutral,
    super.key,
  });
  final String label;
  final IconData icon;
  final BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (fill, ink) = switch (tone) {
      BadgeTone.highlighted => (
        colors.primaryContainer,
        colors.onPrimaryContainer,
      ),
      BadgeTone.attention => (
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      BadgeTone.neutral => (colors.surfaceContainerLow, colors.onSurface),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(child: Icon(icon, color: ink, size: 16)),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: ink),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class BusyIndicator extends StatelessWidget {
  const BusyIndicator({required this.label, super.key});
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(
            // A still indicator remains visible for people who prefer reduced
            // motion. Hiding all progress feedback makes a live request look
            // as if the app has stopped responding.
            value: MediaQuery.disableAnimationsOf(context) ? .68 : null,
          ),
          const SizedBox(height: 12),
          Text(label, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    required this.title,
    required this.children,
    this.borderless = false,
    this.icon,
    this.itemSpacing = 8,
    super.key,
  });
  final String title;
  final List<Widget> children;
  final bool borderless;
  final double itemSpacing;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 16),
    shape: borderless
        ? RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.panel),
            side: BorderSide.none,
          )
        : null,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                _SectionIcon(icon!),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1),
          const SizedBox(height: 12),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0 &&
                itemSpacing > 0 &&
                children[i] is! SizedBox &&
                children[i - 1] is! SizedBox)
              SizedBox(height: itemSpacing),
            children[i],
          ],
        ],
      ),
    ),
  );
}

class _SectionIcon extends StatelessWidget {
  const _SectionIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(9),
          child: Icon(icon, size: 21, color: colors.onPrimaryContainer),
        ),
      ),
    );
  }
}

class WorkspaceError extends StatelessWidget {
  const WorkspaceError({
    required this.message,
    required this.onDismiss,
    super.key,
  });
  final String message;
  final VoidCallback onDismiss;
  @override
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(AppRadii.control),
    color: Theme.of(context).colorScheme.errorContainer,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onErrorContainer,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onDismiss,
              child: const Text('Dismiss'),
            ),
          ),
        ],
      ),
    ),
  );
}

class CareerHeading extends StatelessWidget {
  const CareerHeading(this.title, {this.icon, this.leading, super.key})
    : assert(icon == null || leading == null);
  final Widget? leading;
  final String title;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 18),
    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(AppRadii.panel),
    ),
    child: Row(
      children: [
        Container(
          width: 5,
          height: 26,
          decoration: BoxDecoration(
            color: AppColors.sunYellow,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 12),
        if (leading != null) ...[leading!, const SizedBox(width: 8)],
        if (icon != null) ...[
          Icon(icon, color: Theme.of(context).colorScheme.onPrimaryContainer),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// A compact, reusable status block for screens that are waiting on a live
/// backend resource. It keeps the authenticated app honest: unavailable data
/// is never replaced with invented jobs, scores, or recommendations.
class UnavailablePanel extends StatelessWidget {
  const UnavailablePanel({
    required this.title,
    required this.message,
    this.action,
    super.key,
  });
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.cloud_off_outlined, color: colors.primary, size: 28),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(message),
            if (action != null) ...[const SizedBox(height: 10), action!],
          ],
        ),
      ),
    );
  }
}

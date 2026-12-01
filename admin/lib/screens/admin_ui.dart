import 'package:flutter/material.dart';

/// Light, card-based design kit for the admin console.
/// Self-contained on purpose: it does not depend on admin_theme.dart or
/// admin_widgets.dart, so nothing existing can break.
abstract final class AdminUi {
  static const bg = Color(0xFFF3F5F9);
  static const surface = Colors.white;
  static const border = Color(0xFFE4E8F0);
  static const ink = Color(0xFF0F172A);
  static const muted = Color(0xFF64748B);
  static const primary = Color(0xFF0B3D91);
  static const primarySoft = Color(0xFFE8EEFB);
  static const tableHead = Color(0xFFF8FAFC);

  static BoxDecoration get cardDecoration => BoxDecoration(
    color: surface,
    borderRadius: BorderRadius.circular(16),
    border: Border.all(color: border),
    boxShadow: [
      BoxShadow(
        color: const Color(0xFF0F172A).withValues(alpha: .05),
        blurRadius: 18,
        offset: const Offset(0, 6),
      ),
    ],
  );

  static InputDecoration searchDecoration(String hint) => InputDecoration(
    hintText: hint,
    isDense: true,
    prefixIcon: const Icon(Icons.search, color: muted),
    filled: true,
    fillColor: tableHead,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: primary, width: 1.6),
    ),
  );

  static ButtonStyle get filledButton => FilledButton.styleFrom(
    backgroundColor: primary,
    foregroundColor: Colors.white,
    minimumSize: const Size(0, 44),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: const TextStyle(fontWeight: FontWeight.w600),
  );

  static ButtonStyle get outlinedButton => OutlinedButton.styleFrom(
    foregroundColor: ink,
    minimumSize: const Size(0, 44),
    side: const BorderSide(color: border),
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: const TextStyle(fontWeight: FontWeight.w600),
  );

  static ButtonStyle _small(Color fg, Color side) => OutlinedButton.styleFrom(
    foregroundColor: fg,
    minimumSize: const Size(0, 38),
    side: BorderSide(color: side),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
  );

  static ButtonStyle get smallOutlined =>
      _small(primary, const Color(0xFFCBD5E1));
  static ButtonStyle get dangerOutlined =>
      _small(const Color(0xFFBE123C), const Color(0xFFFECDD3));
  static ButtonStyle get successOutlined =>
      _small(const Color(0xFF047857), const Color(0xFFA7F3D0));
}

/// White rounded card with soft shadow.
class AdminCard extends StatelessWidget {
  const AdminCard({
    required this.child,
    this.padding = const EdgeInsets.all(20),
    super.key,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: AdminUi.cardDecoration,
    child: child,
  );
}

/// Page title + subtitle on the left, actions on the right (wraps on mobile).
class PageHeading extends StatelessWidget {
  const PageHeading({
    required this.title,
    required this.subtitle,
    this.actions = const [],
    super.key,
  });
  final String title, subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: AdminUi.ink,
            letterSpacing: -.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: const TextStyle(fontSize: 14, color: AdminUi.muted),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, box) {
        final buttons = Wrap(
          spacing: 10,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: actions,
        );
        if (actions.isEmpty) return text;
        if (box.maxWidth >= 760) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [Expanded(child: text), const SizedBox(width: 16), buttons],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [text, const SizedBox(height: 14), buttons],
        );
      },
    );
  }
}

/// Gradient KPI card (light-theme take on the reference's coloured tiles).
class GradientStatCard extends StatelessWidget {
  const GradientStatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.colors,
    super.key,
  });
  final String label, value;
  final IconData icon;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: colors,
      ),
      borderRadius: BorderRadius.circular(18),
      boxShadow: [
        BoxShadow(
          color: colors.last.withValues(alpha: .28),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ],
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label.toUpperCase(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .8,
                  color: Colors.white.withValues(alpha: .85),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  height: 1,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: .2),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: Colors.white),
        ),
      ],
    ),
  );
}

enum BadgeTone { success, info, warning, danger, neutral }

String statusLabel(Object? value) {
  final s = '${value ?? ''}'.replaceAll('_', ' ').trim();
  if (s.isEmpty) return '—';
  return s[0].toUpperCase() + s.substring(1);
}

BadgeTone statusTone(String? status) => switch (status) {
  'active' || 'published' || 'hired' => BadgeTone.success,
  'shortlisted' || 'submitted' => BadgeTone.info,
  'under_review' => BadgeTone.warning,
  'suspended' || 'rejected' => BadgeTone.danger,
  _ => BadgeTone.neutral,
};

/// Small pill with a coloured dot, e.g. Active / Suspended.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.label, {this.tone = BadgeTone.neutral, super.key});
  factory StatusBadge.status(String? status, {Key? key}) =>
      StatusBadge(statusLabel(status), tone: statusTone(status), key: key);

  final String label;
  final BadgeTone tone;

  (Color, Color) get _colors => switch (tone) {
    BadgeTone.success => (const Color(0xFF047857), const Color(0xFFD1FAE5)),
    BadgeTone.info => (const Color(0xFF1D4ED8), const Color(0xFFDBEAFE)),
    BadgeTone.warning => (const Color(0xFFB45309), const Color(0xFFFEF3C7)),
    BadgeTone.danger => (const Color(0xFFBE123C), const Color(0xFFFFE4E6)),
    BadgeTone.neutral => (const Color(0xFF475569), const Color(0xFFE2E8F0)),
  };

  @override
  Widget build(BuildContext context) {
    final (fg, bg) = _colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

/// Round avatar with the initials of [name].
class InitialAvatar extends StatelessWidget {
  const InitialAvatar(this.name, {this.size = 38, super.key});
  final String name;
  final double size;

  String get _initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    final first = parts.first[0];
    final second = parts.length > 1 ? parts[1][0] : '';
    return (first + second).toUpperCase();
  }

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      color: AdminUi.primarySoft,
      shape: BoxShape.circle,
    ),
    child: Text(
      _initials,
      style: TextStyle(
        fontSize: size * .36,
        fontWeight: FontWeight.w800,
        color: AdminUi.primary,
      ),
    ),
  );
}

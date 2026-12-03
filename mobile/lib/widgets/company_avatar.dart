import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The adjacent company name supplies the accessible label.
class CompanyAvatar extends StatelessWidget {
  const CompanyAvatar({this.logoUrl, super.key});
  final String? logoUrl;

  @override
  Widget build(BuildContext context) {
    final url = Uri.tryParse(logoUrl?.trim() ?? '');
    final hasImage =
        url != null && url.scheme == 'https' && url.host.isNotEmpty;
    const fallback = Center(
      child: Icon(Icons.business_rounded, size: 22, color: AppColors.royalBlue),
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 40,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xfff5f7fa),
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: ClipOval(
            child: hasImage
                ? Padding(
                    padding: const EdgeInsets.all(4),
                    child: Image.network(
                      url.toString(),
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                      frameBuilder: (_, child, frame, sync) =>
                          sync || frame != null ? child : fallback,
                      errorBuilder: (_, error, stack) => fallback,
                    ),
                  )
                : fallback,
          ),
        ),
      ),
    );
  }
}

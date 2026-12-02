import 'package:flutter/material.dart';

import '../models/career_preview.dart';
import '../models/seeker_workspace.dart';

class JobListingCard extends StatelessWidget {
  const JobListingCard(
    this.job, {
    required this.open,
    required this.actionLabel,
    required this.accessibility,
    this.sample = false,
    super.key,
  });
  final JobListing job;
  final VoidCallback open;
  final String actionLabel, accessibility;
  final bool sample;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final name = job.company.trim();
    final facts = [
      job.city,
      workArrangementLabels[job.arrangement] ?? job.arrangement,
      jobTypeLabels[job.employment] ?? job.employment,
    ].where((v) => v.trim().isNotEmpty);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (sample)
              Text('Sample listing', style: theme.textTheme.labelMedium),
            Row(
              children: [
                ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: colors.primaryContainer,
                    child: name.isEmpty
                        ? const Icon(Icons.business_outlined)
                        : Text(
                            name.characters.first.toUpperCase(),
                            style: theme.textTheme.titleSmall,
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(job.company, style: theme.textTheme.labelLarge),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Semantics(
              header: true,
              child: Text(
                job.title,
                style: theme.textTheme.titleLarge?.copyWith(
                  color: colors.primary,
                ),
              ),
            ),
            if (facts.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  facts.join(' · '),
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            const SizedBox(height: 10),
            Text(
              accessibility,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: open,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(
                  actionLabel,
                  semanticsLabel:
                      '$actionLabel: ${job.title} at ${job.company}',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

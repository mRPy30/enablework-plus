import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/career_preview.dart';
import '../models/seeker_workspace.dart';
import '../widgets/account_gesture_guide.dart';
import '../widgets/voice_guidance.dart';
import '../widgets/data_refresh.dart';
import '../widgets/workspace_widgets.dart';

class CompaniesScreen extends StatefulWidget {
  const CompaniesScreen({
    required this.loadCompanies,
    required this.onOpen,
    required this.onAccessLost,
    super.key,
  });

  final Future<List<CompanyListing>> Function() loadCompanies;
  final ValueChanged<CompanyListing> onOpen;
  final VoidCallback onAccessLost;

  @override
  State<CompaniesScreen> createState() => _CompaniesScreenState();
}

class _CompaniesScreenState extends State<CompaniesScreen> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  Future<List<CompanyListing>>? _request;
  bool _listening = false;

  List<CompanyListing> _matches(List<CompanyListing> items) {
    final words = _search.text.toLowerCase().trim().split(RegExp(r'\s+'));
    return items.where((company) {
      final text = '${company.name} ${company.location}'.toLowerCase();
      return words.every(text.contains);
    }).toList();
  }

  Future<void> _voiceSearch(List<CompanyListing> records) async {
    if (_listening) return;
    setState(() => _listening = true);
    try {
      final words = await const MethodChannel('enablework_plus/voice_search')
          .invokeMethod<String>('listen', {
            'prompt': 'Say a company name or location.',
          });
      if (!mounted || words == null) return;
      final query = words.trim();
      if (query.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No words recognized. Try again or type a name.'),
          ),
        );
        return;
      }
      setState(() {
        _search.value = TextEditingValue(
          text: query,
          selection: TextSelection.collapsed(offset: query.length),
        );
      });
      final count = _matches(records).length;
      await speakVoice(
        context,
        '$query. $count ${count == 1 ? "company" : "companies"} found.',
        automatic: true,
      );
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Voice search is unavailable. You can type a company name.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  Future<List<CompanyListing>> _load() async {
    try {
      return await widget.loadCompanies();
    } on WorkspaceFailure catch (e) {
      if (mounted && e.accessLost) widget.onAccessLost();
      rethrow;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<CompanyListing>>(
    future: _request ??= _load(),
    builder: (context, snapshot) {
      final companies = _matches(snapshot.data ?? const []);
      final loading = snapshot.connectionState != ConnectionState.done;
      return DataRefresh(
        label: 'Companies',
        reload: () async {
          if (!loading) _refresh();
          final rows = await (_request ??= _load());
          return rows.isEmpty
              ? 'No companies are available.'
              : 'Companies updated. ${rows.length} available.';
        },
        child: JobGuideList(
          page: 'Companies',
          enabled: VoiceScope.of(context),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            const CareerHeading('Companies', icon: Icons.apartment_rounded),
            TextField(
              controller: _search,
              focusNode: _focus,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                labelText: 'Search companies',
                hintText: 'Company name or location',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: !androidVoice && _search.text.isEmpty
                    ? null
                    : Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_search.text.isNotEmpty)
                            IconButton(
                              tooltip: 'Clear company search',
                              onPressed: () => setState(_search.clear),
                              icon: const Icon(Icons.clear),
                            ),
                          if (androidVoice)
                            IconButton(
                              tooltip: 'Search companies by voice',
                              onPressed:
                                  loading || snapshot.hasError || _listening
                                  ? null
                                  : () => _voiceSearch(snapshot.requireData),
                              icon: const Icon(Icons.mic),
                            ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 12),
            if (loading)
              const BusyIndicator(label: 'Loading companies')
            else if (snapshot.hasError)
              SectionCard(
                title: 'Companies could not be loaded',
                children: [
                  TextButton(
                    onPressed: _refresh,
                    child: const Text('Try again'),
                  ),
                ],
              )
            else ...[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      '${companies.length} ${companies.length == 1 ? 'company' : 'companies'}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              if (companies.isEmpty)
                Text(
                  snapshot.requireData.isEmpty
                      ? 'No companies are available to browse yet.'
                      : 'No companies match your search. Try another name or location.',
                ),
              for (final company in companies)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _CompanyCard(
                    company: company,
                    onOpen: () => widget.onOpen(company),
                  ),
                ),
            ],
          ],
        ),
      );
    },
  );

  void _refresh() => setState(() {
    _request = null;
  });
}

class _CompanyCard extends StatelessWidget {
  const _CompanyCard({required this.company, required this.onOpen});
  final CompanyListing company;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: TextButton(
        onPressed: onOpen,
        style: TextButton.styleFrom(
          alignment: Alignment.centerLeft,
          foregroundColor: colors.onSurface,
          padding: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
        ),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Icon(
                  Icons.apartment_rounded,
                  color: colors.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    company.name,
                    semanticsLabel: 'View company: ${company.name}',
                    style: theme.textTheme.titleMedium,
                  ),
                  if (company.location.isNotEmpty)
                    Text(company.location, style: theme.textTheme.bodyMedium),
                ],
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }
}

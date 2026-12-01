import 'package:flutter/material.dart';

import '../services/admin_repository.dart';

class CompanyEditor extends StatefulWidget {
  const CompanyEditor({super.key, required this.repository, this.company});
  final AdminDataSource repository;
  final Map<String, dynamic>? company;
  @override
  State<CompanyEditor> createState() => _CompanyEditorState();
}

class _CompanyEditorState extends State<CompanyEditor> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(
    text: widget.company?['company_name'] as String?,
  );
  late final city = TextEditingController(
    text: widget.company?['city'] as String?,
  );
  late final province = TextEditingController(
    text: widget.company?['province'] as String?,
  );
  bool saving = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    city.dispose();
    province.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await widget.repository.saveCompany(
        id: widget.company?['id'] as String?,
        name: name.text.trim(),
        city: city.text.trim(),
        province: province.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted)
        setState(() {
          saving = false;
          error =
              'Could not confirm the save. Check Companies before retrying.';
        });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: AlertDialog(
      title: Text(widget.company == null ? 'Add company' : 'Edit company'),
      scrollable: true,
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      content: Form(
        key: form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: name,
              enabled: !saving,
              maxLength: 180,
              decoration: const InputDecoration(labelText: 'Company name'),
              validator: (v) =>
                  (v ?? '').trim().isEmpty ? 'Enter a company name.' : null,
            ),
            TextFormField(
              controller: city,
              enabled: !saving,
              maxLength: 120,
              decoration: const InputDecoration(labelText: 'City (optional)'),
            ),
            TextFormField(
              controller: province,
              enabled: !saving,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Province (optional)',
              ),
            ),
            if (error != null) Semantics(liveRegion: true, child: Text(error!)),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: saving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: saving ? null : save,
          child: Text(saving ? 'Saving…' : 'Save company'),
        ),
      ],
    ),
  );
}

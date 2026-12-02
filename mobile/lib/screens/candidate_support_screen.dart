import 'fsl_section_guide.dart';

import 'package:flutter/material.dart';

import '../widgets/workspace_widgets.dart';

/// API boundary for application support. Employers never access this data.
abstract interface class CandidateSupportRepository {
  Future<List<CandidateMessage>> messages(String applicationId);
  Future<List<InterviewAppointment>> interviews(String applicationId);
  Future<List<AccommodationRequest>> requests(String applicationId);
  Future<void> sendMessage(String applicationId, String message);
  Future<void> requestAccommodation(
    String applicationId,
    String type,
    String details,
  );
}

class CandidateMessage {
  const CandidateMessage(
    this.body,
    this.sentAt, {
    required this.fromAdministrator,
  });
  final String body;
  final DateTime sentAt;
  final bool fromAdministrator;
}

class InterviewAppointment {
  const InterviewAppointment(
    this.when,
    this.location,
    this.status, {
    this.accessibilityNotes,
  });
  final DateTime when;
  final String location, status;
  final String? accessibilityNotes;
}

class AccommodationRequest {
  const AccommodationRequest(
    this.type,
    this.details,
    this.status, {
    this.adminNote,
  });
  final String type, details, status;
  final String? adminNote;
}

class CandidateSupportScreen extends StatefulWidget {
  const CandidateSupportScreen({
    required this.applicationId,
    required this.repository,
    super.key,
  });
  final String applicationId;
  final CandidateSupportRepository repository;
  @override
  State<CandidateSupportScreen> createState() => _CandidateSupportScreenState();
}

class _CandidateSupportScreenState extends State<CandidateSupportScreen> {
  final _message = TextEditingController();
  final _request = TextEditingController();
  String _type = 'interview_access';
  bool _busy = false;
  String? _notice;
  late Future<List<CandidateMessage>> _messages;
  late Future<List<InterviewAppointment>> _interviews;
  late Future<List<AccommodationRequest>> _requests;

  @override
  void initState() {
    super.initState();
    _messages = widget.repository.messages(widget.applicationId);
    _interviews = widget.repository.interviews(widget.applicationId);
    _requests = widget.repository.requests(widget.applicationId);
  }

  void _reloadMessages() => setState(() {
    _messages = widget.repository.messages(widget.applicationId);
  });

  void _reloadInterviews() => setState(() {
    _interviews = widget.repository.interviews(widget.applicationId);
  });

  void _reloadRequests() => setState(() {
    _requests = widget.repository.requests(widget.applicationId);
  });

  Future<void> _send() async {
    if (_message.text.trim().isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.sendMessage(
        widget.applicationId,
        _message.text.trim(),
      );
      _message.clear();
      if (mounted) {
        setState(() {
          _notice = 'Message sent.';
          _messages = widget.repository.messages(widget.applicationId);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = 'Your message could not be sent. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitRequest() async {
    if (_request.text.trim().isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.requestAccommodation(
        widget.applicationId,
        _type,
        _request.text.trim(),
      );
      _request.clear();
      if (mounted) {
        setState(() {
          _notice = 'Accommodation request sent.';
          _requests = widget.repository.requests(widget.applicationId);
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _notice = 'Your request could not be sent. Check your connection and try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _message.dispose();
    _request.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const CareerHeading('Application support', icon: Icons.forum_outlined),
      const FslSectionGuide(GuideSection.support),
      const Text(
        'Messages are handled by the System Administrator and relayed to the company when appropriate.',
      ),
      if (_notice != null)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Semantics(liveRegion: true, child: Text(_notice!)),
        ),
      _InterviewSection(future: _interviews, onRetry: _reloadInterviews),
      _AccommodationSection(
        future: _requests,
        request: _request,
        type: _type,
        busy: _busy,
        onTypeChanged: (value) => setState(() => _type = value ?? _type),
        onSend: _submitRequest,
        onRetry: _reloadRequests,
      ),
      _MessagesSection(
        future: _messages,
        message: _message,
        busy: _busy,
        onSend: _send,
        onRetry: _reloadMessages,
      ),
    ],
  );
}

class _InterviewSection extends StatelessWidget {
  const _InterviewSection({required this.future, required this.onRetry});
  final Future<List<InterviewAppointment>> future;
  final VoidCallback onRetry;

  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<List<InterviewAppointment>>(
    future: future,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const SectionCard(
          title: 'Interview schedule',
          children: [BusyIndicator(label: 'Loading interview schedule')],
        );
      }
      if (snapshot.hasError) {
        return _SupportError(
          title: 'Interview schedule unavailable',
          message: 'The interview schedule could not be loaded. Your application is still saved.',
          retryLabel: 'Retry interview schedule',
          onRetry: onRetry,
        );
      }
      final interviews = snapshot.requireData;
      return SectionCard(
        title: 'Interview schedule',
        children: interviews.isEmpty
            ? [const Text('No interview has been scheduled.')]
            : [
                for (final interview in interviews)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      MaterialLocalizations.of(context)
                              .formatFullDate(interview.when.toLocal()) +
                          ' · ' +
                          MaterialLocalizations.of(context).formatTimeOfDay(
                            TimeOfDay.fromDateTime(interview.when.toLocal()),
                          ),
                    ),
                    subtitle: Text(
                      [
                        _humanize(interview.status),
                        interview.location,
                        if (interview.accessibilityNotes?.trim().isNotEmpty ??
                            false)
                          interview.accessibilityNotes!.trim(),
                      ].join('\n'),
                    ),
                  ),
              ],
      );
    },
  );
}

class _AccommodationSection extends StatelessWidget {
  const _AccommodationSection({
    required this.future,
    required this.request,
    required this.type,
    required this.busy,
    required this.onTypeChanged,
    required this.onSend,
    required this.onRetry,
  });
  final Future<List<AccommodationRequest>> future;
  final TextEditingController request;
  final String type;
  final bool busy;
  final ValueChanged<String?> onTypeChanged;
  final VoidCallback onSend, onRetry;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Accommodation request',
    children: [
      DropdownButtonFormField<String>(
        isExpanded: true,
        initialValue: type,
        items: const [
          DropdownMenuItem(
            value: 'interview_access',
            child: Text('Interview access'),
          ),
          DropdownMenuItem(
            value: 'workplace_access',
            child: Text('Workplace access'),
          ),
          DropdownMenuItem(
            value: 'communication',
            child: Text('Communication'),
          ),
          DropdownMenuItem(value: 'other', child: Text('Other')),
        ],
        onChanged: busy ? null : onTypeChanged,
      ),
      TextField(
        controller: request,
        maxLength: 4000,
        minLines: 2,
        maxLines: 5,
        decoration: const InputDecoration(
          labelText: 'Describe the accommodation you need',
        ),
      ),
      FilledButton.tonal(
        onPressed: busy ? null : onSend,
        child: const Text('Send accommodation request'),
      ),
      FutureBuilder<List<AccommodationRequest>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.only(top: 12),
              child: BusyIndicator(label: 'Loading requests'),
            );
          }
          if (snapshot.hasError) {
            return _InlineSupportError(
              message: 'Your previous requests could not be loaded.',
              retryLabel: 'Retry requests',
              onRetry: onRetry,
            );
          }
          final requests = snapshot.requireData;
          if (requests.isEmpty) {
            return const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text('No accommodation requests yet.'),
            );
          }
          return Column(
            children: [
              for (final item in requests)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_humanize(item.type)),
                  subtitle: Text(
                    item.details +
                        (item.adminNote == null ? '' : '\n' + item.adminNote!),
                  ),
                  trailing: Text(_humanize(item.status)),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class _MessagesSection extends StatelessWidget {
  const _MessagesSection({
    required this.future,
    required this.message,
    required this.busy,
    required this.onSend,
    required this.onRetry,
  });
  final Future<List<CandidateMessage>> future;
  final TextEditingController message;
  final bool busy;
  final VoidCallback onSend, onRetry;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Messages',
    children: [
      FutureBuilder<List<CandidateMessage>>(
        future: future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const BusyIndicator(label: 'Loading messages');
          }
          if (snapshot.hasError) {
            return _InlineSupportError(
              message: 'Messages could not be loaded. You can still write a new one.',
              retryLabel: 'Retry messages',
              onRetry: onRetry,
            );
          }
          final messages = snapshot.requireData;
          if (messages.isEmpty) return const Text('No messages yet.');
          return Column(
            children: [
              for (final item in messages)
                Align(
                  alignment: item.fromAdministrator
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(item.body),
                  ),
                ),
            ],
          );
        },
      ),
      TextField(
        controller: message,
        maxLength: 4000,
        minLines: 2,
        maxLines: 4,
        decoration: const InputDecoration(
          labelText: 'Write a message to the administrator',
        ),
      ),
      FilledButton(
        onPressed: busy ? null : onSend,
        child: const Text('Send message'),
      ),
    ],
  );
}

class _SupportError extends StatelessWidget {
  const _SupportError({
    required this.title,
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });
  final String title, message, retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => SectionCard(
    title: title,
    children: [
      Text(message),
      TextButton(onPressed: onRetry, child: Text(retryLabel)),
    ],
  );
}

class _InlineSupportError extends StatelessWidget {
  const _InlineSupportError({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });
  final String message, retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(message),
        TextButton(onPressed: onRetry, child: Text(retryLabel)),
      ],
    ),
  );
}

String _humanize(String value) => value
    .split('_')
    .map(
      (part) => part.isEmpty ? part : part[0].toUpperCase() + part.substring(1),
    )
    .join(' ');

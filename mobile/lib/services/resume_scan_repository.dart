import '../models/seeker_workspace.dart';

class ResumeScanResult {
  const ResumeScanResult({
    required this.strengths,
    required this.missingSections,
    required this.skills,
    required this.readabilityNotes,
    required this.accessibilityNotes,
  });
  final List<String> strengths;
  final List<String> missingSections;
  final List<String> skills;
  final List<String> readabilityNotes;
  final List<String> accessibilityNotes;

  factory ResumeScanResult.fromJson(Map<String, dynamic> json) {
    List<String> values(String key) {
      final list = json[key];
      if (list is! List || list.any((value) => value is! String)) {
        throw const WorkspaceFailure(
          'The scanner returned an incomplete review. Please try again.',
        );
      }
      return list
          .cast<String>()
          .map((v) => v.trim())
          .where((v) => v.isNotEmpty)
          .toList(growable: false);
    }

    return ResumeScanResult(
      strengths: values('strengths'),
      missingSections: values('missing_sections'),
      skills: values('skills'),
      readabilityNotes: values('readability_notes'),
      accessibilityNotes: values('accessibility_notes'),
    );
  }
}

abstract interface class ResumeScanRepository {
  Future<ResumeScanResult> scanResume(String resumeId);
}

WorkspaceFailure resumeScanFailure(Object error) {
  if (error is WorkspaceFailure) return error;
  return const WorkspaceFailure(
    'Resume scanning is unavailable right now. Please try again later.',
  );
}

WorkspaceFailure scanRequestFailure(int status, Object? body) {
  final code = body is Map ? body['code'] : null;
  final error = body is Map ? body['error'] : null;
  if (code == 'scanner_quota_exhausted') {
    return const WorkspaceFailure(
      'The AI scanner has reached its usage quota. Your PDF is still saved. Contact the app administrator.',
    );
  }
  if (status == 429) {
    return const WorkspaceFailure(
      'The AI scanner has reached a usage limit. Try again later using the same uploaded PDF.',
    );
  }
  if (status == 401) {
    return const WorkspaceFailure(
      'Your session could not be verified. Sign in again to scan your resume.',
    );
  }
  if (status == 403) {
    return const WorkspaceFailure(
      'Open your resume list and select an available PDF to scan.',
    );
  }
  if (status == 503 && error == 'AI scanner is not configured') {
    return const WorkspaceFailure(
      'The resume scanner is still connecting to its secure AI service. Wait a moment, then try again.',
    );
  }
  return const WorkspaceFailure(
    'Resume scanning is unavailable right now. Your PDF is still saved. Please try again later.',
  );
}

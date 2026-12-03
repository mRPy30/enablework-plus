/// Shared presentation data. Offline records remain in the demo repository.
class JobListing {
  const JobListing(
    this.id,
    this.title,
    this.company,
    this.city,
    this.arrangement,
    this.employment,
    this.description,
    this.accessibility, {
    this.companyLogoUrl,
    this.qualifications = '',
    this.requiredSkills = const [],
    this.acceptingApplications = true,
    this.deadline,
  });
  final String id, title, company, city, arrangement, employment, description;
  final List<String> accessibility;
  final String? companyLogoUrl;
  final String qualifications;
  final List<String> requiredSkills;
  final bool acceptingApplications;
  final DateTime? deadline;

  bool matches(String search, String? work) {
    final words = search.toLowerCase().trim().split(RegExp(r'\s+'));
    final text = [
      title,
      company,
      city,
      ...requiredSkills,
      ...accessibility,
    ].join(' ').toLowerCase();
    return (work == null || work == arrangement) && words.every(text.contains);
  }
}

class CompanyListing {
  const CompanyListing({
    required this.id,
    required this.name,
    this.logoUrl,
    this.location = '',
    this.description = '',
  });

  final String id, name, location, description;
  final String? logoUrl;

  factory CompanyListing.fromJson(Map<String, dynamic> row) => CompanyListing(
    id: row['id'] as String,
    name: (row['company_name'] as String).trim(),
    logoUrl: row['logo_url'] as String?,
    location: [row['city'], row['province']]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(', '),
    description: (row['description'] as String?)?.trim() ?? '',
  );
}

class SeekerApplication {
  const SeekerApplication(
    this.job,
    this.resumeTitle,
    this.status,
    this.date, {
    this.id,
    this.resumeId,
  });
  final JobListing job;
  final String resumeTitle, status;
  final DateTime date;
  final String? id, resumeId;
}

/// Never provided by the authenticated production workspace.
abstract interface class CareerPreview {
  List<JobListing> get jobs;
  Future<List<SeekerApplication>> applications();
  bool alreadyApplied(JobListing job);
  void savePreview(JobListing job, String resumeId);
}

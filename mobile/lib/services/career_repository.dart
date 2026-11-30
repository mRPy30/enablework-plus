import '../models/career_preview.dart';
import '../models/seeker_workspace.dart';

typedef SubmissionReceipt = ({
  SeekerApplication application,
  bool newlySubmitted,
});

/// Authenticated operations only; CareerPreview remains the offline contract.
abstract interface class CareerRepository {
  Future<List<JobListing>> loadJobs();
  Future<JobListing> loadJob(String id);
  Future<List<SeekerApplication>> loadApplications();
  Future<SeekerApplication?> findApplication(String jobId);
  Future<SubmissionReceipt> submitApplication(String jobId, String resumeId);
}

abstract interface class CompanyDirectoryRepository {
  Future<List<CompanyListing>> loadCompanies();
  Future<List<JobListing>> loadCompanyJobs(String companyId);
}

class SubmissionUncertain extends WorkspaceFailure {
  const SubmissionUncertain()
    : super(
        'Submission could not be confirmed. Check application status before trying again.',
      );
}

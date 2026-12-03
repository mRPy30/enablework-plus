import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/seeker_workspace.dart';
import '../models/career_preview.dart';
import 'career_repository.dart';
import '../screens/candidate_support_screen.dart';
import 'auth_service.dart';
import 'resume_scan_repository.dart';
import 'job_match_repository.dart';
import 'notification_repository.dart';

abstract interface class PdfPicker {
  Future<PickedPdf?> pick();
}

class DevicePdfPicker implements PdfPicker {
  @override
  Future<PickedPdf?> pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (file == null) return null;
    return PickedPdf.read(
      file.readAsByteStream(),
      name: file.name,
      declaredSize: await file.length(),
    );
  }
}

abstract interface class ResumeBackend {
  Future<String> beginUpload(String title);
  Future<void> putPdf(String id, PickedPdf file);
  Future<void> finalize(String id);
  Future<void> remove(String id);
}

class ResumeLifecycle {
  ResumeLifecycle(this.backend);
  final ResumeBackend backend;
  Future<void> upload(
    String title,
    PickedPdf file,
    void Function(String) progress,
  ) async {
    file.validate();
    if (title.trim().isEmpty || title.trim().length > 180) {
      throw const WorkspaceFailure(
        'Enter a resume title of up to 180 characters.',
      );
    }
    progress('Preparing your upload');
    final id = await backend.beginUpload(title.trim());
    progress('Uploading your PDF');
    await backend.putPdf(id, file);
    progress('Validating your PDF');
    await backend.finalize(id);
    // On failure retain the pending record; a timeout may have completed server-side.
    // The list offers retry validation/removal. Never overwrite or silently delete.
  }
}

abstract interface class SeekerRepository {
  String get userId;
  Future<SeekerWorkspace> load();
  Future<void> saveProfile(SeekerProfile profile);
  Future<void> savePreferences(AccessibilityPreferences preferences);
  Future<void> uploadProfilePhoto(PickedImage image);
  Future<void> upload(
    String title,
    PickedPdf file,
    void Function(String) progress,
  );
  Future<void> retryValidation(String id);
  Future<void> setCurrent(String id);
  Future<void> remove(String id);
}

class SupabaseSeekerRepository
    implements
        SeekerRepository,
        ResumeBackend,
        CareerRepository,
        CompanyDirectoryRepository,
        CandidateSupportRepository,
        ResumeScanRepository,
        JobMatchRepository,
        NotificationRepository {
  SupabaseSeekerRepository(this.auth, this.userId);
  final AuthService auth;
  SupabaseClient get _client => auth.client;
  @override
  final String userId;
  final Map<String, String> _uploadPaths = {};

  late final SupabaseNotificationRepository _notifications =
      SupabaseNotificationRepository(_client, userId);

  @override
  Stream<List<SeekerNotification>> watchNotifications() =>
      _notifications.watchNotifications();

  @override
  Future<void> markNotificationRead(String notificationId) =>
      _notifications.markNotificationRead(notificationId);

  // Older deployments do not expose a logo column. Keep their original
  // projections and filters, including those for historical applications.
  bool _requestLogo = true;

  Future<T> _withCompanyLogo<T>(Future<T> Function() read) async {
    final attemptedLogo = _requestLogo;
    try {
      return await read();
    } on PostgrestException catch (error) {
      final missingLogo = (error.code == '42703' || error.code == 'PGRST204') &&
          error.message.contains('logo_url');
      if (!attemptedLogo || (!missingLogo && error.code != '42501')) rethrow;
      _requestLogo = false;
      return read();
    }
  }

  String get _logoField => _requestLogo ? ',logo_url' : '';
  String get _jobFields =>
      'id,title,description,qualifications,required_skills,'
      'city,province,work_arrangement,employment_type,accessibility_details,'
      'status,application_deadline,employers!inner(company_name,is_active$_logoField)';
  String get _applicationFields =>
      'id,job_seeker_id,resume_id,status,submitted_at,'
      'jobs($_jobFields),resumes(title)';

  JobListing _job(Map<String, dynamic> row) {
    final employer = row['employers'] as Map<String, dynamic>;
    final deadline = row['application_deadline'] == null
        ? null
        : DateTime.parse(row['application_deadline'] as String);
    final accessibility = (row['accessibility_details'] as String?)?.trim();
    return JobListing(
      row['id'] as String,
      row['title'] as String,
      employer['company_name'] as String,
      [
        row['city'],
        row['province'],
      ].whereType<String>().where((s) => s.isNotEmpty).join(', '),
      row['work_arrangement'] as String,
      row['employment_type'] as String,
      row['description'] as String,
      accessibility == null || accessibility.isEmpty
          ? const []
          : [accessibility],
      companyLogoUrl: employer['logo_url'] as String?,
      qualifications: row['qualifications'] as String,
      requiredSkills: List<String>.from(row['required_skills'] as List),
      acceptingApplications:
          row['status'] == 'published' &&
          employer['is_active'] == true &&
          (deadline == null || deadline.isAfter(DateTime.now().toUtc())),
      deadline: deadline,
    );
  }

  SeekerApplication _application(Map<String, dynamic> row) {
    if (row['job_seeker_id'] != userId) {
      throw const WorkspaceFailure('Please sign in again.', accessLost: true);
    }
    return SeekerApplication(
      _job(Map<String, dynamic>.from(row['jobs'] as Map)),
      (row['resumes'] as Map)['title'] as String,
      row['status'] as String,
      DateTime.parse(row['submitted_at'] as String),
      id: row['id'] as String,
      resumeId: row['resume_id'] as String,
    );
  }

  @override
  Future<List<CompanyListing>> loadCompanies() => _run(() async {
    final companies = <CompanyListing>[];
    for (var offset = 0; ; offset += 100) {
      await _guard();
      final rows = await _withCompanyLogo(() => _client.from('employers')
          .select('id,company_name,city,province,description$_logoField')
          .eq('is_active', true)
          .order('company_name').order('id').range(offset, offset + 99));
      companies.addAll(rows.map(CompanyListing.fromJson));
      if (rows.length < 100) return companies;
    }
  });

  @override
  Future<List<JobListing>> loadJobs() => _loadPublishedJobs();

  @override
  Future<List<JobListing>> loadCompanyJobs(String companyId) =>
      _loadPublishedJobs(companyId: companyId);

  Future<List<JobListing>> _loadPublishedJobs({String? companyId}) => _run(() async {
    final result = <JobListing>[];
    final now = DateTime.now().toUtc().toIso8601String();
    for (var offset = 0; ; offset += 100) {
      await _guard();
      final rows = await _withCompanyLogo(() async {
        var query = _client
            .from('jobs')
            .select(_jobFields)
            .eq('status', 'published')
            .eq('employers.is_active', true)
            .or('application_deadline.is.null,application_deadline.gt.$now');
        if (companyId != null) query = query.eq('employer_id', companyId);
        return query
            .order('published_at', ascending: false)
            .order('id')
            .range(offset, offset + 99);
      });
      result.addAll(rows.map(_job).where((job) => job.acceptingApplications));
      if (rows.length < 100) return result;
    }
  });

  @override
  Future<JobListing> loadJob(String id) => _run(() async {
    // No discovery filters: RLS deliberately permits an applicant's historical job.
    final row = await _withCompanyLogo(() => _client
        .from('jobs')
        .select(_jobFields)
        .eq('id', id)
        .maybeSingle());
    if (row == null) {
      throw const WorkspaceFailure(
        'This job is no longer available. Refresh the job list.',
      );
    }
    return _job(row);
  });

  @override
  Future<List<SeekerApplication>> loadApplications() => _run(() async {
    final result = <SeekerApplication>[];
    for (var offset = 0; ; offset += 100) {
      await _guard();
      final rows = await _withCompanyLogo(() => _client
          .from('applications')
          .select(_applicationFields)
          .eq('job_seeker_id', userId)
          .order('submitted_at', ascending: false)
          .order('id')
          .range(offset, offset + 99));
      result.addAll(rows.map(_application));
      if (rows.length < 100) return result;
    }
  });

  @override
  Future<SeekerApplication?> findApplication(String jobId) => _run(() async {
    final row = await _withCompanyLogo(() => _client
        .from('applications')
        .select(_applicationFields)
        .eq('job_seeker_id', userId)
        .eq('job_id', jobId)
        .maybeSingle());
    return row == null ? null : _application(row);
  });

  @override
  Future<SubmissionReceipt> submitApplication(
    String jobId,
    String resumeId,
  ) async {
    // Reconcile first, including after a previous timeout. Never retry a POST blindly.
    final existing = await findApplication(jobId);
    if (existing != null) return (application: existing, newlySubmitted: false);
    String? insertedId;
    await _guard();
    try {
      insertedId = await _client.rpc<String>(
        'submit_application',
        params: {'p_job_id': jobId, 'p_resume_id': resumeId},
      );
    } on PostgrestException catch (e) {
      if (e.code == '23514') {
        throw const WorkspaceFailure(
          'This job is no longer accepting applications. Refresh its details.',
        );
      }
      if (e.code == '42501') {
        await _guard();
        throw const WorkspaceFailure(
          'Select an available resume belonging to your account.',
        );
      }
      if (['PGRST301', 'PGRST302'].contains(e.code)) {
        throw const WorkspaceFailure('Please sign in again.', accessLost: true);
      }
      // Duplicate or server/transport failure: confirm the outcome by reading.
    } catch (_) {
      // Do not repeat the submission when the response is lost.
    }
    try {
      final result = await findApplication(jobId);
      if (result != null) return (application: result, newlySubmitted: insertedId != null && result.id == insertedId);
    } on WorkspaceFailure catch (e) {
      if (e.accessLost) rethrow;
    }
    throw const SubmissionUncertain();
  }

  @override
  Future<List<CandidateMessage>> messages(String applicationId) =>
      _run(() async {
        final rows = await _client
            .from('application_messages')
            .select('body,sender_id,created_at')
            .eq('application_id', applicationId)
            .order('created_at');
        return rows
            .map(
              (r) => CandidateMessage(
                r['body'] as String,
                DateTime.parse(r['created_at'] as String),
                fromAdministrator: r['sender_id'] != userId,
              ),
            )
            .toList();
      });
  @override
  Future<List<InterviewAppointment>> interviews(String applicationId) =>
      _run(() async {
        final rows = await _client
            .from('interviews')
            .select('scheduled_at,location_or_link,status,accessibility_notes')
            .eq('application_id', applicationId)
            .order('scheduled_at');
        return rows
            .map(
              (r) => InterviewAppointment(
                DateTime.parse(r['scheduled_at'] as String),
                r['location_or_link'] as String,
                r['status'] as String,
                accessibilityNotes: r['accessibility_notes'] as String?,
              ),
            )
            .toList();
      });
  @override
  Future<List<AccommodationRequest>> requests(String applicationId) =>
      _run(() async {
        final rows = await _client
            .from('accommodation_requests')
            .select('request_type,details,status,admin_note')
            .eq('application_id', applicationId)
            .order('created_at', ascending: false);
        return rows
            .map(
              (r) => AccommodationRequest(
                r['request_type'] as String,
                r['details'] as String,
                r['status'] as String,
                adminNote: r['admin_note'] as String?,
              ),
            )
            .toList();
      });
  @override
  Future<void> sendMessage(String applicationId, String message) =>
      _run(() async {
        await _client.from('application_messages').insert({
          'application_id': applicationId,
          'sender_id': userId,
          'body': message,
        });
      });
  @override
  Future<void> requestAccommodation(
    String applicationId,
    String type,
    String details,
  ) => _run(() async {
    await _client.from('accommodation_requests').insert({
      'application_id': applicationId,
      'job_seeker_id': userId,
      'request_type': type,
      'details': details,
    });
  });

  Future<void> _guard() async {
    if (auth.userId != userId) {
      throw const WorkspaceFailure(
        'Your session changed. Please sign in again.',
        accessLost: true,
      );
    }
    try {
      await auth.requireAccess();
    } on StateError {
      throw const WorkspaceFailure(
        'Your account access changed. Please sign in again.',
        accessLost: true,
      );
    }
    if (auth.userId != userId) {
      throw const WorkspaceFailure(
        'Your session changed. Please sign in again.',
        accessLost: true,
      );
    }
  }

  Future<T> _run<T>(Future<T> Function() operation) async {
    try {
      await _guard();
      final result = await operation();
      if (auth.userId != userId) {
        throw const WorkspaceFailure('Please sign in again.', accessLost: true);
      }
      return result;
    } on WorkspaceFailure {
      rethrow;
    } on AuthException {
      throw const WorkspaceFailure('Please sign in again.', accessLost: true);
    } on PostgrestException catch (e) {
      if (['42501', 'PGRST301', 'PGRST302'].contains(e.code)) {
        throw const WorkspaceFailure(
          'Your account access changed. Please sign in again.',
          accessLost: true,
        );
      }
      if (e.code == '40001') {
        throw const WorkspaceFailure(
          'Your profile changed elsewhere. Reload it before saving.',
        );
      }
      if (e.code == '23503') {
        throw const WorkspaceFailure('A submitted resume must be retained.');
      }
      throw const WorkspaceFailure(
        'Unable to save or load your information. Please try again.',
      );
    } on StorageException catch (e) {
      if (['401', '403'].contains(e.statusCode.toString())) {
        throw const WorkspaceFailure('Please sign in again.', accessLost: true);
      }
      throw const WorkspaceFailure(
        'The file operation could not finish. Refresh and try again.',
      );
    } on FunctionException catch (e) {
      if (e.status == 401 || e.status == 403) {
        throw const WorkspaceFailure('Please sign in again.', accessLost: true);
      }
      throw const WorkspaceFailure(
        'PDF validation could not finish. Refresh to retry validation or remove the incomplete upload.',
      );
    } catch (_) {
      throw const WorkspaceFailure('Connection unavailable. Please try again.');
    }
  }

  @override
  Future<SeekerWorkspace> load() => _run(() async {
    final values = await Future.wait<dynamic>([
      _client.rpc('my_job_seeker_profile'),
      _client
          .from('accessibility_preferences')
          .select(
            'text_scale,high_contrast,reduce_motion,accessibility_needs,'
            'enabled_features,preferences_reviewed,updated_at',
          )
          .eq('user_id', userId)
          .single(),
      _listResumes(),
      _client.rpc('my_application_counts'),
      _client
          .from('profile_photos')
          .select('storage_path,size_bytes')
          .eq('user_id', userId)
          .maybeSingle(),
    ]);
    final profile = SeekerProfile.fromJson(
      Map<String, dynamic>.from(values[0] as Map),
    );
    if (profile.userId != userId) {
      throw const WorkspaceFailure('Please sign in again.', accessLost: true);
    }
    final counts = <String, int>{};
    for (final item in values[3] as List) {
      final status = item['status'] as String;
      final total = (item['total'] as num).toInt();
      if (!applicationStatusLabels.containsKey(status) || total < 0) {
        throw const WorkspaceFailure('Application summary unavailable.');
      }
      counts[status] = total;
    }
    ProfilePhoto? photo;
    final photoRow = values[4] as Map<String, dynamic>?;
    if (photoRow != null) {
      final url = await _client.storage
          .from('profile-photos')
          .createSignedUrl(photoRow['storage_path'] as String, 3600);
      photo = ProfilePhoto(
        url: url,
        sizeBytes: (photoRow['size_bytes'] as num).toInt(),
      );
    }
    return SeekerWorkspace(
      profile: profile,
      preferences: AccessibilityPreferences.fromJson(
        Map<String, dynamic>.from(values[1] as Map),
      ),
      resumes: values[2] as List<ResumeRecord>,
      applicationCounts: counts,
      profilePhoto: photo,
    );
  });

  @override
  Future<void> uploadProfilePhoto(PickedImage image) => _run(() async {
    image.validate();
    final path = '$userId/avatar';
    await _client.storage
        .from('profile-photos')
        .uploadBinary(
          path,
          image.bytes,
          fileOptions: FileOptions(
            contentType: image.contentType,
            upsert: true,
          ),
        );
    try {
      await _client.rpc(
        'set_my_profile_photo',
        params: {
          'p_storage_path': path,
          'p_content_type': image.contentType,
          'p_size_bytes': image.bytes.length,
        },
      );
    } catch (_) {
      try {
        await _client.storage.from('profile-photos').remove([path]);
      } catch (_) {}
      rethrow;
    }
  });
  Future<List<ResumeRecord>> _listResumes() async {
    final result = <ResumeRecord>[];
    for (var offset = 0; ; offset += 100) {
      await _guard();
      final rows = await _client
          .from('resumes')
          .select(
            'id,title,upload_status,size_bytes,is_current,created_at,applications(id)',
          )
          .eq('job_seeker_id', userId)
          .order('created_at', ascending: false)
          .order('id')
          .limit(1, referencedTable: 'applications')
          .range(offset, offset + 99);
      result.addAll(rows.map(ResumeRecord.fromJson));
      if (rows.length < 100) break;
    }
    return result;
  }

  @override
  Future<void> saveProfile(SeekerProfile profile) => _run(() async {
    profile.validate();
    if (profile.userId != userId) {
      throw const WorkspaceFailure('Please sign in again.', accessLost: true);
    }
    await _client.rpc(
      'save_my_job_seeker_profile',
      params: {
        'p_profile': profile.identityJson,
        'p_details': profile.detailsJson,
        'p_expected_updated_at': profile.updatedAt,
      },
    );
  });
  @override
  Future<void> savePreferences(AccessibilityPreferences preferences) =>
      _run(() async {
        preferences.validate();
        if (preferences.updateJson.isEmpty) return;
        // Controller snapshots carry the read version. Legacy callers without
        // one get a version before their partial update; omitted new fields are
        // never written. The actual UPDATE is atomic and guarded by RLS + CAS.
        final version =
            preferences.updatedAt ??
            (await _client
                    .from('accessibility_preferences')
                    .select('updated_at')
                    .eq('user_id', userId)
                    .single())['updated_at']
                as String;
        await _guard();
        final result = await _client
            .from('accessibility_preferences')
            .update(preferences.updateJson)
            .eq('user_id', userId)
            .eq('updated_at', version)
            .select('user_id')
            .maybeSingle();
        if (result == null) {
          await _guard();
          throw const WorkspaceFailure(
            'Your accessibility preferences changed elsewhere. Reload before saving.',
          );
        }
      });
  @override
  Future<void> upload(
    String title,
    PickedPdf file,
    void Function(String) progress,
  ) => ResumeLifecycle(this).upload(title, file, progress);
  @override
  Future<String> beginUpload(String title) => _run(() async {
    final value = await _client.rpc(
      'begin_resume_upload',
      params: {'p_title': title},
    );
    final row = Map<String, dynamic>.from(
      value is List ? value.single as Map : value as Map,
    );
    if (row['job_seeker_id'] != userId) {
      throw const WorkspaceFailure('Please sign in again.', accessLost: true);
    }
    final id = row['id'] as String;
    _uploadPaths[id] = row['storage_path'] as String;
    return id;
  });
  @override
  Future<void> putPdf(String id, PickedPdf file) => _run(() async {
    file.validate();
    final path = _uploadPaths[id];
    if (path == null) throw const WorkspaceFailure('Start a new upload.');
    await _client.storage
        .from('resumes')
        .uploadBinary(
          path,
          file.bytes,
          fileOptions: const FileOptions(
            contentType: 'application/pdf',
            upsert: false,
            cacheControl: '0',
          ),
        );
    _uploadPaths.remove(id);
  });
  @override
  Future<void> finalize(String id) => _run(() async {
    final response = await _client.functions.invoke(
      'resume-finalize',
      body: {'resume_id': id},
    );
    if (response.status != 200) {
      throw const WorkspaceFailure(
        'PDF validation could not finish. Try again from the resume list.',
      );
    }
  });

  @override
  Future<ResumeScanResult> scanResume(String resumeId) => _run(() async {
    try {
      final response = await _client.functions.invoke(
        'resume-scan',
        body: {'resume_id': resumeId},
      );
      final body = response.data;
      if (response.status != 200) {
        throw scanRequestFailure(response.status, body);
      }
      if (body is! Map ||
          body['status'] != 'completed' ||
          body['result'] is! Map) {
        throw const WorkspaceFailure(
          'The scanner returned an incomplete review. Please try again.',
        );
      }
      return ResumeScanResult.fromJson(
        Map<String, dynamic>.from(body['result'] as Map),
      );
    } on FunctionException catch (e) {
      throw scanRequestFailure(e.status, e.details);
    }
  });

  @override
  Future<JobMatchResult> matchJob(String jobId) => _run(() async {
    try {
      final response = await _client.functions.invoke(
        'job-match',
        body: {'job_id': jobId},
      );
      final body = response.data;
      if (body is Map && body['result'] is Map && response.status == 200) {
        return JobMatchResult.fromJson(
          Map<String, dynamic>.from(body['result'] as Map),
        );
      }
    } on FunctionException catch (error) {
      if (error.status == 401 || error.status == 403) {
        throw const WorkspaceFailure(
          'Access to this review could not be verified. Sign in again and reopen the job.',
        );
      }
      if (error.status == 404 &&
          error.details is Map &&
          error.details['error'] == 'Published job unavailable') {
        throw const WorkspaceFailure(
          'The job or your seeker profile is unavailable. Refresh Jobs and check your profile.',
        );
      }
    }
    final job = await loadJob(jobId);
    if (!job.acceptingApplications) {
      throw const WorkspaceFailure(
        'This job is no longer open. Refresh the job list.',
      );
    }
    final details = await _client
        .from('job_seeker_profiles')
        .select('skills')
        .eq('user_id', userId)
        .single();
    return JobMatchResult.compareSkills(
      job,
      List<String>.from(details['skills'] as List),
    );
  });
  @override
  Future<void> retryValidation(String id) => finalize(id);
  @override
  Future<void> setCurrent(String id) => _run(() async {
    await _client.rpc('set_current_resume', params: {'p_resume_id': id});
  });
  @override
  Future<void> remove(String id) => _run(() async {
    final path = await _client.rpc(
      'begin_resume_deletion',
      params: {'p_resume_id': id},
    ) as String;
    await _guard();
    await _client.storage.from('resumes').remove([path]);
    await _guard();
    await _client.rpc('complete_resume_deletion', params: {'p_resume_id': id});
    _uploadPaths.remove(id);
  });
}

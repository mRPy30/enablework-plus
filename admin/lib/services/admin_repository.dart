import 'auth_service.dart';
import '../models/account_profile.dart';

/// Uses the signed-in administrator session; database RLS remains authoritative.
abstract interface class AdminDataSource {
  Future<void> saveCompany({
    String? id,
    required String name,
    required String city,
    required String province,
  });
  Future<void> editSeeker(String id, String name, String phone);
  Future<String> createAccount(String name, String email, {String? companyId});
  Future<void> setSeekerStatus(String id, String status);
  Future<Map<String, int>> counts();
  Future<List<Map<String, dynamic>>> records(String section, int page);
}

class AdminRepository implements AdminDataSource {
  AdminRepository(this.auth);
  final AuthService auth;

  @override
  Future<Map<String, int>> counts() async {
    await auth.requireAccess();
    final client = auth.client;
    final counts = await Future.wait([
      client.from('profiles').count().eq('role', 'job_seeker'),
      client.from('employers').count().eq('is_active', true),
      client.from('jobs').count().eq('status', 'published'),
      client.from('applications').count(),
    ]).timeout(const Duration(seconds: 20));
    return Map.fromIterables([
      'PWD job seekers',
      'Active companies',
      'Published jobs',
      'Applications',
    ], counts);
  }

  @override
  Future<List<Map<String, dynamic>>> records(String section, int page) async {
    await auth.requireAccess();
    final client = auth.client;
    final start = page * 25;
    final query = switch (section) {
      'seekers' =>
        client
            .from('profiles')
            .select('id,full_name,phone,account_status,created_at')
            .eq('role', 'job_seeker')
            .order('created_at', ascending: false)
            .order('id')
            .range(start, start + 24),
      'companies' =>
        client
            .from('employers')
            .select('id,company_name,city,province,is_active')
            .order('company_name')
            .order('id')
            .range(start, start + 24),
      'jobs' =>
        client
            .from('jobs')
            .select(
              'id,title,status,employment_type,work_arrangement,employers(company_name)',
            )
            .order('created_at', ascending: false)
            .order('id')
            .range(start, start + 24),
      'applications' =>
        client
            .from('applications')
            .select(
              'id,status,submitted_at,jobs(title),job_seeker_profiles(profiles(full_name))',
            )
            .order('submitted_at', ascending: false)
            .order('id')
            .range(start, start + 24),
      _ => throw ArgumentError('Unsupported administrator section'),
    };
    return await query.timeout(const Duration(seconds: 20));
  }

  @override
  Future<void> saveCompany({
    String? id,
    required String name,
    required String city,
    required String province,
  }) async {
    final profile = await auth.requireAccess();
    if (profile.role != AppRole.systemAdministrator)
      throw StateError('Administrator access required.');
    final fields = {
      'company_name': name.trim(),
      'city': city.trim().isEmpty ? null : city.trim(),
      'province': province.trim().isEmpty ? null : province.trim(),
    };
    final companies = auth.client.from('employers');
    if (id == null) {
      await companies.insert(fields).select('id').single();
    } else {
      await companies.update(fields).eq('id', id).select('id').single();
    }
  }

  @override
  Future<void> editSeeker(String id, String name, String phone) async {
    await auth.client.rpc(
      'admin_edit_seeker_contact',
      params: {'p_id': id, 'p_name': name, 'p_phone': phone},
    );
  }

  @override
  Future<String> createAccount(
    String name,
    String email, {
    String? companyId,
  }) async {
    final response = await auth.client.functions.invoke(
      'provision-account',
      body: {
        'full_name': name,
        'email': email,
        'role': companyId == null ? 'job_seeker' : 'employer',
        if (companyId != null) 'company_id': companyId,
      },
    );
    return response.data['message'] as String;
  }

  @override
  Future<void> setSeekerStatus(String id, String status) async {
    await auth.requireAccess();
    await auth.client.rpc(
      'set_job_seeker_status',
      params: {'p_user_id': id, 'p_status': status},
    );
  }

  Future<void> updateApplicationStatus(
    String applicationId,
    String status,
  ) async {
    await auth.requireAccess();
    await auth.client.rpc(
      'set_application_status',
      params: {'p_application_id': applicationId, 'p_status': status},
    );
  }
}

import 'package:supabase_flutter/supabase_flutter.dart';

class SeekerNotification {
  const SeekerNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.message,
    required this.createdAt,
    this.jobId,
    this.applicationId,
    this.invitationId,
    this.readAt,
  });

  final String id;
  final String kind;
  final String title;
  final String message;
  final DateTime createdAt;
  final String? jobId;
  final String? applicationId;
  final String? invitationId;
  final DateTime? readAt;

  bool get unread => readAt == null;

  factory SeekerNotification.fromJson(Map<String, dynamic> row) =>
      SeekerNotification(
        id: row['id'] as String,
        kind: row['kind'] as String,
        title: row['title'] as String,
        message: row['message'] as String,
        createdAt: DateTime.parse(row['created_at'] as String),
        jobId: row['job_id'] as String?,
        applicationId: row['application_id'] as String?,
        invitationId: row['invitation_id'] as String?,
        readAt: row['read_at'] == null
            ? null
            : DateTime.parse(row['read_at'] as String),
      );
}

abstract interface class NotificationRepository {
  Stream<List<SeekerNotification>> watchNotifications();
  Future<void> markNotificationRead(String notificationId);
}

class SupabaseNotificationRepository implements NotificationRepository {
  SupabaseNotificationRepository(this.client, this.userId);

  final SupabaseClient client;
  final String userId;

  @override
  Stream<List<SeekerNotification>> watchNotifications() => client
      .from('seeker_notifications')
      .stream(primaryKey: ['id'])
      .eq('recipient_id', userId)
      .order('created_at', ascending: false)
      .map(
        (rows) => rows
            .map(
              (row) =>
                  SeekerNotification.fromJson(Map<String, dynamic>.from(row)),
            )
            .toList(growable: false),
      );

  @override
  Future<void> markNotificationRead(String notificationId) => client
      .from('seeker_notifications')
      .update({'read_at': DateTime.now().toUtc().toIso8601String()})
      .eq('id', notificationId)
      .eq('recipient_id', userId);
}

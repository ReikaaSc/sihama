import 'dart:typed_data';

class AdminDashboardSummary {
  const AdminDashboardSummary({
    required this.totalAccounts,
    required this.pendingVerifications,
    required this.activeAccounts,
    required this.inactiveAccounts,
  });

  final int totalAccounts;
  final int pendingVerifications;
  final int activeAccounts;
  final int inactiveAccounts;
}

class AdminAccount {
  const AdminAccount({
    required this.userId,
    required this.email,
    required this.name,
    required this.role,
    required this.status,
    required this.region,
    required this.phone,
    required this.createdAt,
  });

  final String userId;
  final String email;
  final String name;
  final String role;
  final String status;
  final String region;
  final String phone;
  final DateTime createdAt;
}

class VerificationDocumentUpload {
  const VerificationDocumentUpload({
    required this.type,
    required this.fileName,
    required this.mimeType,
    required this.bytes,
  });

  final String type;
  final String fileName;
  final String mimeType;
  final Uint8List bytes;
}

class VerificationDocument {
  const VerificationDocument({
    required this.type,
    required this.fileName,
    required this.path,
    required this.mimeType,
  });

  final String type;
  final String fileName;
  final String path;
  final String mimeType;
}

class VerificationRequest {
  const VerificationRequest({
    required this.id,
    required this.userId,
    required this.email,
    required this.name,
    required this.targetRole,
    required this.status,
    required this.details,
    required this.documents,
    required this.submittedAt,
    this.rejectionReason,
    this.reviewedAt,
  });

  final String id;
  final String userId;
  final String email;
  final String name;
  final String targetRole;
  final String status;
  final Map<String, Object?> details;
  final List<VerificationDocument> documents;
  final DateTime submittedAt;
  final String? rejectionReason;
  final DateTime? reviewedAt;
}

class AdminActivity {
  const AdminActivity({
    required this.id,
    required this.actorName,
    required this.action,
    required this.detail,
    required this.createdAt,
  });

  final int id;
  final String actorName;
  final String action;
  final Map<String, Object?> detail;
  final DateTime createdAt;
}

abstract interface class AdminRepository {
  Future<AdminDashboardSummary> getDashboardSummary();

  Future<List<AdminAccount>> getAccounts();

  Future<List<VerificationRequest>> getVerificationRequests();

  Future<List<AdminActivity>> getActivity();

  Future<void> submitVerificationRequest({
    required String targetRole,
    required Map<String, Object?> details,
    required List<VerificationDocumentUpload> documents,
  });

  Future<void> reviewVerification({
    required String requestId,
    required bool approved,
    String? rejectionReason,
  });

  Future<void> setAccountStatus({
    required String userId,
    required String status,
    String? reason,
  });

  Future<String> createDocumentUrl(String path);
}

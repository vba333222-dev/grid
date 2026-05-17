enum ExpenseCategory {
  travel,
  meals,
  equipment,
  supplies,
  lodging,
  fuel,
  communication,
  miscellaneous,
}

enum ExpenseApprovalStatus {
  draft,
  submitted,
  approved,
  rejected,
  resubmitted,
}

class ExpenseEntry {
  final String id;
  final String title;
  final String? description;
  final double amount;
  final String currency;
  final ExpenseCategory category;
  final ExpenseApprovalStatus approvalStatus;
  final DateTime expenseDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? receiptPath;
  final String? receiptUploadId;
  final String? receiptRemoteUrl;
  final double? latitude;
  final double? longitude;
  final String? projectId;
  final String? taskId;
  final bool isSynced;
  final String? syncMutationId;
  final String? rejectionReason;
  final int version;

  const ExpenseEntry({
    required this.id,
    required this.title,
    this.description,
    required this.amount,
    this.currency = 'USD',
    required this.category,
    this.approvalStatus = ExpenseApprovalStatus.draft,
    required this.expenseDate,
    required this.createdAt,
    required this.updatedAt,
    this.receiptPath,
    this.receiptUploadId,
    this.receiptRemoteUrl,
    this.latitude,
    this.longitude,
    this.projectId,
    this.taskId,
    this.isSynced = false,
    this.syncMutationId,
    this.rejectionReason,
    this.version = 1,
  });

  factory ExpenseEntry.fromJson(Map<String, dynamic> json) {
    return ExpenseEntry(
      id: json['id'] as String,
      title: json['title'] as String,
      description: json['description'] as String?,
      amount: (json['amount'] as num).toDouble(),
      currency: json['currency'] as String? ?? 'USD',
      category: ExpenseCategory.values.firstWhere(
        (e) => e.name.toUpperCase() == (json['category'] as String?)?.toUpperCase(),
        orElse: () => ExpenseCategory.miscellaneous,
      ),
      approvalStatus: ExpenseApprovalStatus.values.firstWhere(
        (e) => e.name.toUpperCase() == (json['approvalStatus'] as String?)?.toUpperCase(),
        orElse: () => ExpenseApprovalStatus.draft,
      ),
      expenseDate: DateTime.parse(json['expenseDate'] as String),
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      receiptPath: json['receiptPath'] as String?,
      receiptUploadId: json['receiptUploadId'] as String?,
      receiptRemoteUrl: json['receiptRemoteUrl'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      projectId: json['projectId'] as String?,
      taskId: json['taskId'] as String?,
      isSynced: json['isSynced'] as bool? ?? false,
      syncMutationId: json['syncMutationId'] as String?,
      rejectionReason: json['rejectionReason'] as String?,
      version: (json['version'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'amount': amount,
      'currency': currency,
      'category': category.name.toUpperCase(),
      'approvalStatus': approvalStatus.name.toUpperCase(),
      'expenseDate': expenseDate.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'receiptPath': receiptPath,
      'receiptUploadId': receiptUploadId,
      'receiptRemoteUrl': receiptRemoteUrl,
      'latitude': latitude,
      'longitude': longitude,
      'projectId': projectId,
      'taskId': taskId,
      'isSynced': isSynced,
      'syncMutationId': syncMutationId,
      'rejectionReason': rejectionReason,
      'version': version,
    };
  }

  factory ExpenseEntry.fromDbMap(Map<String, dynamic> map) {
    return ExpenseEntry(
      id: map['id'] as String,
      title: map['title'] as String,
      description: map['description'] as String?,
      amount: (map['amount'] as num).toDouble(),
      currency: map['currency'] as String? ?? 'USD',
      category: ExpenseCategory.values.firstWhere(
        (e) => e.name.toUpperCase() == (map['category'] as String).toUpperCase(),
        orElse: () => ExpenseCategory.miscellaneous,
      ),
      approvalStatus: ExpenseApprovalStatus.values.firstWhere(
        (e) => e.name.toUpperCase() == (map['approval_status'] as String).toUpperCase(),
        orElse: () => ExpenseApprovalStatus.draft,
      ),
      expenseDate: DateTime.fromMillisecondsSinceEpoch(map['expense_date'] as int, isUtc: true),
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int, isUtc: true),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(map['updated_at'] as int, isUtc: true),
      receiptPath: map['receipt_path'] as String?,
      receiptUploadId: map['receipt_upload_id'] as String?,
      receiptRemoteUrl: map['receipt_remote_url'] as String?,
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      projectId: map['project_id'] as String?,
      taskId: map['task_id'] as String?,
      isSynced: (map['is_synced'] as int) == 1,
      syncMutationId: map['sync_mutation_id'] as String?,
      rejectionReason: map['rejection_reason'] as String?,
      version: (map['version'] as num?)?.toInt() ?? 1,
    );
  }

  Map<String, dynamic> toDbMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'amount': amount,
      'currency': currency,
      'category': category.name.toUpperCase(),
      'approval_status': approvalStatus.name.toUpperCase(),
      'expense_date': expenseDate.millisecondsSinceEpoch,
      'created_at': createdAt.millisecondsSinceEpoch,
      'updated_at': updatedAt.millisecondsSinceEpoch,
      'receipt_path': receiptPath,
      'receipt_upload_id': receiptUploadId,
      'receipt_remote_url': receiptRemoteUrl,
      'latitude': latitude,
      'longitude': longitude,
      'project_id': projectId,
      'task_id': taskId,
      'is_synced': isSynced ? 1 : 0,
      'sync_mutation_id': syncMutationId,
      'rejection_reason': rejectionReason,
      'version': version,
    };
  }

  ExpenseEntry copyWith({
    String? id,
    String? title,
    String? description,
    double? amount,
    String? currency,
    ExpenseCategory? category,
    ExpenseApprovalStatus? approvalStatus,
    DateTime? expenseDate,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? receiptPath,
    String? receiptUploadId,
    String? receiptRemoteUrl,
    double? latitude,
    double? longitude,
    String? projectId,
    String? taskId,
    bool? isSynced,
    String? syncMutationId,
    String? rejectionReason,
    int? version,
  }) {
    return ExpenseEntry(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      amount: amount ?? this.amount,
      currency: currency ?? this.currency,
      category: category ?? this.category,
      approvalStatus: approvalStatus ?? this.approvalStatus,
      expenseDate: expenseDate ?? this.expenseDate,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      receiptPath: receiptPath ?? this.receiptPath,
      receiptUploadId: receiptUploadId ?? this.receiptUploadId,
      receiptRemoteUrl: receiptRemoteUrl ?? this.receiptRemoteUrl,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      projectId: projectId ?? this.projectId,
      taskId: taskId ?? this.taskId,
      isSynced: isSynced ?? this.isSynced,
      syncMutationId: syncMutationId ?? this.syncMutationId,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      version: version ?? this.version,
    );
  }
}

/// Represents an audit log entry for financial mutation history.
class ExpenseAuditEntry {
  final String id;
  final String expenseId;
  final String action;
  final String? fieldChanged;
  final String? previousValue;
  final String? newValue;
  final DateTime performedAt;
  final String performedBy;

  const ExpenseAuditEntry({
    required this.id,
    required this.expenseId,
    required this.action,
    this.fieldChanged,
    this.previousValue,
    this.newValue,
    required this.performedAt,
    this.performedBy = 'local_user',
  });

  Map<String, dynamic> toDbMap() {
    return {
      'id': id,
      'expense_id': expenseId,
      'action': action,
      'field_changed': fieldChanged,
      'previous_value': previousValue,
      'new_value': newValue,
      'performed_at': performedAt.millisecondsSinceEpoch,
      'performed_by': performedBy,
    };
  }

  factory ExpenseAuditEntry.fromDbMap(Map<String, dynamic> map) {
    return ExpenseAuditEntry(
      id: map['id'] as String,
      expenseId: map['expense_id'] as String,
      action: map['action'] as String,
      fieldChanged: map['field_changed'] as String?,
      previousValue: map['previous_value'] as String?,
      newValue: map['new_value'] as String?,
      performedAt: DateTime.fromMillisecondsSinceEpoch(map['performed_at'] as int, isUtc: true),
      performedBy: map['performed_by'] as String? ?? 'local_user',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'expenseId': expenseId,
      'action': action,
      'fieldChanged': fieldChanged,
      'previousValue': previousValue,
      'newValue': newValue,
      'performedAt': performedAt.toIso8601String(),
      'performedBy': performedBy,
    };
  }
}

int asInt(dynamic v, [int fallback = 0]) {
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String) {
    final i = int.tryParse(v);
    if (i != null) return i;
    final d = double.tryParse(v);
    if (d != null) return d.round();
  }
  return fallback;
}

int? asIntOrNull(dynamic v) {
  if (v == null) return null;
  if (v is int) return v;
  if (v is num) return v.round();
  if (v is String && v.trim().isNotEmpty) {
    return int.tryParse(v) ?? double.tryParse(v)?.round();
  }
  return null;
}

double asDouble(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? fallback;
  return fallback;
}

double? asDoubleOrNull(dynamic v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  if (v is String && v.trim().isNotEmpty) return double.tryParse(v);
  return null;
}

bool asBool(dynamic v, [bool fallback = false]) {
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v is String) {
    final s = v.trim().toLowerCase();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
  }
  return fallback;
}

String asString(dynamic v, [String fallback = '']) {
  if (v == null) return fallback;
  return v.toString();
}

String? asStringOrNull(dynamic v) {
  if (v == null) return null;
  final s = v.toString();
  return s.isEmpty ? null : s;
}

Map<String, dynamic> asMap(dynamic v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return Map<String, dynamic>.from(v);
  return <String, dynamic>{};
}

List<dynamic> asList(dynamic v) => v is List ? v : const [];

class LocalAttachment {
  const LocalAttachment({
    required this.path,
    required this.name,
    required this.mimeType,
    this.sizeBytes,
  });

  final String path;
  final String name;
  final String mimeType;
  final int? sizeBytes;

  Map<String, dynamic> toJson() => {
        'path': path,
        'name': name,
        'mimeType': mimeType,
        if (sizeBytes != null) 'sizeBytes': sizeBytes,
      };

  factory LocalAttachment.fromJson(Map<String, dynamic> json) =>
      LocalAttachment(
        path: asString(json['path']),
        name: asString(json['name'], 'attachment'),
        mimeType: asString(json['mimeType'], 'application/octet-stream'),
        sizeBytes: asIntOrNull(json['sizeBytes']),
      );
}

class UserModel {
  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    this.phone,
    this.upiId,
    this.avatarUrl,
    this.defaultCurrency = 'INR',
    this.timezone = 'Asia/Kolkata',
    this.darkMode = false,
  });

  final int id;
  final String name;
  final String email;
  final String? phone;
  final String? upiId;
  final String? avatarUrl;
  final String defaultCurrency;
  final String timezone;
  final bool darkMode;

  factory UserModel.fromJson(Map<String, dynamic> json) => UserModel(
        id: asInt(json['id']),
        name: asString(json['name']),
        email: asString(json['email']),
        phone: asStringOrNull(json['phone'] ?? json['mobile']),
        upiId: asStringOrNull(json['upi_id']),
        avatarUrl: asStringOrNull(json['avatar_url']),
        defaultCurrency: asString(
          json['default_currency'] ?? json['preferred_currency'],
          'INR',
        ),
        timezone: asString(json['timezone'], 'Asia/Kolkata'),
        darkMode: json.containsKey('dark_mode')
            ? asBool(json['dark_mode'])
            : asString(json['theme']).toLowerCase() == 'dark',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'mobile': phone,
        'upi_id': upiId,
        'avatar_url': avatarUrl,
        'preferred_currency': defaultCurrency,
        'timezone': timezone,
        'theme': darkMode ? 'dark' : 'light',
      };
}

class AuthSession {
  const AuthSession({required this.user, required this.token});
  final UserModel user;
  final String token;
}

class CategoryModel {
  const CategoryModel({
    required this.id,
    required this.name,
    required this.icon,
    required this.color,
    this.isDefault = false,
    this.sortOrder = 0,
  });

  final int id;
  final String name;
  final String icon;
  final String color;
  final bool isDefault;
  final int sortOrder;

  factory CategoryModel.fromJson(Map<String, dynamic> json) => CategoryModel(
        id: asInt(json['id']),
        name: asString(json['name'], 'General'),
        icon: asString(json['icon'], 'receipt'),
        color: asString(json['color'], '#0F766E'),
        isDefault: asBool(json['is_default']),
        sortOrder: asInt(json['sort_order']),
      );
}

class TripMemberModel {
  const TripMemberModel({
    required this.id,
    this.userId,
    required this.displayName,
    this.email,
    this.phone,
    this.upiId,
    this.avatarUrl,
    required this.role,
    this.isPlaceholder = false,
    this.isActive = true,
    this.joinedAt,
  });

  final int id;
  final int? userId;
  final String displayName;
  final String? email;
  final String? phone;
  final String? upiId;
  final String? avatarUrl;
  final String role;
  final bool isPlaceholder;
  final bool isActive;
  final String? joinedAt;

  bool get isAdmin => role == 'owner' || role == 'admin';

  factory TripMemberModel.fromJson(Map<String, dynamic> json) {
    final userObj = json['user'] is Map ? asMap(json['user']) : null;
    return TripMemberModel(
      id: asInt(json['id']),
      userId: asIntOrNull(json['user_id'] ?? userObj?['id']),
      displayName: asString(
        json['display_name'] ?? json['nickname'] ?? userObj?['name'],
        'Member',
      ),
      email: asStringOrNull(json['email'] ?? userObj?['email']),
      phone: asStringOrNull(json['phone'] ?? userObj?['phone']),
      upiId: asStringOrNull(json['upi_id'] ?? userObj?['upi_id']),
      avatarUrl: asStringOrNull(json['avatar_url'] ?? userObj?['avatar_url']),
      role: asString(json['role'], 'member'),
      isPlaceholder: asBool(json['is_placeholder']),
      isActive: json.containsKey('status')
          ? asString(json['status'], 'active') == 'active'
          : json.containsKey('is_active')
              ? asBool(json['is_active'], true)
              : true,
      joinedAt: asStringOrNull(json['joined_at']),
    );
  }
}

class TripPermissions {
  const TripPermissions({
    this.role = 'member',
    this.isOwner = false,
    this.isAdmin = false,
    this.canEditTrip = false,
    this.canDeleteTrip = false,
    this.canManageMembers = false,
    this.canManageCategories = false,
    this.canManageBudgets = false,
    this.canAddExpense = true,
    this.canRecordSettlement = true,
    this.canViewReports = true,
    this.canExportReports = false,
    this.canCloseTrip = false,
    this.canReopenTrip = false,
  });

  final String role;
  final bool isOwner;
  final bool isAdmin;
  final bool canEditTrip;
  final bool canDeleteTrip;
  final bool canManageMembers;
  final bool canManageCategories;
  final bool canManageBudgets;
  final bool canAddExpense;
  final bool canRecordSettlement;
  final bool canViewReports;
  final bool canExportReports;
  final bool canCloseTrip;
  final bool canReopenTrip;

  factory TripPermissions.fromJson(Map<String, dynamic> json) =>
      TripPermissions(
        role: asString(json['role'], 'member'),
        isOwner: asBool(json['is_owner']),
        isAdmin: asBool(json['is_admin']),
        canEditTrip: asBool(json['can_edit_trip']),
        canDeleteTrip: asBool(json['can_delete_trip']),
        canManageMembers: asBool(json['can_manage_members']),
        canManageCategories: asBool(json['can_manage_categories']),
        canManageBudgets: asBool(json['can_manage_budgets']),
        canAddExpense:
            json.containsKey('can_add_expense') ? asBool(json['can_add_expense'], true) : true,
        canRecordSettlement: json.containsKey('can_record_settlement')
            ? asBool(json['can_record_settlement'], true)
            : true,
        canViewReports: json.containsKey('can_view_reports')
            ? asBool(json['can_view_reports'], true)
            : true,
        canExportReports: asBool(json['can_export_reports']),
        canCloseTrip: asBool(json['can_close_trip']),
        canReopenTrip: asBool(json['can_reopen_trip']),
      );
}

class TripModel {
  const TripModel({
    required this.id,
    required this.name,
    this.description,
    this.destination,
    this.startDate,
    this.endDate,
    this.currency = 'INR',
    this.budgetMinor = 0,
    this.perPersonBudgetMinor = 0,
    this.status = 'active',
    this.effectiveStatus = 'active',
    this.simplifyDebts = true,
    this.defaultSplitMethod = 'equal',
    this.isFundEnabled = false,
    this.inviteCode,
    this.memberCount = 0,
    this.myRole = 'member',
    this.isReadOnly = false,
    this.permissions = const TripPermissions(),
    this.members = const [],
    this.categories = const [],
  });

  final int id;
  final String name;
  final String? description;
  final String? destination;
  final String? startDate;
  final String? endDate;
  final String currency;
  final int budgetMinor;
  final int perPersonBudgetMinor;
  final String status;
  final String effectiveStatus;
  final bool simplifyDebts;
  final String defaultSplitMethod;
  final bool isFundEnabled;
  final String? inviteCode;
  final int memberCount;
  final String myRole;
  final bool isReadOnly;
  final TripPermissions permissions;
  final List<TripMemberModel> members;
  final List<CategoryModel> categories;

  factory TripModel.fromJson(Map<String, dynamic> json) {
    final membersList = asList(json['members'])
        .map((e) => TripMemberModel.fromJson(asMap(e)))
        .toList();
    final categoriesList = asList(json['categories'])
        .map((e) => CategoryModel.fromJson(asMap(e)))
        .toList();
    final perms = json['permissions'] is Map
        ? TripPermissions.fromJson(asMap(json['permissions']))
        : const TripPermissions();
    final settings = asMap(json['settings']);
    return TripModel(
      id: asInt(json['id']),
      name: asString(json['name'], 'Trip'),
      description: asStringOrNull(json['description']),
      destination: asStringOrNull(json['destination']),
      startDate: asStringOrNull(json['start_date']),
      endDate: asStringOrNull(json['end_date']),
      currency: asString(json['currency'], 'INR'),
      budgetMinor: asInt(json['planned_budget_minor'] ?? json['budget_minor']),
      perPersonBudgetMinor: asInt(json['per_person_budget_minor']),
      status: asString(json['status'], 'active'),
      effectiveStatus:
          asString(json['effective_status'] ?? json['status'], 'active'),
      simplifyDebts: json.containsKey('simplify_debts')
          ? asBool(json['simplify_debts'], true)
          : settings.containsKey('simplify_debts')
              ? asBool(settings['simplify_debts'], true)
              : true,
      defaultSplitMethod: asString(
        json['default_split_method'] ?? settings['default_split_method'],
        'equal',
      ),
      isFundEnabled: asBool(json['is_fund_enabled'] ?? settings['is_fund_enabled']),
      inviteCode: asStringOrNull(json['invite_code']),
      memberCount: asInt(
        json['members_count'] ?? json['member_count'],
        membersList.length,
      ),
      myRole: asString(json['my_role'] ?? perms.role, 'member'),
      isReadOnly: asBool(json['is_read_only']),
      permissions: perms,
      members: membersList,
      categories: categoriesList,
    );
  }
}

class ExpensePayerModel {
  const ExpensePayerModel({
    this.id,
    this.tripMemberId,
    this.memberName,
    this.payerType = 'member',
    required this.amountMinor,
    required this.amountBaseMinor,
  });

  final int? id;
  final int? tripMemberId;
  final String? memberName;
  final String payerType;
  final int amountMinor;
  final int amountBaseMinor;

  factory ExpensePayerModel.fromJson(Map<String, dynamic> json) {
    final m = json['trip_member'] ?? json['member'];
    final mMap = m is Map ? asMap(m) : null;
    return ExpensePayerModel(
      id: asIntOrNull(json['id']),
      tripMemberId: asIntOrNull(
        json['member_id'] ?? json['trip_member_id'] ?? mMap?['id'],
      ),
      memberName: asStringOrNull(
        json['display_name'] ??
            json['member_name'] ??
            mMap?['display_name'] ??
            mMap?['nickname'],
      ),
      payerType: asString(json['payer_type'], 'member'),
      amountMinor: asInt(json['amount_minor']),
      amountBaseMinor: asInt(
        json['amount_base_minor'] ?? json['base_amount_minor'],
        asInt(json['amount_minor']),
      ),
    );
  }
}

class ExpenseSplitModel {
  const ExpenseSplitModel({
    this.id,
    required this.tripMemberId,
    this.memberName,
    this.splitType,
    this.shareValue,
    required this.owedMinor,
    required this.owedBaseMinor,
  });

  final int? id;
  final int tripMemberId;
  final String? memberName;
  final String? splitType;
  final num? shareValue;
  final int owedMinor;
  final int owedBaseMinor;

  factory ExpenseSplitModel.fromJson(Map<String, dynamic> json) {
    final m = json['trip_member'] ?? json['member'];
    final mMap = m is Map ? asMap(m) : null;
    final owed = asInt(json['owed_minor'] ?? json['amount_minor']);
    return ExpenseSplitModel(
      id: asIntOrNull(json['id']),
      tripMemberId: asInt(
        json['member_id'] ?? json['trip_member_id'] ?? mMap?['id'],
      ),
      memberName: asStringOrNull(
        json['display_name'] ??
            json['member_name'] ??
            mMap?['display_name'] ??
            mMap?['nickname'],
      ),
      splitType: asStringOrNull(json['split_type']),
      shareValue: json['share_value'] is num
          ? json['share_value'] as num
          : json['percentage'] is num
              ? (json['percentage'] as num) * 100
              : json['shares'] is num
                  ? json['shares'] as num
                  : json['adjustment_minor'] is num
                      ? json['adjustment_minor'] as num
                      : num.tryParse(asString(json['share_value'])),
      owedMinor: owed,
      owedBaseMinor: asInt(
        json['owed_base_minor'] ?? json['base_amount_minor'],
        owed,
      ),
    );
  }
}

class ExpenseItemModel {
  const ExpenseItemModel({
    this.id,
    required this.name,
    required this.quantity,
    required this.unitPriceMinor,
    this.discountMinor = 0,
    required this.totalMinor,
    this.memberIds = const [],
  });

  final int? id;
  final String name;
  final double quantity;
  final int unitPriceMinor;
  final int discountMinor;
  final int totalMinor;
  final List<int> memberIds;

  factory ExpenseItemModel.fromJson(Map<String, dynamic> json) {
    final rawMembers = asList(json['member_ids'] ?? json['members']);
    final ids = rawMembers
        .map((e) => e is Map ? asInt(e['trip_member_id'] ?? e['id']) : asInt(e))
        .where((e) => e > 0)
        .toList();
    return ExpenseItemModel(
      id: asIntOrNull(json['id']),
      name: asString(json['name'], 'Item'),
      quantity: asDouble(json['quantity'], 1),
      unitPriceMinor: asInt(json['unit_price_minor']),
      discountMinor: asInt(json['discount_minor']),
      totalMinor: asInt(json['total_minor']),
      memberIds: ids,
    );
  }
}

class ReceiptModel {
  const ReceiptModel({
    required this.id,
    this.expenseId,
    this.originalFilename,
    this.mimeType,
    this.fileSizeBytes = 0,
    this.fileUrl,
    this.uploadedAt,
  });

  final int id;
  final int? expenseId;
  final String? originalFilename;
  final String? mimeType;
  final int fileSizeBytes;
  final String? fileUrl;
  final String? uploadedAt;

  bool get isPdf => (mimeType ?? '').toLowerCase().contains('pdf');

  factory ReceiptModel.fromJson(Map<String, dynamic> json) => ReceiptModel(
        id: asInt(json['id']),
        expenseId: asIntOrNull(json['expense_id']),
        originalFilename: asStringOrNull(json['original_filename']),
        mimeType: asStringOrNull(json['mime_type']),
        fileSizeBytes: asInt(json['file_size_bytes']),
        fileUrl: asStringOrNull(json['file_url'] ?? json['url']),
        uploadedAt: asStringOrNull(json['uploaded_at'] ?? json['created_at']),
      );
}

class RefundModel {
  const RefundModel({
    required this.id,
    required this.amountMinor,
    required this.currency,
    this.refundDate,
    this.reason,
    this.isVoided = false,
  });

  final int id;
  final int amountMinor;
  final String currency;
  final String? refundDate;
  final String? reason;
  final bool isVoided;

  factory RefundModel.fromJson(Map<String, dynamic> json) => RefundModel(
        id: asInt(json['id']),
        amountMinor: asInt(json['amount_minor']),
        currency: asString(json['currency'], 'INR'),
        refundDate: asStringOrNull(json['refund_date']),
        reason: asStringOrNull(json['reason']),
        isVoided: asBool(json['is_voided']) || json['voided_at'] != null,
      );
}

class ExpenseCommentModel {
  const ExpenseCommentModel({
    required this.id,
    required this.body,
    required this.authorName,
    this.userId,
    this.createdAt,
  });

  final int id;
  final String body;
  final String authorName;
  final int? userId;
  final String? createdAt;

  factory ExpenseCommentModel.fromJson(Map<String, dynamic> json) {
    final userMap = json['user'] is Map ? asMap(json['user']) : null;
    final memberMap =
        json['trip_member'] is Map ? asMap(json['trip_member']) : null;
    return ExpenseCommentModel(
      id: asInt(json['id']),
      body: asString(json['body']),
      authorName: asString(
        userMap?['name'] ?? memberMap?['display_name'] ?? json['author_name'],
        'Member',
      ),
      userId: asIntOrNull(json['user_id'] ?? userMap?['id']),
      createdAt: asStringOrNull(json['created_at']),
    );
  }
}

class ExpenseModel {
  const ExpenseModel({
    required this.id,
    required this.tripId,
    this.categoryId,
    this.category,
    required this.title,
    this.notes,
    required this.amountMinor,
    required this.currency,
    this.amountBaseMinor = 0,
    this.baseCurrency = 'INR',
    this.exchangeRateScaled,
    required this.expenseDate,
    this.expenseTime,
    this.splitMethod = 'equal',
    this.paymentMethod = 'upi',
    this.merchantName,
    this.locationName,
    this.latitude,
    this.longitude,
    this.dayNumber,
    this.payersSummary,
    this.payers = const [],
    this.splits = const [],
    this.items = const [],
    this.receipts = const [],
    this.refunds = const [],
    this.commentsCount = 0,
    this.refundedTotalMinor = 0,
    this.deletedAt,
    this.createdAt,
  });

  final int id;
  final int tripId;
  final int? categoryId;
  final CategoryModel? category;
  final String title;
  final String? notes;
  final int amountMinor;
  final String currency;
  final int amountBaseMinor;
  final String baseCurrency;
  final int? exchangeRateScaled;
  final String expenseDate;
  final String? expenseTime;
  final String splitMethod;
  final String paymentMethod;
  final String? merchantName;
  final String? locationName;
  final double? latitude;
  final double? longitude;
  final int? dayNumber;
  final String? payersSummary;
  final List<ExpensePayerModel> payers;
  final List<ExpenseSplitModel> splits;
  final List<ExpenseItemModel> items;
  final List<ReceiptModel> receipts;
  final List<RefundModel> refunds;
  final int commentsCount;
  final int refundedTotalMinor;
  final String? deletedAt;
  final String? createdAt;

  factory ExpenseModel.fromJson(Map<String, dynamic> json) {
    final payers = asList(json['payers'])
        .map((e) => ExpensePayerModel.fromJson(asMap(e)))
        .toList();
    final derivedPayerSummary = asStringOrNull(json['payers_summary']) ??
        (payers.isEmpty
            ? null
            : payers.length == 1
                ? 'Paid by ${payers.first.payerType == 'fund' ? 'Fund' : (payers.first.memberName ?? 'Member')}'
                : '${payers.length} payers');
    return ExpenseModel(
      id: asInt(json['id']),
      tripId: asInt(json['trip_id']),
      categoryId: asIntOrNull(
        json['category_id'] ??
            (json['category'] is Map ? json['category']['id'] : null),
      ),
      category: json['category'] is Map
          ? CategoryModel.fromJson(asMap(json['category']))
          : null,
      title: asString(json['title'], 'Expense'),
      notes: asStringOrNull(json['notes']),
      amountMinor: asInt(json['amount_minor']),
      currency: asString(json['currency'], 'INR'),
      amountBaseMinor: asInt(
        json['amount_base_minor'] ?? json['base_amount_minor'],
        asInt(json['amount_minor']),
      ),
      baseCurrency: asString(json['base_currency'], 'INR'),
      exchangeRateScaled: asIntOrNull(json['exchange_rate_scaled']),
      expenseDate:
          asString(json['expense_date'] ?? json['transaction_date']),
      expenseTime: asStringOrNull(
        json['expense_time'] ?? json['transaction_time'],
      ),
      splitMethod: asString(json['split_method'], 'equal'),
      paymentMethod: asString(json['payment_method'], 'upi'),
      merchantName: asStringOrNull(json['merchant_name']),
      locationName: asStringOrNull(json['location_name']),
      latitude: asDoubleOrNull(json['latitude']),
      longitude: asDoubleOrNull(json['longitude']),
      dayNumber: asIntOrNull(json['day_number']),
      payersSummary: derivedPayerSummary,
      payers: payers,
        splits: asList(json['splits'])
            .map((e) => ExpenseSplitModel.fromJson(asMap(e)))
            .toList(),
        items: asList(json['items'])
            .map((e) => ExpenseItemModel.fromJson(asMap(e)))
            .toList(),
        receipts: asList(json['receipts'])
            .map((e) => ReceiptModel.fromJson(asMap(e)))
            .toList(),
        refunds: asList(json['refunds'])
            .map((e) => RefundModel.fromJson(asMap(e)))
            .toList(),
        commentsCount: asInt(json['comments_count']),
        refundedTotalMinor: asInt(json['refunded_total_minor']),
        deletedAt: asStringOrNull(json['deleted_at']),
        createdAt: asStringOrNull(json['created_at']),
      );
  }
}

class BalanceMemberModel {
  const BalanceMemberModel({
    required this.memberId,
    this.userId,
    required this.displayName,
    this.avatarUrl,
    this.upiId,
    required this.paidMinor,
    required this.owedMinor,
    required this.settledOutMinor,
    required this.settledInMinor,
    required this.netMinor,
    this.isActive = true,
  });

  final int memberId;
  final int? userId;
  final String displayName;
  final String? avatarUrl;
  final String? upiId;
  final int paidMinor;
  final int owedMinor;
  final int settledOutMinor;
  final int settledInMinor;
  final int netMinor;
  final bool isActive;

  factory BalanceMemberModel.fromJson(Map<String, dynamic> json) {
    final m = json['member'] is Map ? asMap(json['member']) : null;
    return BalanceMemberModel(
      memberId: asInt(json['member_id'] ?? json['trip_member_id'] ?? m?['id']),
      userId: asIntOrNull(json['user_id'] ?? m?['user_id']),
      displayName: asString(
        json['display_name'] ?? m?['display_name'] ?? m?['nickname'],
        'Member',
      ),
      avatarUrl: asStringOrNull(json['avatar_url'] ?? m?['avatar_url']),
      upiId: asStringOrNull(json['upi_id'] ?? m?['upi_id']),
      paidMinor: asInt(json['paid_minor']),
      owedMinor: asInt(json['owed_minor'] ?? json['share_minor']),
      settledOutMinor:
          asInt(json['settled_out_minor'] ?? json['settlements_sent_minor']),
      settledInMinor:
          asInt(json['settled_in_minor'] ?? json['settlements_received_minor']),
      netMinor: asInt(json['net_minor']),
      isActive: json.containsKey('status')
          ? asString(json['status'], 'active') == 'active'
          : json.containsKey('is_active')
              ? asBool(json['is_active'], true)
              : true,
    );
  }
}

class DebtSuggestionModel {
  const DebtSuggestionModel({
    required this.fromMemberId,
    required this.fromName,
    this.fromUpiId,
    required this.toMemberId,
    required this.toName,
    this.toUpiId,
    required this.amountMinor,
  });

  final int fromMemberId;
  final String fromName;
  final String? fromUpiId;
  final int toMemberId;
  final String toName;
  final String? toUpiId;
  final int amountMinor;

  factory DebtSuggestionModel.fromJson(Map<String, dynamic> json) {
    final fromMap = json['from'] is Map ? asMap(json['from']) : null;
    final toMap = json['to'] is Map ? asMap(json['to']) : null;
    return DebtSuggestionModel(
      fromMemberId:
          asInt(json['from_member_id'] ?? fromMap?['id'] ?? fromMap?['member_id']),
      fromName: asString(
        json['from_name'] ??
            fromMap?['display_name'] ??
            fromMap?['name'],
        'Member',
      ),
      fromUpiId: asStringOrNull(json['from_upi_id'] ?? fromMap?['upi_id']),
      toMemberId:
          asInt(json['to_member_id'] ?? toMap?['id'] ?? toMap?['member_id']),
      toName: asString(
        json['to_name'] ?? toMap?['display_name'] ?? toMap?['name'],
        'Member',
      ),
      toUpiId: asStringOrNull(json['to_upi_id'] ?? toMap?['upi_id']),
      amountMinor: asInt(json['amount_minor']),
    );
  }
}

class BalancesModel {
  const BalancesModel({
    required this.currency,
    this.totalSpentMinor = 0,
    this.totalExpensesCount = 0,
    this.unsplitEqualExpensesCount = 0,
    this.members = const [],
    this.simplifiedDebts = const [],
    this.pairwiseDebts = const [],
    this.simplified = true,
  });

  final String currency;
  final int totalSpentMinor;
  final int totalExpensesCount;
  final int unsplitEqualExpensesCount;
  final List<BalanceMemberModel> members;
  final List<DebtSuggestionModel> simplifiedDebts;
  final List<DebtSuggestionModel> pairwiseDebts;
  final bool simplified;

  factory BalancesModel.fromJson(Map<String, dynamic> json) {
    final inner = json['balances'] is Map ? asMap(json['balances']) : json;
    final members = asList(inner['members'] ?? json['members'])
        .map((e) => BalanceMemberModel.fromJson(asMap(e)))
        .toList();
    final computedSpent = members.fold<int>(0, (s, m) => s + m.paidMinor);
    return BalancesModel(
      currency: asString(json['currency'] ?? inner['currency'], 'INR'),
      totalSpentMinor: asInt(
        json['total_spent_minor'] ?? inner['total_spent_minor'],
        computedSpent,
      ),
      totalExpensesCount: asInt(
        json['total_expenses_count'] ?? inner['total_expenses_count'],
      ),
      unsplitEqualExpensesCount: asInt(
        json['unsplit_equal_expenses_count'] ??
            inner['unsplit_equal_expenses_count'],
      ),
      members: members,
      simplifiedDebts: asList(
        inner['simplified_debts'] ??
            json['simplified_debts'] ??
            inner['suggestions'] ??
            json['suggestions'],
      ).map((e) => DebtSuggestionModel.fromJson(asMap(e))).toList(),
      pairwiseDebts: asList(inner['pairwise_debts'] ?? json['pairwise_debts'])
          .map((e) => DebtSuggestionModel.fromJson(asMap(e)))
          .toList(),
      simplified:
          json.containsKey('simplified') ? asBool(json['simplified'], true) : true,
    );
  }
}

class SettlementModel {
  const SettlementModel({
    required this.id,
    required this.tripId,
    required this.fromMemberId,
    required this.fromName,
    required this.toMemberId,
    required this.toName,
    required this.amountMinor,
    required this.currency,
    this.paymentMethod = 'upi',
    this.paymentDate,
    this.reference,
    this.notes,
    this.status = 'confirmed',
    this.screenshotUrl,
    this.createdAt,
  });

  final int id;
  final int tripId;
  final int fromMemberId;
  final String fromName;
  final int toMemberId;
  final String toName;
  final int amountMinor;
  final String currency;
  final String paymentMethod;
  final String? paymentDate;
  final String? reference;
  final String? notes;
  final String status;
  final String? screenshotUrl;
  final String? createdAt;

  factory SettlementModel.fromJson(Map<String, dynamic> json) {
    final fromMap = json['from_member'] is Map
        ? asMap(json['from_member'])
        : json['from'] is Map
            ? asMap(json['from'])
            : null;
    final toMap = json['to_member'] is Map
        ? asMap(json['to_member'])
        : json['to'] is Map
            ? asMap(json['to'])
            : null;
    return SettlementModel(
      id: asInt(json['id']),
      tripId: asInt(json['trip_id']),
      fromMemberId: asInt(json['from_member_id'] ?? fromMap?['id']),
      fromName: asString(
        json['from_name'] ?? fromMap?['display_name'] ?? 'Member',
      ),
      toMemberId: asInt(json['to_member_id'] ?? toMap?['id']),
      toName: asString(
        json['to_name'] ?? toMap?['display_name'] ?? 'Member',
      ),
      amountMinor: asInt(json['amount_minor']),
      currency: asString(json['currency'], 'INR'),
      paymentMethod: asString(json['payment_method'], 'upi'),
      paymentDate: asStringOrNull(json['payment_date']),
      reference: asStringOrNull(json['reference']),
      notes: asStringOrNull(json['notes']),
      status: asString(json['status'], 'confirmed'),
      screenshotUrl: asStringOrNull(json['screenshot_url']),
      createdAt: asStringOrNull(json['created_at']),
    );
  }
}

class BudgetModel {
  const BudgetModel({
    required this.id,
    this.categoryId,
    this.category,
    required this.limitMinor,
    this.spentMinor = 0,
    this.alertThresholdPct = 80,
  });

  final int id;
  final int? categoryId;
  final CategoryModel? category;
  final int limitMinor;
  final int spentMinor;
  final int alertThresholdPct;

  double get ratio => limitMinor > 0 ? (spentMinor / limitMinor) : 0;

  factory BudgetModel.fromJson(Map<String, dynamic> json) => BudgetModel(
        id: asInt(json['id']),
        categoryId: asIntOrNull(json['category_id']),
        category: json['category'] is Map
            ? CategoryModel.fromJson(asMap(json['category']))
            : null,
        limitMinor: asInt(json['limit_minor']),
        spentMinor: asInt(json['spent_minor']),
        alertThresholdPct: asInt(json['alert_threshold_pct'], 80),
      );
}

class DashboardModel {
  const DashboardModel({
    required this.trip,
    this.totalSpentMinor = 0,
    this.expensesCount = 0,
    this.daysCount = 1,
    this.dailyAverageMinor = 0,
    this.budgetLimitMinor = 0,
    this.myNetMinor = 0,
    this.myPaidMinor = 0,
    this.myOwedMinor = 0,
    this.unsplitEqualExpensesCount = 0,
    this.fundBalanceMinor = 0,
    this.pendingSettlementsCount = 0,
    this.unreadNotificationsCount = 0,
    this.recentExpenses = const [],
    this.suggestions = const [],
    this.categoryBreakdown = const [],
  });

  final TripModel trip;
  final int totalSpentMinor;
  final int expensesCount;
  final int daysCount;
  final int dailyAverageMinor;
  final int budgetLimitMinor;
  final int myNetMinor;
  final int myPaidMinor;
  final int myOwedMinor;
  final int unsplitEqualExpensesCount;
  final int fundBalanceMinor;
  final int pendingSettlementsCount;
  final int unreadNotificationsCount;
  final List<ExpenseModel> recentExpenses;
  final List<DebtSuggestionModel> suggestions;
  final List<Map<String, dynamic>> categoryBreakdown;

  factory DashboardModel.fromJson(Map<String, dynamic> json) {
    final tripMap = asMap(json['trip']);
    final totals = asMap(json['totals']);
    final summary = asMap(json['summary']);
    final myBal = asMap(json['my_balance']);
    final fund = asMap(json['fund']);
    final budget = asMap(json['budget']);
    return DashboardModel(
      trip: TripModel.fromJson(tripMap.isNotEmpty ? tripMap : json),
      totalSpentMinor: asInt(
        totals['net_spend_minor'] ??
            totals['gross_spend_minor'] ??
            budget['group_spent_minor'] ??
            summary['total_spent_minor'] ??
            json['total_spent_minor'],
      ),
      expensesCount: asInt(
        tripMap['expenses_count'] ??
            summary['expenses_count'] ??
            json['expenses_count'],
      ),
      daysCount: asInt(
        tripMap['days'] ?? budget['days'] ?? summary['days'] ?? json['days_count'],
        1,
      ),
      dailyAverageMinor: asInt(
        budget['average_daily_spend_minor'] ??
            summary['daily_average_minor'] ??
            json['daily_average_minor'],
      ),
      budgetLimitMinor: asInt(
        budget['group_budget_minor'] ??
            budget['limit_minor'] ??
            tripMap['planned_budget_minor'] ??
            tripMap['budget_minor'] ??
            json['budget_limit_minor'],
      ),
      myNetMinor: asInt(
        totals['my_net_minor'] ?? myBal['net_minor'] ?? json['my_net_minor'],
      ),
      myPaidMinor: asInt(totals['my_paid_minor'] ?? myBal['paid_minor']),
      myOwedMinor: asInt(
        totals['my_consumption_minor'] ?? myBal['owed_minor'],
      ),
      unsplitEqualExpensesCount: asInt(
        totals['unsplit_equal_expenses_count'] ??
            summary['unsplit_equal_expenses_count'] ??
            json['unsplit_equal_expenses_count'],
      ),
      fundBalanceMinor: asInt(
        totals['fund_available_minor'] ??
            fund['balance_minor'] ??
            fund['current_balance_minor'] ??
            json['fund_balance_minor'],
      ),
      pendingSettlementsCount: asInt(
        totals['pending_settlements'] ?? json['pending_settlements_count'],
      ),
      unreadNotificationsCount: asInt(json['unread_notifications_count']),
      recentExpenses: asList(json['recent_expenses'])
          .map((e) => ExpenseModel.fromJson(asMap(e)))
          .toList(),
      suggestions: asList(json['suggestions'] ?? json['settlement_suggestions'])
          .map((e) => DebtSuggestionModel.fromJson(asMap(e)))
          .toList(),
      categoryBreakdown: asList(
        budget['categories'] ?? json['category_breakdown'],
      ).map((e) => asMap(e)).toList(),
    );
  }
}

class PersonalExpenseModel {
  const PersonalExpenseModel({
    required this.id,
    this.categoryId,
    this.category,
    required this.title,
    this.notes,
    required this.amountMinor,
    required this.currency,
    required this.expenseDate,
    this.paymentMethod = 'upi',
    this.merchantName,
  });

  final int id;
  final int? categoryId;
  final CategoryModel? category;
  final String title;
  final String? notes;
  final int amountMinor;
  final String currency;
  final String expenseDate;
  final String paymentMethod;
  final String? merchantName;

  factory PersonalExpenseModel.fromJson(Map<String, dynamic> json) =>
      PersonalExpenseModel(
        id: asInt(json['id']),
        categoryId: asIntOrNull(json['category_id']),
        category: json['category'] is Map
            ? CategoryModel.fromJson(asMap(json['category']))
            : null,
        title: asString(json['title'], 'Personal expense'),
        notes: asStringOrNull(json['notes']),
        amountMinor: asInt(json['amount_minor']),
        currency: asString(json['currency'], 'INR'),
        expenseDate: asString(json['expense_date']),
        paymentMethod: asString(json['payment_method'], 'upi'),
        merchantName: asStringOrNull(json['merchant_name']),
      );
}

class FundTransactionModel {
  const FundTransactionModel({
    required this.id,
    required this.type,
    required this.amountMinor,
    required this.currency,
    this.memberName,
    this.notes,
    this.transactionDate,
    this.createdAt,
  });

  final int id;
  final String type;
  final int amountMinor;
  final String currency;
  final String? memberName;
  final String? notes;
  final String? transactionDate;
  final String? createdAt;

  factory FundTransactionModel.fromJson(Map<String, dynamic> json) {
    final m = json['trip_member'] is Map ? asMap(json['trip_member']) : null;
    return FundTransactionModel(
      id: asInt(json['id']),
      type: asString(json['type'], 'contribution'),
      amountMinor: asInt(json['amount_minor']),
      currency: asString(json['currency'], 'INR'),
      memberName: asStringOrNull(json['member_name'] ?? m?['display_name']),
      notes: asStringOrNull(json['notes']),
      transactionDate: asStringOrNull(json['transaction_date']),
      createdAt: asStringOrNull(json['created_at']),
    );
  }
}

class FundSummaryModel {
  const FundSummaryModel({
    required this.currency,
    this.balanceMinor = 0,
    this.totalContributedMinor = 0,
    this.totalSpentMinor = 0,
    this.totalWithdrawnMinor = 0,
    this.totalRefundedMinor = 0,
    this.perMember = const [],
  });

  final String currency;
  final int balanceMinor;
  final int totalContributedMinor;
  final int totalSpentMinor;
  final int totalWithdrawnMinor;
  final int totalRefundedMinor;
  final List<Map<String, dynamic>> perMember;

  factory FundSummaryModel.fromJson(Map<String, dynamic> json) =>
      FundSummaryModel(
        currency: asString(json['currency'], 'INR'),
        balanceMinor: asInt(
          json['current_balance_minor'] ?? json['balance_minor'],
        ),
        totalContributedMinor: asInt(json['total_contributed_minor']),
        totalSpentMinor: asInt(json['total_spent_minor']),
        totalWithdrawnMinor: asInt(json['total_withdrawn_minor']),
        totalRefundedMinor: asInt(json['total_refunded_minor']),
        perMember: asList(json['per_member']).map((e) => asMap(e)).toList(),
      );
}

class DepositModel {
  const DepositModel({
    required this.id,
    required this.title,
    required this.amountMinor,
    required this.currency,
    required this.status,
    this.heldByName,
    this.paidByName,
    this.notes,
    this.paidAt,
  });

  final int id;
  final String title;
  final int amountMinor;
  final String currency;
  final String status;
  final String? heldByName;
  final String? paidByName;
  final String? notes;
  final String? paidAt;

  factory DepositModel.fromJson(Map<String, dynamic> json) => DepositModel(
        id: asInt(json['id']),
        title: asString(json['title'] ?? json['description'], 'Deposit'),
        amountMinor: asInt(json['amount_minor']),
        currency: asString(json['currency'], 'INR'),
        status: asString(json['status'], 'held'),
        heldByName: asStringOrNull(json['held_by_name']),
        paidByName: asStringOrNull(json['paid_by_name']),
        notes: asStringOrNull(json['notes']),
        paidAt: asStringOrNull(json['paid_at'] ?? json['created_at']),
      );
}

class ActivityItemModel {
  const ActivityItemModel({
    required this.id,
    required this.action,
    required this.description,
    this.actorName,
    this.createdAt,
  });

  final int id;
  final String action;
  final String description;
  final String? actorName;
  final String? createdAt;

  factory ActivityItemModel.fromJson(Map<String, dynamic> json) {
    final user = json['user'] is Map ? asMap(json['user']) : null;
    return ActivityItemModel(
      id: asInt(json['id']),
      action: asString(json['action']),
      description:
          asString(json['description'] ?? json['summary'] ?? json['action']),
      actorName: asStringOrNull(json['actor_name'] ?? user?['name']),
      createdAt: asStringOrNull(json['created_at']),
    );
  }
}

class AppNotificationModel {
  const AppNotificationModel({
    required this.id,
    required this.title,
    required this.body,
    this.type = 'info',
    this.isRead = false,
    this.createdAt,
  });

  final int id;
  final String title;
  final String body;
  final String type;
  final bool isRead;
  final String? createdAt;

  factory AppNotificationModel.fromJson(Map<String, dynamic> json) =>
      AppNotificationModel(
        id: asInt(json['id']),
        title: asString(json['title'], 'Notification'),
        body: asString(json['body'] ?? json['message']),
        type: asString(json['type'], 'info'),
        isRead: json['read_at'] != null || asBool(json['is_read']),
        createdAt: asStringOrNull(json['created_at']),
      );
}

class OcrScanModel {
  const OcrScanModel({
    required this.id,
    required this.status,
    this.receiptId,
    this.merchant,
    this.date,
    this.detectedTotalMinor,
    this.candidateTotalsMinor = const [],
    this.items = const [],
    this.rawText,
    this.errorMessage,
  });

  final int id;
  final String status;
  final int? receiptId;
  final String? merchant;
  final String? date;
  final int? detectedTotalMinor;
  final List<int> candidateTotalsMinor;
  final List<Map<String, dynamic>> items;
  final String? rawText;
  final String? errorMessage;

  bool get isCompleted => status == 'completed';
  bool get isFailed => status == 'failed';

  factory OcrScanModel.fromJson(Map<String, dynamic> json) {
    final parsed = json['parsed'] is Map ? asMap(json['parsed']) : asMap(json['parsed_data']);
    final totalMinor = asIntOrNull(
      parsed['total_minor'] ??
          parsed['grand_total_minor'] ??
          json['detected_total_minor'],
    );
    final candidates = asList(parsed['total_candidates_minor'] ?? parsed['candidates_minor'])
        .map((e) => asInt(e))
        .where((e) => e > 0)
        .toList();
    return OcrScanModel(
      id: asInt(json['id']),
      status: asString(json['status'], 'pending'),
      receiptId: asIntOrNull(json['receipt_id']),
      merchant: asStringOrNull(parsed['merchant_name'] ?? parsed['merchant']),
      date: asStringOrNull(parsed['date'] ?? parsed['expense_date']),
      detectedTotalMinor: totalMinor,
      candidateTotalsMinor: candidates,
      items: asList(parsed['items']).map((e) => asMap(e)).toList(),
      rawText: asStringOrNull(json['raw_text']),
      errorMessage: asStringOrNull(json['error_message']),
    );
  }
}

class InvitationModel {
  const InvitationModel({
    required this.id,
    required this.token,
    this.email,
    this.role = 'member',
    this.status = 'pending',
    this.inviteUrl,
    this.expiresAt,
  });

  final int id;
  final String token;
  final String? email;
  final String role;
  final String status;
  final String? inviteUrl;
  final String? expiresAt;

  factory InvitationModel.fromJson(Map<String, dynamic> json) =>
      InvitationModel(
        id: asInt(json['id']),
        token: asString(json['token']),
        email: asStringOrNull(json['email']),
        role: asString(json['role'], 'member'),
        status: asString(json['status'], 'pending'),
        inviteUrl: asStringOrNull(json['invite_url']),
        expiresAt: asStringOrNull(json['expires_at']),
      );
}

class SavedSplitGroupModel {
  const SavedSplitGroupModel({
    required this.id,
    required this.name,
    required this.splitMethod,
    this.memberIds = const [],
  });

  final int id;
  final String name;
  final String splitMethod;
  final List<int> memberIds;

  factory SavedSplitGroupModel.fromJson(Map<String, dynamic> json) =>
      SavedSplitGroupModel(
        id: asInt(json['id']),
        name: asString(json['name'], 'Saved Split'),
        splitMethod: asString(json['split_method'], 'equal'),
        memberIds: asList(json['member_ids'] ?? json['members'])
            .map((e) => e is Map ? asInt(e['trip_member_id'] ?? e['id']) : asInt(e))
            .where((e) => e > 0)
            .toList(),
      );
}

class ExpenseTemplateModel {
  const ExpenseTemplateModel({
    required this.id,
    required this.name,
    required this.title,
    this.amountMinor,
    required this.currency,
    this.splitMethod = 'equal',
    this.categoryId,
  });

  final int id;
  final String name;
  final String title;
  final int? amountMinor;
  final String currency;
  final String splitMethod;
  final int? categoryId;

  factory ExpenseTemplateModel.fromJson(Map<String, dynamic> json) =>
      ExpenseTemplateModel(
        id: asInt(json['id']),
        name: asString(json['name'] ?? json['title'], 'Template'),
        title: asString(json['title'], 'Expense'),
        amountMinor: asIntOrNull(json['amount_minor']),
        currency: asString(json['currency'], 'INR'),
        splitMethod: asString(json['split_method'], 'equal'),
        categoryId: asIntOrNull(json['category_id']),
      );
}

class RecurringExpenseModel {
  const RecurringExpenseModel({
    required this.id,
    required this.title,
    required this.amountMinor,
    required this.currency,
    required this.frequency,
    this.nextRunDate,
    this.isActive = true,
  });

  final int id;
  final String title;
  final int amountMinor;
  final String currency;
  final String frequency;
  final String? nextRunDate;
  final bool isActive;

  factory RecurringExpenseModel.fromJson(Map<String, dynamic> json) =>
      RecurringExpenseModel(
        id: asInt(json['id']),
        title: asString(json['title'], 'Recurring Expense'),
        amountMinor: asInt(json['amount_minor']),
        currency: asString(json['currency'], 'INR'),
        frequency: asString(json['frequency'], 'daily'),
        nextRunDate: asStringOrNull(json['next_run_date']),
        isActive: json.containsKey('is_active') ? asBool(json['is_active'], true) : true,
      );
}

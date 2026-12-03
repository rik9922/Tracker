import 'package:dio/dio.dart';

import '../models/models.dart';
import 'api_client.dart';

class GoaSplitApi {
  GoaSplitApi(this.client);

  final ApiClient client;

  Map<String, dynamic> _unwrapMap(dynamic res) {
    final map = asMap(res);
    if (map['data'] is Map) return asMap(map['data']);
    return map;
  }

  List<Map<String, dynamic>> _unwrapList(dynamic res) {
    if (res is List) return res.map((e) => asMap(e)).toList();
    final map = asMap(res);
    if (map['data'] is List) {
      return (map['data'] as List).map((e) => asMap(e)).toList();
    }
    return const [];
  }

  // ---------- AUTH ----------
  Future<AuthSession> login({
    required String email,
    required String password,
    String deviceName = 'GoaSplit Android',
  }) async {
    final raw = _unwrapMap(
      await client.post(
        '/auth/login',
        data: {
          'email': email.trim(),
          'password': password,
          'device_name': deviceName,
        },
      ),
    );
    return AuthSession(
      user: UserModel.fromJson(asMap(raw['user'])),
      token: asString(raw['token']),
    );
  }

  Future<AuthSession> register({
    required String name,
    required String email,
    required String password,
    required String passwordConfirmation,
    String? phone,
    String? upiId,
    String deviceName = 'GoaSplit Android',
  }) async {
    final raw = _unwrapMap(
      await client.post(
        '/auth/register',
        data: {
          'name': name.trim(),
          'email': email.trim(),
          'password': password,
          'password_confirmation': passwordConfirmation,
          if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
          if (upiId != null && upiId.trim().isNotEmpty) 'upi_id': upiId.trim(),
          'device_name': deviceName,
        },
      ),
    );
    return AuthSession(
      user: UserModel.fromJson(asMap(raw['user'])),
      token: asString(raw['token']),
    );
  }

  Future<void> forgotPassword(String email) async {
    await client.post('/auth/forgot-password', data: {'email': email.trim()});
  }

  Future<void> resetPassword({
    required String email,
    required String token,
    required String password,
    required String passwordConfirmation,
  }) async {
    await client.post(
      '/auth/reset-password',
      data: {
        'email': email.trim(),
        'token': token.trim(),
        'password': password,
        'password_confirmation': passwordConfirmation,
      },
    );
  }

  Future<UserModel> me() async {
    final raw = _unwrapMap(await client.get('/auth/me'));
    return UserModel.fromJson(raw.containsKey('user') ? asMap(raw['user']) : raw);
  }

  Future<UserModel> updateProfile({
    String? name,
    String? phone,
    String? upiId,
    String? defaultCurrency,
    String? timezone,
    bool? darkMode,
    bool? removeAvatar,
    LocalAttachment? avatar,
  }) async {
    if (avatar != null) {
      final form = FormData.fromMap({
        '_method': 'PATCH',
        if (name != null) 'name': name,
        if (phone != null) 'mobile': phone,
        if (upiId != null) 'upi_id': upiId,
        if (defaultCurrency != null) 'preferred_currency': defaultCurrency,
        if (timezone != null) 'timezone': timezone,
        if (darkMode != null) 'theme': darkMode ? 'dark' : 'light',
        'avatar': await client.toMultipartFile(avatar),
      });
      final raw = _unwrapMap(
        await client.post('/auth/profile', data: form, isUpload: true),
      );
      return UserModel.fromJson(
        raw.containsKey('user') ? asMap(raw['user']) : raw,
      );
    }

    final raw = _unwrapMap(
      await client.patch(
        '/auth/profile',
        data: {
          if (name != null) 'name': name,
          if (phone != null) 'mobile': phone,
          if (upiId != null) 'upi_id': upiId,
          if (defaultCurrency != null) 'preferred_currency': defaultCurrency,
          if (timezone != null) 'timezone': timezone,
          if (darkMode != null) 'theme': darkMode ? 'dark' : 'light',
          if (removeAvatar == true) 'remove_avatar': true,
        },
      ),
    );
    return UserModel.fromJson(
      raw.containsKey('user') ? asMap(raw['user']) : raw,
    );
  }

  Future<void> changePassword({
    required String currentPassword,
    required String password,
    required String passwordConfirmation,
  }) async {
    await client.post(
      '/auth/change-password',
      data: {
        'current_password': currentPassword,
        'password': password,
        'password_confirmation': passwordConfirmation,
      },
    );
  }

  Future<void> logout() async {
    try {
      await client.post('/auth/logout');
    } catch (_) {}
  }

  Future<void> logoutAll() async {
    await client.post('/auth/logout-all');
  }

  // ---------- TRIPS ----------
  Future<List<TripModel>> listTrips({String? status}) async {
    final rows = _unwrapList(
      await client.get(
        '/trips',
        query: {if (status != null) 'status': status, 'per_page': 50},
      ),
    );
    return rows.map(TripModel.fromJson).toList();
  }

  Future<TripModel> getTrip(int tripId) async {
    return TripModel.fromJson(_unwrapMap(await client.get('/trips/$tripId')));
  }

  Future<DashboardModel> dashboard(int tripId) async {
    return DashboardModel.fromJson(
      _unwrapMap(await client.get('/trips/$tripId/dashboard')),
    );
  }

  Future<TripModel> createTrip(Map<String, dynamic> payload) async {
    return TripModel.fromJson(
      _unwrapMap(await client.post('/trips', data: payload)),
    );
  }

  Future<TripModel> updateTrip(int tripId, Map<String, dynamic> payload) async {
    return TripModel.fromJson(
      _unwrapMap(await client.patch('/trips/$tripId', data: payload)),
    );
  }

  Future<void> deleteTrip(int tripId) async {
    await client.delete('/trips/$tripId');
  }

  Future<void> closeTrip(int tripId) async {
    await client.post('/trips/$tripId/close');
  }

  Future<void> reopenTrip(int tripId) async {
    await client.post('/trips/$tripId/reopen');
  }

  Future<void> archiveTrip(int tripId) async {
    await client.post('/trips/$tripId/archive');
  }

  Future<void> closeTripWithAutoSplit(int tripId) async {
    final bal = await getBalances(tripId);
    final activeCount = bal.members.where((m) => m.isActive).length;
    if (bal.unsplitEqualExpensesCount > 0 &&
        bal.simplifiedDebts.isEmpty &&
        activeCount >= 2) {
      await splitEqually(tripId);
    }
    await closeTrip(tripId);
  }

  // ---------- MEMBERS & INVITATIONS ----------
  Future<List<TripMemberModel>> listMembers(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/members'))
        .map(TripMemberModel.fromJson)
        .toList();
  }

  Future<TripMemberModel> addGuestMember(
    int tripId, {
    required String nickname,
    String? email,
    String? phone,
    String? upiId,
    String role = 'member',
  }) async {
    return TripMemberModel.fromJson(
      _unwrapMap(
        await client.post(
          '/trips/$tripId/members',
          data: {
            'display_name': nickname.trim(),
            if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
            if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
            if (upiId != null && upiId.trim().isNotEmpty) 'upi_id': upiId.trim(),
            'role': role,
          },
        ),
      ),
    );
  }

  Future<TripMemberModel> updateMember(
    int tripId,
    int memberId,
    Map<String, dynamic> payload,
  ) async {
    return TripMemberModel.fromJson(
      _unwrapMap(
        await client.patch('/trips/$tripId/members/$memberId', data: payload),
      ),
    );
  }

  Future<void> removeMember(int tripId, int memberId) async {
    await client.delete('/trips/$tripId/members/$memberId');
  }

  Future<List<InvitationModel>> listInvitations(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/invitations'))
        .map(InvitationModel.fromJson)
        .toList();
  }

  Future<InvitationModel> createInvitation(
    int tripId, {
    String? email,
    String role = 'member',
  }) async {
    final map = _unwrapMap(
      await client.post(
        '/trips/$tripId/invitations',
        data: {
          if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
          'role': role,
        },
      ),
    );
    return InvitationModel.fromJson(
      map.containsKey('invitation') ? asMap(map['invitation']) : map,
    );
  }

  Future<void> revokeInvitation(int tripId, int invitationId) async {
    await client.delete('/trips/$tripId/invitations/$invitationId');
  }

  Future<Map<String, dynamic>> previewInvitation(String token) async {
    return _unwrapMap(await client.get('/invitations/${token.trim()}'));
  }

  Future<TripModel> acceptInvitation(String token) async {
    final raw = _unwrapMap(
      await client.post('/invitations/accept', data: {'token': token.trim()}),
    );
    return TripModel.fromJson(
      raw.containsKey('trip') ? asMap(raw['trip']) : raw,
    );
  }

  // ---------- CATEGORIES ----------
  Future<List<CategoryModel>> listCategories(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/categories'))
        .map(CategoryModel.fromJson)
        .toList();
  }

  Future<CategoryModel> createCategory(
    int tripId, {
    required String name,
    required String icon,
    required String color,
  }) async {
    return CategoryModel.fromJson(
      _unwrapMap(
        await client.post(
          '/trips/$tripId/categories',
          data: {'name': name.trim(), 'icon': icon, 'color': color},
        ),
      ),
    );
  }

  Future<void> deleteCategory(int tripId, int categoryId) async {
    await client.delete('/trips/$tripId/categories/$categoryId');
  }

  // ---------- EXPENSES ----------
  Future<List<ExpenseModel>> listExpenses(
    int tripId, {
    Map<String, dynamic>? query,
  }) async {
    return _unwrapList(
      await client.get(
        '/trips/$tripId/expenses',
        query: {'per_page': 100, ...?query},
      ),
    ).map(ExpenseModel.fromJson).toList();
  }

  Future<ExpenseModel> getExpense(int tripId, int expenseId) async {
    return ExpenseModel.fromJson(
      _unwrapMap(await client.get('/trips/$tripId/expenses/$expenseId')),
    );
  }

  Future<ExpenseModel> createExpense(
    int tripId,
    Map<String, dynamic> payload, {
    String? idempotencyKey,
  }) async {
    return ExpenseModel.fromJson(
      _unwrapMap(
        await client.post(
          '/trips/$tripId/expenses',
          data: payload,
          idempotencyKey: idempotencyKey,
        ),
      ),
    );
  }

  Future<ExpenseModel> updateExpense(
    int tripId,
    int expenseId,
    Map<String, dynamic> payload,
  ) async {
    return ExpenseModel.fromJson(
      _unwrapMap(
        await client.patch(
          '/trips/$tripId/expenses/$expenseId',
          data: payload,
        ),
      ),
    );
  }

  Future<void> deleteExpense(int tripId, int expenseId) async {
    await client.delete('/trips/$tripId/expenses/$expenseId');
  }

  Future<ExpenseModel> restoreExpense(int tripId, int expenseId) async {
    return ExpenseModel.fromJson(
      _unwrapMap(
        await client.post('/trips/$tripId/expenses/$expenseId/restore'),
      ),
    );
  }

  Future<ExpenseModel> duplicateExpense(int tripId, int expenseId) async {
    return ExpenseModel.fromJson(
      _unwrapMap(
        await client.post('/trips/$tripId/expenses/$expenseId/duplicate'),
      ),
    );
  }

  Future<List<ActivityItemModel>> expenseActivity(
    int tripId,
    int expenseId,
  ) async {
    return _unwrapList(
      await client.get('/trips/$tripId/expenses/$expenseId/activity'),
    ).map(ActivityItemModel.fromJson).toList();
  }

  Future<List<ExpenseCommentModel>> listComments(
    int tripId,
    int expenseId,
  ) async {
    return _unwrapList(
      await client.get('/trips/$tripId/expenses/$expenseId/comments'),
    ).map(ExpenseCommentModel.fromJson).toList();
  }

  Future<ExpenseCommentModel> addComment(
    int tripId,
    int expenseId,
    String body,
  ) async {
    return ExpenseCommentModel.fromJson(
      _unwrapMap(
        await client.post(
          '/trips/$tripId/expenses/$expenseId/comments',
          data: {'body': body.trim()},
        ),
      ),
    );
  }

  Future<void> deleteComment(int tripId, int expenseId, int commentId) async {
    await client.delete('/trips/$tripId/expenses/$expenseId/comments/$commentId');
  }

  Future<RefundModel> addRefund(
    int tripId,
    int expenseId,
    Map<String, dynamic> payload,
  ) async {
    return RefundModel.fromJson(
      _unwrapMap(
        await client.post(
          '/trips/$tripId/expenses/$expenseId/refunds',
          data: payload,
        ),
      ),
    );
  }

  Future<void> voidRefund(int tripId, int refundId) async {
    await client.post('/trips/$tripId/refunds/$refundId/void');
  }

  // ---------- BALANCES & SETTLEMENTS ----------
  Future<BalancesModel> getBalances(
    int tripId, {
    bool simplified = true,
  }) async {
    return BalancesModel.fromJson(
      _unwrapMap(
        await client.get(
          '/trips/$tripId/balances',
          query: {'simplified': simplified ? 1 : 0},
        ),
      ),
    );
  }

  Future<BalancesModel> splitEqually(
    int tripId, {
    bool includeAll = false,
  }) async {
    final res = _unwrapMap(
      await client.post(
        '/trips/$tripId/balances/split-equally',
        data: {'include_all': includeAll},
      ),
    );
    return BalancesModel.fromJson(
      res.containsKey('balances') ? asMap(res['balances']) : res,
    );
  }

  Future<Map<String, dynamic>> memberBalanceDetails(
    int tripId,
    int memberId,
  ) async {
    return _unwrapMap(
      await client.get('/trips/$tripId/balances/members/$memberId'),
    );
  }

  Future<List<SettlementModel>> listSettlements(
    int tripId, {
    String? status,
  }) async {
    return _unwrapList(
      await client.get(
        '/trips/$tripId/settlements',
        query: {'per_page': 50, if (status != null) 'status': status},
      ),
    ).map(SettlementModel.fromJson).toList();
  }

  Future<SettlementModel> createSettlement(
    int tripId,
    Map<String, dynamic> payload, {
    LocalAttachment? screenshot,
    String? idempotencyKey,
  }) async {
    if (screenshot != null) {
      final form = FormData.fromMap({
        ...payload.map((k, v) => MapEntry(k, v?.toString() ?? '')),
        'screenshot': await client.toMultipartFile(screenshot),
      });
      return SettlementModel.fromJson(
        _unwrapMap(
          await client.post(
            '/trips/$tripId/settlements',
            data: form,
            isUpload: true,
            idempotencyKey: idempotencyKey,
          ),
        ),
      );
    }

    return SettlementModel.fromJson(
      _unwrapMap(
        await client.post(
          '/trips/$tripId/settlements',
          data: payload,
          idempotencyKey: idempotencyKey,
        ),
      ),
    );
  }

  Future<void> confirmSettlement(int tripId, int settlementId) async {
    await client.post('/trips/$tripId/settlements/$settlementId/confirm');
  }

  Future<void> rejectSettlement(int tripId, int settlementId) async {
    await client.post('/trips/$tripId/settlements/$settlementId/reject');
  }

  Future<void> cancelSettlement(int tripId, int settlementId) async {
    await client.post('/trips/$tripId/settlements/$settlementId/cancel');
  }

  Future<void> reverseSettlement(int tripId, int settlementId) async {
    await client.post('/trips/$tripId/settlements/$settlementId/reverse');
  }

  // ---------- BUDGETS ----------
  Future<Map<String, dynamic>> budgetsSummary(int tripId) async {
    return _unwrapMap(await client.get('/trips/$tripId/budgets'));
  }

  Future<BudgetModel> saveBudget(
    int tripId, {
    int? categoryId,
    required int limitMinor,
    int alertThresholdPct = 80,
  }) async {
    return BudgetModel.fromJson(
      _unwrapMap(
        await client.post(
          '/trips/$tripId/budgets',
          data: {
            if (categoryId != null) 'category_id': categoryId,
            'limit_minor': limitMinor,
            'alert_threshold_pct': alertThresholdPct,
          },
        ),
      ),
    );
  }

  Future<void> deleteBudget(int tripId, int budgetId) async {
    await client.delete('/trips/$tripId/budgets/$budgetId');
  }

  // ---------- PERSONAL EXPENSES ----------
  Future<List<PersonalExpenseModel>> listPersonalExpenses(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/personal-expenses'))
        .map(PersonalExpenseModel.fromJson)
        .toList();
  }

  Future<PersonalExpenseModel> createPersonalExpense(
    int tripId,
    Map<String, dynamic> payload,
  ) async {
    return PersonalExpenseModel.fromJson(
      _unwrapMap(
        await client.post('/trips/$tripId/personal-expenses', data: payload),
      ),
    );
  }

  Future<PersonalExpenseModel> updatePersonalExpense(
    int tripId,
    int personalId,
    Map<String, dynamic> payload,
  ) async {
    return PersonalExpenseModel.fromJson(
      _unwrapMap(
        await client.patch(
          '/trips/$tripId/personal-expenses/$personalId',
          data: payload,
        ),
      ),
    );
  }

  Future<void> deletePersonalExpense(int tripId, int personalId) async {
    await client.delete('/trips/$tripId/personal-expenses/$personalId');
  }

  Future<ExpenseModel> sharePersonalExpense(
    int tripId,
    int personalId,
    Map<String, dynamic> payload,
  ) async {
    return ExpenseModel.fromJson(
      _unwrapMap(
        await client.post(
          '/trips/$tripId/personal-expenses/$personalId/share',
          data: payload,
        ),
      ),
    );
  }

  // ---------- SHARED FUND & DEPOSITS ----------
  Future<FundSummaryModel> fundSummary(int tripId) async {
    return FundSummaryModel.fromJson(
      _unwrapMap(await client.get('/trips/$tripId/fund')),
    );
  }

  Future<List<FundTransactionModel>> listFundTransactions(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/fund/transactions'))
        .map(FundTransactionModel.fromJson)
        .toList();
  }

  Future<void> addFundContribution(
    int tripId,
    Map<String, dynamic> payload,
  ) async {
    await client.post('/trips/$tripId/fund/contributions', data: payload);
  }

  Future<void> addFundWithdrawal(
    int tripId,
    Map<String, dynamic> payload,
  ) async {
    await client.post('/trips/$tripId/fund/withdrawals', data: payload);
  }

  Future<void> refundFund(int tripId) async {
    await client.post('/trips/$tripId/fund/refund');
  }

  Future<List<DepositModel>> listDeposits(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/deposits'))
        .map(DepositModel.fromJson)
        .toList();
  }

  Future<DepositModel> createDeposit(
    int tripId,
    Map<String, dynamic> payload,
  ) async {
    return DepositModel.fromJson(
      _unwrapMap(await client.post('/trips/$tripId/deposits', data: payload)),
    );
  }

  Future<void> returnDeposit(int tripId, int depositId) async {
    await client.post('/trips/$tripId/deposits/$depositId/return');
  }

  Future<void> forfeitDeposit(int tripId, int depositId) async {
    await client.post('/trips/$tripId/deposits/$depositId/forfeit');
  }

  // ---------- REPORTS ----------
  Future<Map<String, dynamic>> reportSummary(int tripId) async {
    return _unwrapMap(await client.get('/trips/$tripId/reports/summary'));
  }

  Future<List<Map<String, dynamic>>> reportDaily(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/reports/daily'));
  }

  Future<List<Map<String, dynamic>>> reportMembers(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/reports/members'));
  }

  Future<List<int>> downloadReportCsv(int tripId) {
    return client.downloadBytes('/trips/$tripId/reports/export.csv');
  }

  Future<List<int>> downloadReportPdf(int tripId) {
    return client.downloadBytes('/trips/$tripId/reports/export.pdf');
  }

  // ---------- RECEIPTS & OCR ----------
  Future<List<ReceiptModel>> listReceipts(
    int tripId, {
    bool unattachedOnly = false,
  }) async {
    return _unwrapList(
      await client.get(
        '/trips/$tripId/receipts',
        query: {if (unattachedOnly) 'unattached': 1},
      ),
    ).map(ReceiptModel.fromJson).toList();
  }

  Future<ReceiptModel> uploadReceipt(
    int tripId,
    LocalAttachment file, {
    int? expenseId,
  }) async {
    final form = FormData.fromMap({
      'file': await client.toMultipartFile(file),
      if (expenseId != null) 'expense_id': expenseId.toString(),
    });
    return ReceiptModel.fromJson(
      _unwrapMap(
        await client.post('/trips/$tripId/receipts', data: form, isUpload: true),
      ),
    );
  }

  Future<void> deleteReceipt(int tripId, int receiptId) async {
    await client.delete('/trips/$tripId/receipts/$receiptId');
  }

  Future<Map<String, dynamic>> ocrStatus() async {
    return _unwrapMap(await client.get('/ocr/status'));
  }

  Future<OcrScanModel> createOcrScan(
    int tripId, {
    required LocalAttachment file,
  }) async {
    final form = FormData.fromMap({
      'file': await client.toMultipartFile(file),
    });
    return OcrScanModel.fromJson(
      _unwrapMap(
        await client.post(
          '/trips/$tripId/ocr-scans',
          data: form,
          isUpload: true,
        ),
      ),
    );
  }

  Future<OcrScanModel> getOcrScan(int tripId, int scanId) async {
    return OcrScanModel.fromJson(
      _unwrapMap(await client.get('/trips/$tripId/ocr-scans/$scanId')),
    );
  }

  Future<OcrScanModel> retryOcrScan(int tripId, int scanId) async {
    return OcrScanModel.fromJson(
      _unwrapMap(await client.post('/trips/$tripId/ocr-scans/$scanId/retry')),
    );
  }

  // ---------- ACTIVITY, NOTIFICATIONS, AUTOMATION ----------
  Future<List<ActivityItemModel>> listActivity(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/activity'))
        .map(ActivityItemModel.fromJson)
        .toList();
  }

  Future<List<AppNotificationModel>> listNotifications() async {
    return _unwrapList(await client.get('/notifications'))
        .map(AppNotificationModel.fromJson)
        .toList();
  }

  Future<int> unreadNotificationCount() async {
    final map = _unwrapMap(await client.get('/notifications/unread-count'));
    return asInt(map['count'] ?? map['unread_count']);
  }

  Future<void> markAllNotificationsRead() async {
    await client.post('/notifications/read-all');
  }

  Future<void> markNotificationRead(int notificationId) async {
    await client.post('/notifications/$notificationId/read');
  }

  Future<List<ExpenseTemplateModel>> listTemplates(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/templates'))
        .map(ExpenseTemplateModel.fromJson)
        .toList();
  }

  Future<void> deleteTemplate(int tripId, int templateId) async {
    await client.delete('/trips/$tripId/templates/$templateId');
  }

  Future<List<RecurringExpenseModel>> listRecurring(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/recurring-expenses'))
        .map(RecurringExpenseModel.fromJson)
        .toList();
  }

  Future<void> runRecurringNow(int tripId, int recurringId) async {
    await client.post('/trips/$tripId/recurring-expenses/$recurringId/run');
  }

  Future<void> deleteRecurring(int tripId, int recurringId) async {
    await client.delete('/trips/$tripId/recurring-expenses/$recurringId');
  }

  Future<List<SavedSplitGroupModel>> listSavedSplitGroups(int tripId) async {
    return _unwrapList(await client.get('/trips/$tripId/saved-split-groups'))
        .map(SavedSplitGroupModel.fromJson)
        .toList();
  }

  Future<SavedSplitGroupModel> createSavedSplitGroup(
    int tripId, {
    required String name,
    required String splitMethod,
    required List<int> memberIds,
  }) async {
    return SavedSplitGroupModel.fromJson(
      _unwrapMap(
        await client.post(
          '/trips/$tripId/saved-split-groups',
          data: {
            'name': name.trim(),
            'split_method': splitMethod,
            'member_ids': memberIds,
          },
        ),
      ),
    );
  }

  Future<void> deleteSavedSplitGroup(int tripId, int groupId) async {
    await client.delete('/trips/$tripId/saved-split-groups/$groupId');
  }

  Future<int?> lookupExchangeRate({
    required String from,
    required String to,
  }) async {
    final map = _unwrapMap(
      await client.get('/exchange-rates', query: {'from': from, 'to': to}),
    );
    return asIntOrNull(map['rate_scaled']);
  }
}

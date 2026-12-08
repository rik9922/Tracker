import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/goa_theme.dart';
import '../../core/utils/date_format.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/media_helper.dart';
import '../../core/utils/money.dart';
import '../../data/api/api_client.dart';
import '../../data/models/models.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.goa;
    final auth = ref.watch(authProvider);
    final user = auth.user;
    final trip = ref.watch(tripsProvider).activeTrip;
    final queueCount = ref.watch(offlineQueueProvider).pendingCount;
    final headers = ref.read(apiClientProvider).authHeaders;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('You & Settings'),
        actions: [
          GoaCard(
            radius: 999,
            padding: EdgeInsets.zero,
            child: IconButton(
              icon: const Icon(LucideIcons.pencil, size: 18),
              onPressed: () => context.push('/profile/edit'),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 118),
        children: [
          Center(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: p.primary.withValues(alpha: 0.45),
                      width: 1.5,
                    ),
                  ),
                  child: GoaAvatar(
                    name: user?.name ?? 'User',
                    imageUrl: user?.avatarUrl,
                    authHeaders: headers,
                    size: 76,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  user?.name ?? 'Traveller',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  user?.email ?? '',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (user?.upiId != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: GoaBadge(
                      label: 'UPI: ${user!.upiId}',
                      tone: GoaBadgeTone.primary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          GoaCard(
            child: Column(
              children: [
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(
                    isDark ? LucideIcons.moon : LucideIcons.sun,
                    color: p.primary,
                  ),
                  title: const Text('Dark Coastal Mode'),
                  subtitle: const Text('Syncs across devices'),
                  value: isDark,
                  onChanged: (val) async {
                    ref.read(themeOverrideProvider.notifier).state =
                        val ? ThemeMode.dark : ThemeMode.light;
                    try {
                      final updated = await ref
                          .read(apiProvider)
                          .updateProfile(darkMode: val);
                      await ref.read(authProvider.notifier).setUser(updated);
                    } catch (_) {}
                  },
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(LucideIcons.cloudUpload, color: p.warning),
                  title: const Text('Offline Sync Queue'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (queueCount > 0)
                        GoaBadge(
                          label: '$queueCount',
                          tone: GoaBadgeTone.warning,
                        ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                  onTap: () => context.push('/pending-sync'),
                ),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(LucideIcons.bell, color: p.primary),
                  title: const Text('Notifications'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/notifications'),
                ),
                if (trip != null) ...[
                  const Divider(),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(LucideIcons.repeat, color: p.secondary),
                    title: const Text('Templates, Recurring & Split Groups'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/trips/${trip.id}/automation'),
                  ),
                ],
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(LucideIcons.keyRound, color: p.primary),
                  title: const Text('Change Password'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push('/profile/password'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          GoaButton(
            label: 'Sign out',
            style: GoaButtonStyle.outline,
            expanded: true,
            icon: LucideIcons.logOut,
            onPressed: () => ref.read(authProvider.notifier).logout(),
          ),
          const SizedBox(height: 10),
          GoaButton(
            label: 'Sign out from all devices',
            style: GoaButtonStyle.danger,
            expanded: true,
            onPressed: () =>
                ref.read(authProvider.notifier).logout(allDevices: true),
          ),
        ],
      ),
    );
  }
}

class ProfileEditScreen extends ConsumerStatefulWidget {
  const ProfileEditScreen({super.key});

  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  final _nameCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _upiCtrl = TextEditingController();
  String _currency = 'INR';
  LocalAttachment? _avatar;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final u = ref.read(authProvider).user;
    if (u != null) {
      _nameCtrl.text = u.name;
      _phoneCtrl.text = u.phone ?? '';
      _upiCtrl.text = u.upiId ?? '';
      _currency = u.defaultCurrency;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _upiCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    final headers = ref.read(apiClientProvider).authHeaders;

    return Scaffold(
      appBar: AppBar(title: const Text('Edit Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Column(
              children: [
                if (_avatar != null)
                  CircleAvatar(
                    radius: 44,
                    backgroundImage: FileImage(File(_avatar!.path)),
                  )
                else
                  GoaAvatar(
                    name: user?.name ?? 'User',
                    imageUrl: user?.avatarUrl,
                    authHeaders: headers,
                    size: 88,
                  ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () async {
                    final f = await MediaHelper.pickImageFromGallery(crop: true);
                    if (f != null && mounted) setState(() => _avatar = f);
                  },
                  icon: const Icon(LucideIcons.camera, size: 16),
                  label: const Text('Change Photo'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          GoaCard(
            child: Column(
              children: [
                TextField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: 'Name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _phoneCtrl,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Phone'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _upiCtrl,
                  decoration: const InputDecoration(
                    labelText: 'UPI ID',
                    hintText: 'name@oksbi',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _currency,
                  decoration:
                      const InputDecoration(labelText: 'Default Currency'),
                  items: supportedCurrencies
                      .map((c) => DropdownMenuItem(
                            value: c.code,
                            child: Text('${c.code} (${c.name})'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _currency = v);
                  },
                ),
                const SizedBox(height: 16),
                GoaButton(
                  label: 'Save Profile',
                  loading: _saving,
                  expanded: true,
                  onPressed: () async {
                    setState(() => _saving = true);
                    try {
                      final updated =
                          await ref.read(apiProvider).updateProfile(
                                name: _nameCtrl.text.trim(),
                                phone: _phoneCtrl.text.trim(),
                                upiId: _upiCtrl.text.trim(),
                                defaultCurrency: _currency,
                                avatar: _avatar,
                              );
                      await ref.read(authProvider.notifier).setUser(updated);
                      if (context.mounted) {
                        showGoaToast(context, 'Profile saved!', isSuccess: true);
                        context.pop();
                      }
                    } catch (e) {
                      if (context.mounted) {
                        showGoaToast(context, friendlyError(e), isError: true);
                      }
                    } finally {
                      if (mounted) setState(() => _saving = false);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _curCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _curCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change Password')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          GoaCard(
            child: Column(
              children: [
                TextField(
                  controller: _curCtrl,
                  obscureText: true,
                  decoration:
                      const InputDecoration(labelText: 'Current Password'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _newCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'New Password'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmCtrl,
                  obscureText: true,
                  decoration:
                      const InputDecoration(labelText: 'Confirm New Password'),
                ),
                const SizedBox(height: 16),
                GoaButton(
                  label: 'Update Password',
                  loading: _saving,
                  expanded: true,
                  onPressed: () async {
                    if (_newCtrl.text.length < 8 ||
                        _newCtrl.text != _confirmCtrl.text) {
                      showGoaToast(
                        context,
                        'New passwords must match and be at least 8 characters.',
                        isError: true,
                      );
                      return;
                    }
                    setState(() => _saving = true);
                    try {
                      await ref.read(apiProvider).changePassword(
                            currentPassword: _curCtrl.text,
                            password: _newCtrl.text,
                            passwordConfirmation: _confirmCtrl.text,
                          );
                      if (context.mounted) {
                        showGoaToast(context, 'Password updated!',
                            isSuccess: true);
                        context.pop();
                      }
                    } catch (e) {
                      if (context.mounted) {
                        showGoaToast(context, friendlyError(e), isError: true);
                      }
                    } finally {
                      if (mounted) setState(() => _saving = false);
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  List<AppNotificationModel> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final list = await ref.read(apiProvider).listNotifications();
      if (mounted) setState(() => _items = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(
            onPressed: () async {
              await ref.read(apiProvider).markAllNotificationsRead();
              _load();
            },
            child: const Text('Mark all read'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const GoaEmptyState(
                  icon: LucideIcons.bell,
                  title: 'All caught up',
                  subtitle:
                      'Trip expense, settlement, and budget alerts appear here.',
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _items.length,
                    itemBuilder: (_, i) {
                      final n = _items[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GoaCard(
                          borderColor: n.isRead ? null : p.primary,
                          onTap: () async {
                            if (!n.isRead) {
                              await ref
                                  .read(apiProvider)
                                  .markNotificationRead(n.id);
                              _load();
                            }
                          },
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      n.title,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                  Text(
                                    timeAgo(n.createdAt),
                                    style:
                                        Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              Text(n.body),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
    );
  }
}

class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  List<ActivityItemModel> _items = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final list = await ref.read(apiProvider).listActivity(widget.tripId);
      if (mounted) setState(() => _items = list);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trip Activity Log')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _items.isEmpty
              ? const GoaEmptyState(
                  icon: LucideIcons.activity,
                  title: 'No activity recorded yet',
                  subtitle:
                      'Every expense edit, refund, and settlement logs here.',
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _items.length,
                  itemBuilder: (_, i) {
                    final a = _items[i];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: GoaCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              a.description,
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${a.actorName ?? 'System'} · ${timeAgo(a.createdAt)}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}

class AutomationScreen extends ConsumerStatefulWidget {
  const AutomationScreen({super.key, required this.tripId});
  final int tripId;

  @override
  ConsumerState<AutomationScreen> createState() => _AutomationScreenState();
}

class _AutomationScreenState extends ConsumerState<AutomationScreen> {
  List<ExpenseTemplateModel> _templates = const [];
  List<RecurringExpenseModel> _recurring = const [];
  List<SavedSplitGroupModel> _groups = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      final api = ref.read(apiProvider);
      final res = await Future.wait([
        api.listTemplates(widget.tripId),
        api.listRecurring(widget.tripId),
        api.listSavedSplitGroups(widget.tripId),
      ]);
      if (mounted) {
        setState(() {
          _templates = res[0] as List<ExpenseTemplateModel>;
          _recurring = res[1] as List<RecurringExpenseModel>;
          _groups = res[2] as List<SavedSplitGroupModel>;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Templates & Automation'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Templates'),
              Tab(text: 'Recurring'),
              Tab(text: 'Split Groups'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _templates.isEmpty
                      ? const GoaEmptyState(
                          icon: LucideIcons.bookmark,
                          title: 'No templates yet',
                          subtitle: 'Save common expenses to reuse in one tap.',
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            for (final t in _templates)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: GoaCard(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(t.name,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium),
                                      ),
                                      IconButton(
                                        icon: const Icon(LucideIcons.trash2,
                                            size: 18),
                                        onPressed: () async {
                                          await ref
                                              .read(apiProvider)
                                              .deleteTemplate(
                                                  widget.tripId, t.id);
                                          _load();
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                  _recurring.isEmpty
                      ? const GoaEmptyState(
                          icon: LucideIcons.repeat,
                          title: 'No recurring bills',
                          subtitle: 'Daily scooter or villa charges appear here.',
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            for (final r in _recurring)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: GoaCard(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(r.title,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium),
                                            Text(
                                              '${formatMinor(r.amountMinor, currency: r.currency)} · ${titleCase(r.frequency)}',
                                            ),
                                          ],
                                        ),
                                      ),
                                      GoaButton(
                                        label: 'Run Now',
                                        compact: true,
                                        onPressed: () async {
                                          await ref
                                              .read(apiProvider)
                                              .runRecurringNow(
                                                  widget.tripId, r.id);
                                          bumpDataVersion(ref);
                                          if (context.mounted) {
                                            showGoaToast(
                                                context, 'Expense created!',
                                                isSuccess: true);
                                          }
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                  _groups.isEmpty
                      ? const GoaEmptyState(
                          icon: LucideIcons.usersRound,
                          title: 'No saved split groups',
                          subtitle:
                              'Create member subsets for recurring carpools or shared rooms.',
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            for (final g in _groups)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: GoaCard(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(g.name,
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium),
                                            Text(
                                                '${titleCase(g.splitMethod)} · ${g.memberIds.length} members'),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        icon: const Icon(LucideIcons.trash2,
                                            size: 18),
                                        onPressed: () async {
                                          await ref
                                              .read(apiProvider)
                                              .deleteSavedSplitGroup(
                                                  widget.tripId, g.id);
                                          _load();
                                        },
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                ],
              ),
      ),
    );
  }
}

class PendingSyncScreen extends ConsumerWidget {
  const PendingSyncScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.goa;
    final state = ref.watch(offlineQueueProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Offline Sync Queue')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: GoaCard(
              color: state.isOnline ? p.successSoft : p.warningSoft,
              child: Row(
                children: [
                  Icon(
                    state.isOnline ? LucideIcons.wifi : LucideIcons.wifiOff,
                    color: state.isOnline ? p.success : p.warning,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      state.isOnline
                          ? 'Online — ready to sync'
                          : 'Offline — changes are saved safely on your phone',
                      style: TextStyle(
                        color: state.isOnline ? p.success : p.warning,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (state.items.isNotEmpty)
                    GoaButton(
                      label: 'Sync All',
                      compact: true,
                      loading: state.flushing,
                      onPressed: () async {
                        final count = await ref
                            .read(offlineQueueProvider.notifier)
                            .flush();
                        bumpDataVersion(ref);
                        if (context.mounted) {
                          showGoaToast(
                            context,
                            'Synced $count items',
                            isSuccess: count > 0,
                          );
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: state.items.isEmpty
                ? const GoaEmptyState(
                    icon: LucideIcons.cloudCheck,
                    title: 'All synced!',
                    subtitle: 'No pending offline operations.',
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: state.items.length,
                    itemBuilder: (_, i) {
                      final op = state.items[i];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: GoaCard(
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${titleCase(op.kind)}: ${op.payload['title'] ?? 'Operation'}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                    Text(
                                      op.lastError ??
                                          'Queued ${timeAgo(op.createdAt)}',
                                      style: TextStyle(
                                        color: op.lastError != null
                                            ? p.danger
                                            : p.textMuted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: Icon(LucideIcons.trash2,
                                    color: p.danger, size: 18),
                                onPressed: () => ref
                                    .read(offlineQueueProvider.notifier)
                                    .discard(op.id),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

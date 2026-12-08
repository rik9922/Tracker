import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/goa_theme.dart';
import '../../state/app_state.dart';
import '../../widgets/goa_widgets.dart';

class MainShellScreen extends ConsumerWidget {
  const MainShellScreen({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.goa;
    final activeTrip = ref.watch(tripsProvider).activeTrip;
    final idx = navigationShell.currentIndex;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: navigationShell,
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Container(
            height: 62,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(31),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.50 : 0.12),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(31),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(31),
                    color: (p.isDark ? const Color(0xFF0E131F) : Colors.white)
                        .withValues(alpha: p.isDark ? 0.80 : 0.84),
                    border: Border.all(
                      color: Colors.white
                          .withValues(alpha: p.isDark ? 0.11 : 0.90),
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    children: [
                      _DockItem(
                        icon: LucideIcons.compass,
                        label: 'Home',
                        selected: idx == 0,
                        onTap: () => navigationShell.goBranch(0),
                      ),
                      _DockItem(
                        icon: LucideIcons.receiptText,
                        label: 'Ledger',
                        selected: idx == 1,
                        onTap: () => navigationShell.goBranch(1),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            if (activeTrip == null) {
                              showGoaToast(
                                context,
                                'Create or select a trip first.',
                                isError: true,
                              );
                              context.push('/trips/create');
                              return;
                            }
                            if (activeTrip.isReadOnly) {
                              showGoaToast(
                                context,
                                'Trip is completed. Reopen to add bills.',
                                isError: true,
                              );
                              return;
                            }
                            context.push('/expense/new?tripId=${activeTrip.id}');
                          },
                          child: Center(
                            child: Container(
                              width: 48,
                              height: 44,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                gradient: p.fabGradient,
                                boxShadow: [
                                  BoxShadow(
                                    color: p.secondary.withValues(alpha: 0.45),
                                    blurRadius: 16,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.add_rounded,
                                color: Colors.white,
                                size: 26,
                              ),
                            ),
                          ),
                        ),
                      ),
                      _DockItem(
                        icon: LucideIcons.scale,
                        label: 'Balances',
                        selected: idx == 2,
                        onTap: () => navigationShell.goBranch(2),
                      ),
                      _DockItem(
                        icon: LucideIcons.userRound,
                        label: 'Account',
                        selected: idx == 3,
                        onTap: () => navigationShell.goBranch(3),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DockItem extends StatelessWidget {
  const _DockItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.goa;
    final color = selected ? p.text : p.textSubtle;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: color,
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_router.dart';
import 'core/theme/goa_theme.dart';
import 'state/app_state.dart';
import 'widgets/glass_atmosphere.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: GoaSplitApp()));
}

class GoaSplitApp extends ConsumerWidget {
  const GoaSplitApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    final themeOverride = ref.watch(themeOverrideProvider);

    return MaterialApp.router(
      title: 'GoaSplit',
      debugShowCheckedModeBanner: false,
      theme: GoaTheme.buildLight(),
      darkTheme: GoaTheme.buildDark(),
      themeMode: themeOverride ?? ThemeMode.system,
      routerConfig: router,
      builder: (context, child) {
        return GoaParticleBackdrop(
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}

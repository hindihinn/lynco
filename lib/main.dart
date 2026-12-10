import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config/supabase_config.dart';
import 'providers/pos_provider.dart';
import 'screens/main_shell.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      statusBarBrightness: Brightness.light,
      systemNavigationBarColor: LyColors.alabaster,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  bool supabaseReady = false;
  if (SupabaseConfig.isConfigured) {
    try {
      await Supabase.initialize(
        url: SupabaseConfig.normalizedUrl,
        publishableKey: SupabaseConfig.supabaseAnonKey,
      );
      supabaseReady = true;
    } catch (e) {
      debugPrint('Supabase initialization failed, falling back to local mode: $e');
    }
  }

  runApp(LyAndCoApp(supabaseInitialized: supabaseReady));
}

class LyAndCoApp extends StatelessWidget {
  final bool supabaseInitialized;
  final PosProvider? provider;

  const LyAndCoApp({
    super.key,
    this.supabaseInitialized = false,
    this.provider,
  });

  @override
  Widget build(BuildContext context) {
    final child = MaterialApp(
      title: 'Ly & Co. Boutique POS',
      debugShowCheckedModeBanner: false,
      theme: LyTheme.build(),
      home: const MainShell(),
    );

    if (provider != null) {
      return ChangeNotifierProvider<PosProvider>.value(
        value: provider!,
        child: child,
      );
    }

    return ChangeNotifierProvider(
      create: (_) => PosProvider(supabaseInitialized: supabaseInitialized),
      child: child,
    );
  }
}

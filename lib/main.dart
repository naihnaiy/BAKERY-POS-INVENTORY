import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'providers/app_provider.dart';
import 'screens/login_screen.dart';
import 'screens/owner/owner_shell.dart';
import 'screens/cashier/cashier_shell.dart';

// Bakery's original phone UI, kept completely intact. Imported with a
// prefix because it declares its own kPrimary/LoginScreen/etc. that would
// otherwise clash with the tablet/web UI's names above.
import 'splashscreen.dart' as phone;

/// Screen width below which the app shows Bakery's original phone UI
/// (SplashScreen → LoginScreen → NotchedNavBar dashboard) instead of the
/// tablet/web UI (LoginScreen → OwnerShell/CashierShell with a side rail).
const double kPhoneBreakpoint = 700;

// ── Blue Palette Constants ────────────────────────────────────────────────────
// Primary blue: #1565C0  Surface: #E3F2FD  Accent: #0D47A1  Text dark: #0A2540
// 🎨 Updated Minimalist Blue Palette (Soft & Clean)
const kPrimary      = Color(0xFF42A5F5); // Soft Sky Blue (Lighter & Cheerful)
const kPrimaryDark  = Color(0xFF1E88E5); // Ocean Breeze (Not "Navy" or "Deep")
const kPrimaryLight = Color(0xFF90CAF9); // Pale Blue (For borders/subtle fills)
const kSurface      = Color(0xFFF1F7FF); // Very Light Wash (For containers)
const kBackground   = Color(0xFFFFFFFF); // Pure White (Essential for Minimalism)
const kAccent       = Color(0xFF64B5F6); // Action Blue
const kCardBg       = Color(0xFFFAFBFF); // Ghost White (Subtle distinction from BG)

// ✍️ Text & Status (Softer than Pure Black/Dark Navy)
const kTextDark     = Color(0xFF334155); // Slate Blue-Grey (Softer on the eyes)
const kTextMid      = Color(0xFF64748B); // Cool Grey for sub-text
const kSuccess      = Color(0xFF66BB6A); // Soft Mint Green
const kWarning      = Color(0xFFFFB74D); // Soft Peach/Amber
const kError        = Color(0xFFEF5350); // Soft Rose Red
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load();
  await Supabase.initialize(
    url:     dotenv.env['SUPABASE_URL']!,
    anonKey: dotenv.env['SUPABASE_ANON_KEY']!,
  );

  runApp(
    ChangeNotifierProvider(
      create: (_) => AppProvider(),
      child: const BakeryApp(),
    ),
  );
}

class BakeryApp extends StatelessWidget {
  const BakeryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'RenJoy Bakery POS',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: kPrimary,
          primary: kPrimary,
          secondary: kAccent,
          surface: kSurface,
          background: kBackground,
          onPrimary: Colors.white,
          onSurface: kTextDark,
        ),
        useMaterial3: true,
        textTheme: GoogleFonts.poppinsTextTheme(),
        appBarTheme: const AppBarTheme(
          backgroundColor: kPrimary,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: kPrimary,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          ),
        ),
        cardTheme: CardThemeData(
          color: kCardBg,
          elevation: 2,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          filled: true,
          fillColor: Colors.white,
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: kPrimary, width: 2),
          ),
        ),
        chipTheme: ChipThemeData(
          selectedColor: kPrimary,
          backgroundColor: Colors.white,
          labelStyle: const TextStyle(fontSize: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          side: const BorderSide(color: Color(0xFFBBDEFB)),
        ),
      ),
      home: const RootNavigator(),
    );
  }
}

class RootNavigator extends StatelessWidget {
  const RootNavigator({super.key});

  @override
  Widget build(BuildContext context) {
    return MediaQuery.of(context).size.width < kPhoneBreakpoint
        ? const phone.SplashScreen() // Bakery's original phone UI, untouched
        : const _TabletWebRoot();    // bakerym2's rail-based UI
  }
}

/// bakerym2's original login/role routing, used only on tablet/web widths.
class _TabletWebRoot extends StatelessWidget {
  const _TabletWebRoot();

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, app, _) {
        if (app.currentUser == null) return const LoginScreen();
        if (app.currentUser!.isOwnerOrManager) return const OwnerShell();
        return const CashierShell();
      },
    );
  }
}

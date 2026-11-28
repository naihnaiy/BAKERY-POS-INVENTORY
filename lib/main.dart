import 'dart:async';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'providers/app_provider.dart';
import 'models.dart' show BakeryUser;
import 'screens/login_screen.dart';
import 'screens/owner/owner_shell.dart';
import 'screens/cashier/cashier_shell.dart';

// Bakery's original phone UI, kept completely intact. Imported with a
// prefix because it declares its own kPrimary/LoginScreen/etc. that would
// otherwise clash with the tablet/web UI's names above.
import 'splashscreen.dart' as phone;
import 'dashboard.dart' as phone_dash;
import 'login_screen.dart' as phone_login;

/// Screen width below which the app shows Bakery's original phone UI
/// (SplashScreen → LoginScreen → NotchedNavBar dashboard) instead of the
/// tablet/web UI (LoginScreen → OwnerShell/CashierShell with a side rail).
const double kPhoneBreakpoint = 700;

// ── Blue Palette Constants ────────────────────────────────────────────────────
// Slate blue, matched to the phone UI (dashboard.dart / nav_bar.dart).
const kPrimary      = Color(0xFF355872); // Slate Blue (same as phone kPrimary)
const kPrimaryDark  = Color(0xFF2A4659); // Deeper slate for pressed/emphasis
const kPrimaryLight = Color(0xFFA9C1D3); // Pale slate (borders/subtle fills)
const kSurface      = Color(0xFFEAF1F8); // Light wash (same as phone tinted bg)
const kBackground   = Color(0xFFFFFFFF); // Pure White (Essential for Minimalism)
const kAccent       = Color(0xFF4A90B8); // Action Blue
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
      // Flutter web/desktop ignores mouse drags on scroll views by default,
      // so sideways-scrolling rows couldn't be moved with a mouse. Allow it.
      scrollBehavior: const MaterialScrollBehavior().copyWith(
        dragDevices: {
          PointerDeviceKind.touch,
          PointerDeviceKind.mouse,
          PointerDeviceKind.trackpad,
          PointerDeviceKind.stylus,
        },
      ),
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
          side: const BorderSide(color: Color(0xFFD6E3ED)),
        ),
      ),
      home: const RootNavigator(),
    );
  }
}

/// Re-checks the width on every resize. This only works because neither UI
/// below navigates on the *root* navigator: the phone UI gets its own nested
/// Navigator, so its pushReplacement calls can't remove this widget.
class RootNavigator extends StatelessWidget {
  const RootNavigator({super.key});

  @override
  Widget build(BuildContext context) {
    // The phone UI is owner-only, so signed-in staff always stay on the
    // web/desktop UI, even in a narrow window.
    final user = context.select<AppProvider, BakeryUser?>((a) => a.currentUser);
    final isStaff = user != null && !user.isOwner;
    return MediaQuery.sizeOf(context).width < kPhoneBreakpoint && !isStaff
        ? const _PhoneRoot()       // Bakery's original phone UI
        : const _TabletWebRoot();  // bakerym2's rail-based UI
  }
}

/// Hosts the phone UI in its own Navigator so its route changes stay inside it.
class _PhoneRoot extends StatefulWidget {
  const _PhoneRoot();
  @override
  State<_PhoneRoot> createState() => _PhoneRootState();
}

class _PhoneRootState extends State<_PhoneRoot> {
  final _navKey = GlobalKey<NavigatorState>();
  StreamSubscription<AuthState>? _authSub;
  bool _restoring = false;

  @override
  void initState() {
    super.initState();
    // A saved session (page reload, or window shrunk while signed in) needs
    // its profile loaded first so we know whether it's the owner. If it's
    // staff, RootNavigator switches to the web UI once currentUser is set.
    final app = context.read<AppProvider>();
    if (Supabase.instance.client.auth.currentUser != null &&
        app.currentUser == null) {
      _restoring = true;
      app.restoreSession().whenComplete(() {
        if (mounted) setState(() => _restoring = false);
      });
    }
    // Phone logout (nav_bar.dart) only signs out of Supabase; send the user
    // back to the phone login screen when that happens.
    _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedOut &&
          !phone_login.LoginScreen.isShowing) {
        _navKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const phone_login.LoginScreen()),
          (_) => false,
        );
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    // Owner already signed in → skip the splash + login screens.
    final signedIn = Supabase.instance.client.auth.currentUser != null &&
        context.read<AppProvider>().currentUser?.isOwner == true;
    return NavigatorPopHandler(
      onPopWithResult: (_) => _navKey.currentState?.maybePop(),
      child: Navigator(
        key: _navKey,
        onGenerateRoute: (_) => MaterialPageRoute(
          builder: (_) => signedIn
              ? const phone_dash.DashboardScreen()
              : const phone.SplashScreen(),
        ),
      ),
    );
  }
}

/// bakerym2's original login/role routing, used only on tablet/web widths.
class _TabletWebRoot extends StatefulWidget {
  const _TabletWebRoot();
  @override
  State<_TabletWebRoot> createState() => _TabletWebRootState();
}

class _TabletWebRootState extends State<_TabletWebRoot> {
  @override
  void initState() {
    super.initState();
    // Reuse a session from the phone UI's login instead of asking again.
    WidgetsBinding.instance.addPostFrameCallback(
        (_) => context.read<AppProvider>().restoreSession());
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppProvider>(
      builder: (context, app, _) {
        if (app.currentUser == null) {
          final hasSession = Supabase.instance.client.auth.currentUser != null;
          if (hasSession && app.isLoading) {
            return const Scaffold(body: Center(child: CircularProgressIndicator()));
          }
          return const LoginScreen();
        }
        if (app.currentUser!.isOwnerOrManager) return const OwnerShell();
        return const CashierShell();
      },
    );
  }
}

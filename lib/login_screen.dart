import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'providers/app_provider.dart';
import 'signup_screen.dart';
import 'dashboard.dart';

const Color kPrimary = Color(0xFF355872);
final supabase = Supabase.instance.client;

TextStyle _ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Poppins');

class LoginScreen extends StatefulWidget {
  const LoginScreen({Key? key}) : super(key: key);

  /// True while a phone LoginScreen is mounted. main.dart checks this so a
  /// sign-out triggered *from* this screen (non-owner rejected) doesn't
  /// replace it and wipe the error message.
  static bool isShowing = false;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController    = TextEditingController();
  final _passwordController = TextEditingController();

  bool    _isLoading       = false;
  bool    _obscurePassword = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    LoginScreen.isShowing = true;
  }

  @override
  void dispose() {
    LoginScreen.isShowing = false;
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ── Supabase sign-in ──────────────────────────────────────────────────────
  Future<void> _handleLogin() async {
    setState(() { _errorMessage = null; _isLoading = true; });

    if (_emailController.text.trim().isEmpty || _passwordController.text.isEmpty) {
      setState(() { _errorMessage = 'Please fill in all fields.'; _isLoading = false; });
      return;
    }

    try {
      // 1. Sign in with Supabase Auth
      await supabase.auth.signInWithPassword(
        email:    _emailController.text.trim(),
        password: _passwordController.text,
      );

      // 2. Fetch role from profiles
      final profile = await supabase
          .from('profiles')
          .select('role')
          .eq('id', supabase.auth.currentUser!.id)
          .single();

      final role = profile['role'] as String;

      // 3. Route based on role
      // The phone UI is the owner's app only. Staff (cashier, manager, baker,
      // helper) use the web/desktop UI, which has the POS and role routing.
      if (role != 'owner') {
        await supabase.auth.signOut();
        if (mounted) {
          setState(() => _errorMessage =
              'The mobile app is for the owner only. '
              'Please sign in on a tablet or computer.');
        }
        return;
      }
      if (mounted) {
        // Load the owner into AppProvider too, so the web UI and the shared
        // product actions see the same signed-in user.
        context.read<AppProvider>().restoreSession();
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const DashboardScreen()),
        );
      }
    } on AuthException catch (e) {
      setState(() => _errorMessage = _parseAuthError(e.message));
    } catch (e) {
      debugPrint('Login error: $e');
      setState(() => _errorMessage = 'Login failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _parseAuthError(String message) {
    final m = message.toLowerCase();
    if (m.contains('invalid login credentials'))  return 'Invalid email or password. Please check and try again.';
    if (m.contains('user not found'))             return 'No account found with this email. Please sign up.';
    if (m.contains('email not confirmed'))        return 'Please verify your email before signing in. Check your inbox.';
    if (m.contains('invalid email'))              return 'Invalid email format.';
    if (m.contains('blocked'))                    return 'This account has been blocked. Contact support.';
    if (m.contains('too many'))                   return 'Too many login attempts. Please try again later.';
    if (m.contains('network'))                    return 'Network error. Please check your internet connection.';
    if (m.contains('timeout'))                    return 'Connection timeout. Please try again.';
    return message;
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final isMobile     = MediaQuery.of(context).size.width < 600;
    final screenHeight = MediaQuery.of(context).size.height;

    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isMobile ? 20 : 40,
              vertical:   isMobile ? 30 : 40,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(height: screenHeight * 0.02),

                // ── Logo ──
                Container(
                  width:  isMobile ? 100 : 120,
                  height: isMobile ? 100 : 120,
                  decoration: BoxDecoration(
                    color: kPrimary,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Icon(Icons.shopping_bag_rounded,
                      color: Colors.white, size: isMobile ? 50 : 60),
                ),
                SizedBox(height: isMobile ? 30 : 40),

                Text('Welcome Back',
                    style: _ts(isMobile ? 28 : 32,
                        w: FontWeight.w800, color: const Color(0xFF1A2D3D)),
                    textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text('Sign in to your bakery POS',
                    style: _ts(isMobile ? 13 : 14, color: Colors.grey.shade600),
                    textAlign: TextAlign.center),
                SizedBox(height: isMobile ? 24 : 32),

                // ── Error banner ──
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEBEE),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.red.shade200),
                    ),
                    child: Row(children: [
                      Icon(Icons.error_outline, color: Colors.red.shade500, size: 18),
                      const SizedBox(width: 8),
                      Expanded(child: Text(_errorMessage!,
                          style: _ts(12, color: Colors.red.shade700))),
                    ]),
                  ),
                  const SizedBox(height: 16),
                ],

                // ── Email ──
                _buildLabel('Email', isMobile),
                SizedBox(height: isMobile ? 6 : 8),
                _buildTextField(_emailController, 'you@bakery.com', isMobile,
                    keyboardType: TextInputType.emailAddress),
                SizedBox(height: isMobile ? 16 : 20),

                // ── Password ──
                _buildLabel('Password', isMobile),
                SizedBox(height: isMobile ? 6 : 8),
                _buildTextField(_passwordController, 'Enter your password', isMobile,
                    obscure: _obscurePassword,
                    toggleObscure: () =>
                        setState(() => _obscurePassword = !_obscurePassword)),
                SizedBox(height: isMobile ? 20 : 28),

                // ── Submit ──
                ElevatedButton(
                  onPressed: _isLoading ? null : _handleLogin,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimary,
                    foregroundColor: Colors.white,
                    padding: EdgeInsets.symmetric(vertical: isMobile ? 14 : 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0,
                    disabledBackgroundColor: Colors.grey.shade400,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: Center(
                      child: _isLoading
                          ? SizedBox(
                              height: isMobile ? 18 : 20,
                              width:  isMobile ? 18 : 20,
                              child: const CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2))
                          : Text('Sign In',
                              style: _ts(isMobile ? 14 : 16, w: FontWeight.w600)),
                    ),
                  ),
                ),
                SizedBox(height: isMobile ? 16 : 20),

                // ── Register link ──
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text("Don't have an account? ",
                      style: _ts(isMobile ? 12 : 14, color: Colors.grey.shade600)),
                  GestureDetector(
                    onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const SignupScreen())),
                    child: Text('Register now',
                        style: _ts(isMobile ? 12 : 14,
                            w: FontWeight.w600, color: kPrimary)),
                  ),
                ]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Reusable field widgets ─────────────────────────────────────────────────
  Widget _buildLabel(String text, bool isMobile) => Align(
    alignment: Alignment.centerLeft,
    child: Text(text,
        style: _ts(isMobile ? 11 : 12, w: FontWeight.w600, color: Colors.black54)),
  );

  Widget _buildTextField(
    TextEditingController controller,
    String hint,
    bool isMobile, {
    TextInputType keyboardType = TextInputType.text,
    bool? obscure,
    VoidCallback? toggleObscure,
  }) =>
      TextField(
        controller:   controller,
        keyboardType: keyboardType,
        obscureText:  obscure ?? false,
        enabled:      !_isLoading,
        style:        _ts(isMobile ? 13 : 14),
        decoration: InputDecoration(
          hintText:  hint,
          hintStyle: _ts(isMobile ? 13 : 14, color: Colors.grey.shade400),
          contentPadding: EdgeInsets.symmetric(
              horizontal: isMobile ? 14 : 16, vertical: isMobile ? 12 : 14),
          suffixIcon: toggleObscure != null
              ? Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: GestureDetector(
                    onTap: toggleObscure,
                    child: Icon(
                      obscure! ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: isMobile ? 18 : 20, color: Colors.grey.shade500,
                    ),
                  ),
                )
              : null,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: Colors.grey.shade300)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: kPrimary, width: 2)),
        ),
      );
}
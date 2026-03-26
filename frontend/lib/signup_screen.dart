import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'login_screen.dart';

const Color kPrimary = Color(0xFF355872);
final supabase = Supabase.instance.client;

TextStyle _ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Poppins');

class SignupScreen extends StatefulWidget {
  const SignupScreen({Key? key}) : super(key: key);

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _fullNameController        = TextEditingController();
  final _emailController           = TextEditingController();
  final _passwordController        = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool    _isLoading              = false;
  bool    _obscurePassword        = true;
  bool    _obscureConfirmPassword = true;
  String? _errorMessage;

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleSignup() async {
    setState(() => _errorMessage = null);

    final fullName = _fullNameController.text.trim();
    final email    = _emailController.text.trim();
    final password = _passwordController.text;
    final confirm  = _confirmPasswordController.text;

    if (fullName.isEmpty || email.isEmpty || password.isEmpty || confirm.isEmpty) {
      setState(() => _errorMessage = 'Please fill in all fields.');
      return;
    }
    if (password != confirm) {
      setState(() => _errorMessage = 'Passwords do not match.');
      return;
    }
    if (password.length < 6) {
      setState(() => _errorMessage = 'Password must be at least 6 characters.');
      return;
    }
    if (!RegExp(r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$').hasMatch(email)) {
      setState(() => _errorMessage = 'Please enter a valid email address.');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final res = await supabase.auth.signUp(
        email: email,
        password: password,
        data: {
          'full_name': fullName,
          'role':      'Owner',        // always Owner on self-registration
        },
      );

      if (res.user != null) {
        await supabase.from('profiles').insert({
          'id':        res.user!.id,
          'full_name': fullName,
          'email':     email,
          'role':      'owner',
        });
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Account created! Check your email to verify your account.'),
            backgroundColor: Colors.green,
            duration: Duration(seconds: 4),
          ),
        );
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const LoginScreen()),
        );
      }
    } on AuthException catch (e) {
      setState(() => _errorMessage = _parseAuthError(e.message));
    } catch (e) {
      debugPrint('Signup error: $e');
      setState(() => _errorMessage = 'Sign up failed. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  String _parseAuthError(String message) {
    final m = message.toLowerCase();
    if (m.contains('already registered') || m.contains('already exists')) {
      return 'Email already registered. Try logging in instead.';
    }
    if (m.contains('invalid email')) return 'Invalid email address.';
    if (m.contains('weak password'))  return 'Password is too weak.';
    return message;
  }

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

                Text('Create Owner Account',
                    style: _ts(isMobile ? 28 : 32,
                        w: FontWeight.w800, color: const Color(0xFF1A2D3D)),
                    textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text('Register to manage your bakery POS',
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

                // ── Full Name ──
                _buildLabel('Full Name', isMobile),
                SizedBox(height: isMobile ? 6 : 8),
                _buildTextField(_fullNameController, 'Juan dela Cruz', isMobile),
                SizedBox(height: isMobile ? 14 : 16),

                // ── Email ──
                _buildLabel('Email', isMobile),
                SizedBox(height: isMobile ? 6 : 8),
                _buildTextField(_emailController, 'you@bakery.com', isMobile,
                    keyboardType: TextInputType.emailAddress),
                SizedBox(height: isMobile ? 14 : 16),

                // ── Password ──
                _buildLabel('Password', isMobile),
                SizedBox(height: isMobile ? 6 : 8),
                _buildTextField(_passwordController, 'Enter password', isMobile,
                    obscure: _obscurePassword,
                    toggleObscure: () =>
                        setState(() => _obscurePassword = !_obscurePassword)),
                SizedBox(height: isMobile ? 14 : 16),

                // ── Confirm Password ──
                _buildLabel('Confirm Password', isMobile),
                SizedBox(height: isMobile ? 6 : 8),
                _buildTextField(_confirmPasswordController, 'Confirm password', isMobile,
                    obscure: _obscureConfirmPassword,
                    toggleObscure: () =>
                        setState(() => _obscureConfirmPassword = !_obscureConfirmPassword)),
                SizedBox(height: isMobile ? 20 : 28),

                // ── Submit ──
                ElevatedButton(
                  onPressed: _isLoading ? null : _handleSignup,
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
                          : Text('Create Account',
                              style: _ts(isMobile ? 14 : 16, w: FontWeight.w600)),
                    ),
                  ),
                ),
                SizedBox(height: isMobile ? 16 : 20),

                // ── Login link ──
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text('Already have an account? ',
                      style: _ts(isMobile ? 12 : 14, color: Colors.grey.shade600)),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pushReplacement(
                        MaterialPageRoute(builder: (_) => const LoginScreen())),
                    child: Text('Sign in',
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
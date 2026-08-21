import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';

class AuthService {
  static final AuthService _instance = AuthService._internal();
  
  factory AuthService() {
    return _instance;
  }
  
  AuthService._internal();

  final supabase = Supabase.instance.client;

  // Get current user
  User? get currentUser => supabase.auth.currentUser;

  // Check if user is logged in
  bool get isLoggedIn => currentUser != null;

  // Sign up with email and password (with retry logic)
  Future<AuthResponse> signUp({
    required String email,
    required String password,
  }) async {
    int retries = 0;
    const maxRetries = 2;
    
    while (retries <= maxRetries) {
      try {
        debugPrint('Starting signup with email: $email (attempt ${retries + 1})');
        final response = await supabase.auth.signUp(
          email: email,
          password: password,
        );
        debugPrint('Signup successful for: $email');
        return response;
      } catch (e) {
        debugPrint('Signup error for $email: $e');
        
        // Retry on server errors (5xx)
        if (e.toString().contains('500') && retries < maxRetries) {
          retries++;
          await Future.delayed(Duration(seconds: 2 * retries)); // Exponential backoff
          continue;
        }
        
        rethrow;
      }
    }
    
    throw Exception('Signup failed after multiple attempts');
  }

  // Sign in with email and password
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    try {
      debugPrint('Starting signin with email: $email');
      final response = await supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );
      debugPrint('Signin successful for: $email');
      return response;
    } catch (e) {
      debugPrint('Signin error for $email: $e');
      rethrow;
    }
  }

  // Sign out
  Future<void> signOut() async {
    try {
      debugPrint('Signing out...');
      await supabase.auth.signOut();
      debugPrint('Signout successful');
    } catch (e) {
      debugPrint('Signout error: $e');
      rethrow;
    }
  }

  Future<void> clockIn() async {
  try {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    final profile = await supabase
        .from('profiles')
        .select('role, owner_id')
        .eq('id', user.id)
        .single();
    if (profile['role'] == 'owner') return;
    await supabase.from('shift_logs').insert({
      'staff_id': user.id,
      'owner_id': profile['owner_id'],
    });
    debugPrint('Clocked in: ${user.id}');
  } catch (e) {
    debugPrint('Clock in failed: $e');
  }
}

Future<void> clockOut() async {
  try {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    await supabase
        .from('shift_logs')
        .update({'clocked_out_at': DateTime.now().toIso8601String()})
        .eq('staff_id', user.id)
        .isFilter('clocked_out_at', null);
    debugPrint('Clocked out: ${user.id}');
  } catch (e) {
    debugPrint('Clock out failed: $e');
  }
}

  // Listen to auth state changes
  Stream<AuthState> get authStateChanges => supabase.auth.onAuthStateChange;
}

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ── Constants ─────────────────────────────────────────────────────────────────
const Color kStaffPrimary  = Color(0xFF355872);
const Color kStaffSurface  = Color(0xFFF7F8FA);
const Color kStaffText     = Color(0xFF1A2535);
const Color kStaffSubtext  = Color(0xFF8A96A3);
const Color kStaffDivider  = Color(0xFFECEEF1);
const Color kStaffGreen    = Color(0xFF1B7E4B);
const Color kStaffGreenBg  = Color(0xFFE6F4ED);
const Color kStaffRed      = Color(0xFFB91C1C);
const Color kStaffRedBg    = Color(0xFFFFEEEE);
const Color kStaffBlue     = Color(0xFF1D6FA4);
const Color kStaffBlueBg   = Color(0xFFE8F2FA);
const Color kStaffPurple   = Color(0xFF6A1B9A);
const Color kStaffPurpleBg = Color(0xFFF3E5F5);

final _sb = Supabase.instance.client;

TextStyle _ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Poppins');

Widget _label(String t) =>
    Text(t, style: _ts(12, w: FontWeight.w600, color: Colors.black54));

Widget _field(TextEditingController c, String hint,
    {bool obscure = false, bool enabled = true, Widget? suffix}) =>
    TextField(
      controller: c, obscureText: obscure, enabled: enabled,
      style: _ts(13, color: enabled ? Colors.black87 : Colors.grey.shade500),
      decoration: InputDecoration(
        hintText: hint, suffixIcon: suffix,
        hintStyle: _ts(12, color: Colors.grey.shade400),
        filled: !enabled, fillColor: Colors.grey.shade50,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade200)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: kStaffPrimary, width: 1.5))));

const List<String> _roles = ['cashier', 'baker', 'helper'];
const Map<String, String> _roleLabel = {
  'cashier': 'Cashier',
  'baker':   'Baker',
  'helper':  'Helper',
};
const Map<String, Color> _roleColor = {
  'cashier': kStaffBlue,
  'baker':   kStaffGreen,
  'helper':  kStaffPurple,
};
const Map<String, Color> _roleBg = {
  'cashier': kStaffBlueBg,
  'baker':   kStaffGreenBg,
  'helper':  kStaffPurpleBg,
};
const Map<String, IconData> _roleIcon = {
  'cashier': Icons.point_of_sale_rounded,
  'baker':   Icons.bakery_dining_rounded,
  'helper':  Icons.handyman_outlined,
};

// ── Screen ────────────────────────────────────────────────────────────────────
class StaffScreen extends StatefulWidget {
  const StaffScreen({super.key});
  @override State<StaffScreen> createState() => _StaffScreenState();
}

class _StaffScreenState extends State<StaffScreen> {
  List<Map<String, dynamic>> _staff = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _fetchStaff(); }

  // ── Fetch ─────────────────────────────────────────────────────────────────
  Future<void> _fetchStaff() async {
    setState(() => _loading = true);
    try {
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('profiles')
            .select('id, full_name, role, is_active')
            .eq('owner_id', _sb.auth.currentUser!.id)
            .neq('role', 'owner')
            .order('full_name'));
      setState(() {
        _staff  = rows;
        _loading = false;
        _error   = null;
      });
    } catch (e) {
      setState(() { _error = 'Failed to load: $e'; _loading = false; });
    }
  }

Future<void> _createStaff({
  required String fullName,
  required String email,
  required String password,
  required String role,
}) async {
  final ownerSession = _sb.auth.currentSession;
  final ownerId = _sb.auth.currentUser?.id;

  if (ownerSession == null || ownerId == null) {
    _snack('Session expired. Please log in again.', Colors.red);
    return;
  }

  try {
    // 1. Try signing up the staff user
    AuthResponse? res;
    try {
      res = await _sb.auth.signUp(
        email: email,
        password: password,
        data: {'full_name': fullName},
      );
    } on AuthApiException catch (e) {
      if (e.code == 'user_already_exists') {
        // Auth user exists but no profile — sign them in to get their ID
        final signInRes = await _sb.auth.signInWithPassword(
          email: email,
          password: password,
        );
        res = signInRes as AuthResponse?;
      } else {
        rethrow;
      }
    }

    if (res?.user == null) throw Exception('Could not get user');
    final staffId = res!.user!.id;

    // 2. Insert profile (auth.uid() is staff user at this point)
    await _sb.from('profiles').upsert({
      'id':        staffId,
      'full_name': fullName,
      'role':      role,
      'owner_id':  ownerId,
      'is_active': true,
    });

    // 3. Restore owner session
    await _sb.auth.setSession(ownerSession.refreshToken!);

    await _fetchStaff();
    _snack('Staff account created!', Colors.green);

  } catch (e) {
    debugPrint('=== ERROR: $e ===');

    // Always restore owner session
    try {
      await _sb.auth.setSession(ownerSession.refreshToken!);
    } catch (e2) {
      debugPrint('Failed to restore owner session: $e2');
    }

    final msg = e.toString();
    if (msg.contains('invalid_email')) {
      _snack('Invalid email address.', Colors.orange);
    } else if (msg.contains('weak_password')) {
      _snack('Password too weak. Use at least 6 characters.', Colors.orange);
    } else if (msg.contains('Invalid login credentials')) {
      _snack('This email is already registered with a different password.', Colors.orange);
    } else {
      _snack('Failed to create: $e', Colors.red);
    }
  }
}
  // ── Update staff ──────────────────────────────────────────────────────────
  Future<void> _updateStaff(String id, {
    required String fullName,
    required String role,
  }) async {
    try {
      await _sb.from('profiles').update({
        'full_name': fullName,
        'role':      role,
      }).eq('id', id);
      await _fetchStaff();
      _snack('Staff updated', Colors.green);
    } catch (e) { _snack('Failed to update: $e', Colors.red); }
  }

  // ── Toggle active status ──────────────────────────────────────────────────
  Future<void> _toggleActive(String id, bool currentStatus) async {
    try {
      await _sb.from('profiles')
          .update({'is_active': !currentStatus}).eq('id', id);
      await _fetchStaff();
      _snack(!currentStatus ? 'Staff activated' : 'Staff deactivated',
          !currentStatus ? Colors.green : Colors.orange);
    } catch (e) { _snack('Failed: $e', Colors.red); }
  }

  // ── Reset password ────────────────────────────────────────────────────────
  Future<void> _resetPassword(String email) async {
    try {
      await _sb.auth.resetPasswordForEmail(email);
      _snack('Password reset email sent to $email', Colors.green);
    } catch (e) { _snack('Failed: $e', Colors.red); }
  }

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: _ts(13)), backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12)));
  }

  // ── Add Staff Dialog ──────────────────────────────────────────────────────
  void _showAddDialog() {
    final nameC     = TextEditingController();
    final emailC    = TextEditingController();
    final passC     = TextEditingController();
    String role     = 'cashier';
    bool   saving   = false;
    bool   showPass = false;

    showDialog<void>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) => Dialog(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [

            // Title
            Row(children: [
              Container(width: 42, height: 42,
                decoration: BoxDecoration(color: kStaffBlueBg,
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.person_add_outlined,
                    color: kStaffBlue, size: 22)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text('Add Staff', style: _ts(18, w: FontWeight.bold)),
                Text('Create a new staff account',
                    style: _ts(12, color: Colors.grey.shade500)),
              ])),
            ]),
            const SizedBox(height: 20),

            // Full name
            _label('Full Name'), const SizedBox(height: 6),
            _field(nameC, 'e.g. Juan dela Cruz'),
            const SizedBox(height: 16),

            // Role
            _label('Role'), const SizedBox(height: 6),
            Container(
              height: 44, padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(10)),
              child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                value: role, isExpanded: true,
                icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                style: _ts(13, color: Colors.black87),
                items: _roles.map((r) => DropdownMenuItem(
                  value: r,
                  child: Row(children: [
                    Icon(_roleIcon[r], size: 16, color: _roleColor[r]),
                    const SizedBox(width: 8),
                    Text(_roleLabel[r]!, style: _ts(13)),
                  ]))).toList(),
                onChanged: (v) => setS(() => role = v ?? role),
              ))),
            const SizedBox(height: 16),

            // Email
            _label('Email'), const SizedBox(height: 6),
            _field(emailC, 'e.g. juan@bakery.com'),
            const SizedBox(height: 16),

            // Password
            _label('Password'), const SizedBox(height: 6),
            _field(passC, 'Min. 6 characters', obscure: !showPass,
              suffix: IconButton(
                icon: Icon(showPass ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                    size: 18, color: Colors.grey.shade500),
                onPressed: () => setS(() => showPass = !showPass))),
            const SizedBox(height: 6),
            Row(children: [
              Icon(Icons.info_outline, size: 12,
                  color: kStaffPrimary.withOpacity(0.7)),
              const SizedBox(width: 4),
              Text('Owner sets the password — share it with your staff',
                  style: _ts(11, color: kStaffPrimary.withOpacity(0.8))
                      .copyWith(fontStyle: FontStyle.italic)),
            ]),
            const SizedBox(height: 24),

            // Actions
            Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx),
                style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
                child: Text('Cancel', style: _ts(14, color: Colors.black54)))),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton(
                onPressed: saving ? null : () async {
                  if (nameC.text.trim().isEmpty) {
                    _snack('Enter full name', Colors.orange); return;
                  }
                  if (emailC.text.trim().isEmpty) {
                    _snack('Enter email', Colors.orange); return;
                  }
                  if (passC.text.trim().length < 6) {
                    _snack('Password must be at least 6 characters',
                        Colors.orange); return;
                  }
                  setS(() => saving = true);
                  await _createStaff(
                    fullName: nameC.text.trim(),
                    email:    emailC.text.trim(),
                    password: passC.text.trim(),
                    role:     role,
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: kStaffPrimary, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    elevation: 0),
                child: saving
                    ? const SizedBox(height: 18, width: 18,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text('Create Account', style: _ts(14, w: FontWeight.w600)))),
            ]),
           ])))));
  }

  // ── Edit Staff Dialog ─────────────────────────────────────────────────────
  void _showEditDialog(Map<String, dynamic> s) {
    final nameC = TextEditingController(text: s['full_name'] as String);
    String role = s['role'] as String? ?? 'cashier';
    bool saving = false;

    showDialog<void>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) => Dialog(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [

            Row(children: [
              Container(width: 42, height: 42,
                decoration: BoxDecoration(color: kStaffBlueBg,
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.edit_outlined,
                    color: kStaffBlue, size: 22)),
              const SizedBox(width: 12),
              Text('Edit Staff', style: _ts(18, w: FontWeight.bold)),
            ]),
            const SizedBox(height: 20),

            _label('Full Name'), const SizedBox(height: 6),
            _field(nameC, 'Full name'),
            const SizedBox(height: 16),

            _label('Role'), const SizedBox(height: 6),
            Container(
              height: 44, padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(10)),
              child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                value: role, isExpanded: true,
                icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                style: _ts(13, color: Colors.black87),
                items: _roles.map((r) => DropdownMenuItem(
                  value: r,
                  child: Row(children: [
                    Icon(_roleIcon[r], size: 16, color: _roleColor[r]),
                    const SizedBox(width: 8),
                    Text(_roleLabel[r]!, style: _ts(13)),
                  ]))).toList(),
                onChanged: (v) => setS(() => role = v ?? role),
              ))),
            const SizedBox(height: 24),

            Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx),
                style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
                child: Text('Cancel', style: _ts(14, color: Colors.black54)))),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton(
                onPressed: saving ? null : () async {
                  if (nameC.text.trim().isEmpty) {
                    _snack('Enter full name', Colors.orange); return;
                  }
                  setS(() => saving = true);
                  await _updateStaff(s['id'] as String,
                      fullName: nameC.text.trim(), role: role);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: kStaffPrimary, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    elevation: 0),
                child: saving
                    ? const SizedBox(height: 18, width: 18,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text('Update', style: _ts(14, w: FontWeight.w600)))),
            ]),
          ])))));
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: kStaffSurface,
    body: SafeArea(child: Column(children: [

      // Header
      Container(color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Row(children: [
          GestureDetector(onTap: () => Navigator.pop(context),
            child: const Padding(padding: EdgeInsets.only(right: 10),
              child: Icon(Icons.arrow_back_ios_new_rounded, size: 18,
                  color: kStaffText))),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text('Staff', style: _ts(24, w: FontWeight.w800, color: kStaffText)
                .copyWith(letterSpacing: -0.5)),
            Text('Manage your team', style: _ts(12, color: kStaffSubtext)),
          ])),
          // Staff count chip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: kStaffBlueBg,
                borderRadius: BorderRadius.circular(20)),
            child: Text('${_staff.where((s) => s['is_active'] == true).length} active',
                style: _ts(12, w: FontWeight.w600, color: kStaffBlue))),
          const SizedBox(width: 8),
          // Add button
          GestureDetector(
            onTap: () => _showAddDialog(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: kStaffPrimary,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(color: kStaffPrimary.withOpacity(0.25),
                      blurRadius: 8, offset: const Offset(0, 3))]),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.person_add_outlined, color: Colors.white, size: 16),
                const SizedBox(width: 5),
                Text('Add Staff', style: _ts(12, w: FontWeight.w600,
                    color: Colors.white)),
              ]))),
        ])),

      // List
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator(color: kStaffPrimary))
          : _error != null
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!, style: _ts(13, color: Colors.red)),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _fetchStaff,
                      style: ElevatedButton.styleFrom(
                          backgroundColor: kStaffPrimary),
                      child: Text('Retry', style: _ts(13, color: Colors.white))),
                ]))
              : _staff.isEmpty
                  ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 64, height: 64,
                        decoration: const BoxDecoration(
                            color: kStaffBlueBg, shape: BoxShape.circle),
                        child: const Icon(Icons.people_outline_rounded,
                            size: 28, color: kStaffBlue)),
                      const SizedBox(height: 14),
                      Text('No staff yet', style: _ts(15, w: FontWeight.w700,
                          color: kStaffText)),
                      const SizedBox(height: 4),
                      Text('Tap Add Staff to create an account',
                          style: _ts(12, color: kStaffSubtext)),
                    ]))
                  : RefreshIndicator(color: kStaffPrimary, onRefresh: _fetchStaff,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                        itemCount: _staff.length,
                        itemBuilder: (_, i) => _staffCard(_staff[i])))),
    ])),
  );

  // ── Staff Card ────────────────────────────────────────────────────────────
  Widget _staffCard(Map<String, dynamic> s) {
    final name     = s['full_name'] as String? ?? '—';
    final role     = s['role'] as String? ?? 'cashier';
    final isActive = s['is_active'] as bool? ?? true;
    final roleC    = _roleColor[role] ?? kStaffBlue;
    final roleBg   = _roleBg[role]   ?? kStaffBlueBg;
    final roleIc   = _roleIcon[role] ?? Icons.person_outline;
    final roleLbl  = _roleLabel[role] ?? role;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.grey.shade200,
            blurRadius: 6, offset: const Offset(0, 3))],
        border: !isActive
            ? Border.all(color: Colors.grey.shade200)
            : null,
      ),
      child: Opacity(
        opacity: isActive ? 1.0 : 0.6,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [

            // Avatar
            Container(width: 52, height: 52,
              decoration: BoxDecoration(color: roleBg,
                  borderRadius: BorderRadius.circular(14)),
              child: Center(child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : '?',
                style: _ts(22, w: FontWeight.w800, color: roleC)))),
            const SizedBox(width: 14),

            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text(name, style: _ts(15, w: FontWeight.bold, color: kStaffText)),
              const SizedBox(height: 5),
              Row(children: [
                // Role chip
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: roleBg,
                      borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(roleIc, size: 11, color: roleC),
                    const SizedBox(width: 4),
                    Text(roleLbl, style: _ts(10, w: FontWeight.w600, color: roleC)),
                  ])),
                const SizedBox(width: 6),
                // Status chip
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: isActive ? kStaffGreenBg : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(20)),
                  child: Text(isActive ? 'Active' : 'Inactive',
                      style: _ts(10, w: FontWeight.w600,
                          color: isActive ? kStaffGreen : Colors.grey.shade500))),
              ]),
            ])),

            // Menu
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_vert, size: 20, color: Colors.grey.shade400),
              color: Colors.white, surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              onSelected: (v) {
                if (v == 'edit')   _showEditDialog(s);
                if (v == 'toggle') _toggleActive(s['id'] as String, isActive);
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', child: Row(children: [
                  Icon(Icons.edit_outlined, size: 16, color: kStaffPrimary),
                  const SizedBox(width: 8),
                  Text('Edit', style: _ts(13))])),
                PopupMenuItem(value: 'toggle', child: Row(children: [
                  Icon(isActive ? Icons.person_off_outlined
                      : Icons.person_outlined,
                      size: 16,
                      color: isActive ? Colors.orange.shade600 : kStaffGreen),
                  const SizedBox(width: 8),
                  Text(isActive ? 'Deactivate' : 'Activate',
                      style: _ts(13, color: isActive
                          ? Colors.orange.shade600 : kStaffGreen))])),
              ]),
          ]),
        ),
      ),
    );
  }
}
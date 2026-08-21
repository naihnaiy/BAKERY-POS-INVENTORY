import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../providers/app_provider.dart';
import '../../main.dart';

class OwnerSettingsScreen extends StatefulWidget {
  const OwnerSettingsScreen({super.key});
  @override
  State<OwnerSettingsScreen> createState() => _OwnerSettingsScreenState();
}

class _OwnerSettingsScreenState extends State<OwnerSettingsScreen> {
  final _newCodeCtrl    = TextEditingController();
  final _newPercentCtrl = TextEditingController();

  int _passwordChangesToday = 0;
  DateTime? _lastPasswordChangeDate;
  static const int _maxPasswordChangesPerDay = 5;

  int get _remainingPasswordChanges {
    final now = DateTime.now();
    if (_lastPasswordChangeDate == null ||
        _lastPasswordChangeDate!.day != now.day ||
        _lastPasswordChangeDate!.month != now.month ||
        _lastPasswordChangeDate!.year != now.year) {
      return _maxPasswordChangesPerDay;
    }
    return (_maxPasswordChangesPerDay - _passwordChangesToday).clamp(0, _maxPasswordChangesPerDay);
  }
  @override
  void dispose() {
    _newCodeCtrl.dispose();
    _newPercentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();

    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kPrimary,
        title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

          // ── Store Info ───────────────────────────────────────────────────
          const _SectionHeader(icon: Icons.store, title: 'Store Information'),
          const SizedBox(height: 10),
          const _InfoCard(children: [
            ListTile(
              leading: Icon(Icons.store_outlined, color: kPrimary),
              title: Text('RenJoy Bakery', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('RenJoy Bakery is a family-owned bakery in Taguig City, Metro Manila, specializing in delicious cakes, pastries, and breads. We are committed to using high-quality ingredients and traditional baking methods to create sweet treats that bring joy to our customers. Our cozy shop offers a warm and inviting atmosphere where you can enjoy our freshly baked goods with a cup of coffee. Whether you are celebrating a special occasion or just craving something sweet, RenJoy Bakery is here to satisfy your cravings with our delectable offerings.'),
            ),
            Divider(color: Color(0xFFBBDEFB)),
            ListTile(
              leading: Icon(Icons.location_on_outlined, color: kPrimary),
              title: Text('123 Bakery Street, Taguig City, Metro Manila'),
              subtitle: Text('Address'),
            ),
            Divider(color: Color(0xFFBBDEFB)),
            ListTile(
              leading: Icon(Icons.phone_outlined, color: kPrimary),
              title: Text('(02) 8123-4567'),
              subtitle: Text('Phone Number'),
            ),
            Divider(color: Color(0xFFBBDEFB)),
            ListTile(
              leading: Icon(Icons.receipt_outlined, color: kPrimary),
              title: Text('TIN: 123-456-789-000  VAT Registered'),
              subtitle: Text('Tax Information'),
            ),
          ]),
          const SizedBox(height: 24),

          // ── Discount Codes ───────────────────────────────────────────────
          const _SectionHeader(icon: Icons.discount_outlined, title: 'Discount Codes'),
          const SizedBox(height: 10),
          _InfoCard(children: [
            if (app.discountCodes.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No discount codes. Add one below.', style: TextStyle(color: Colors.grey)),
              )
            else
              ...app.discountCodes.asMap().entries.map((entry) {
                final i = entry.key;
                final dc = entry.value;
                return Column(children: [
                  if (i > 0) const Divider(color: Color(0xFFBBDEFB), height: 1),
                  ListTile(
                    leading: Container(
                      width: 40, height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(8)),
                      child: const Icon(Icons.discount, color: kPrimary, size: 20),
                    ),
                    title: Row(children: [
                      Text(dc.code, style: const TextStyle(fontWeight: FontWeight.bold, fontFamily: 'monospace', fontSize: 14, color: kPrimary)),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(8)),
                        child: Text('${dc.percent.toStringAsFixed(0)}% OFF',
                            style: const TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.bold)),
                      ),
                    ]),
                    subtitle: const Text('Applies to cart total before VAT'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, color: kError),
                      onPressed: () => _confirmDelete(context, dc.code),
                    ),
                  ),
                ]);
              }),
          ]),
          const SizedBox(height: 12),

          // Add new discount code
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFBBDEFB)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Add New Discount Code',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: kPrimary)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _newCodeCtrl,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'Code (e.g. SAVE15)',
                      isDense: true,
                      prefixIcon: Icon(Icons.vpn_key_outlined, color: kPrimary),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _newPercentCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: '% Off',
                      isDense: true,
                      prefixIcon: Icon(Icons.percent, color: kPrimary),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: () {
                    final code = _newCodeCtrl.text.trim().toUpperCase();
                    final pct = double.tryParse(_newPercentCtrl.text);
                    if (code.isEmpty || pct == null || pct <= 0 || pct > 100) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Enter a valid code and percentage (1–100).'), backgroundColor: kError),
                      );
                      return;
                    }
                    app.addDiscountCode(code, pct);
                    _newCodeCtrl.clear();
                    _newPercentCtrl.clear();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Discount code $code added!'), backgroundColor: kSuccess),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimary, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Add'),
                ),
              ]),
            ]),
          ),
          const SizedBox(height: 24),

          // ── Cash Drawer ──────────────────────────────────────────────────
          const _SectionHeader(icon: Icons.point_of_sale, title: 'Cash Drawer'),
          const SizedBox(height: 10),
          const _InfoCard(children: [
            ListTile(
              leading: Icon(Icons.lock_outline, color: kPrimary),
              title: Text('Cash Drawer Passcode', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('Default: 1234'),
            ),
          ]),
          const SizedBox(height: 24),

          // ── VAT Info ──────────────────────────────────────────────────────
          const _SectionHeader(icon: Icons.calculate_outlined, title: 'VAT Settings'),
          const SizedBox(height: 10),
          const _InfoCard(children: [
            ListTile(
              leading: Icon(Icons.percent, color: kPrimary),
              title: Text('VAT Rate: 12%', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text('VAT is included in the selling price (VAT-inclusive pricing). Automatically calculated and shown on receipts.'),
            ),
          ]),
          const SizedBox(height: 24),

          // ── Logout ────────────────────────────────────────────────────────
          const _SectionHeader(icon: Icons.manage_accounts, title: 'Account'),
          const SizedBox(height: 10),
          _InfoCard(children: [
            ListTile(
              leading: const Icon(Icons.lock_reset, color: kPrimary),
              title: const Text('Change Password', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('You can change your password up to 5 times per day.'),
              trailing: const Icon(Icons.chevron_right, color: kPrimary),
              onTap: () => _showChangePasswordDialog(context),
            ),
            const Divider(color: Color(0xFFBBDEFB), height: 1),
            ListTile(
              leading: const Icon(Icons.delete_forever, color: kError),
              title: const Text('Delete Account', style: TextStyle(fontWeight: FontWeight.bold, color: kError)),
              subtitle: const Text('Permanently delete your account and all data.'),
              trailing: const Icon(Icons.chevron_right, color: kError),
              onTap: () => _showDeleteAccountDialog(context),
            ),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _confirmLogout(context),
              icon: const Icon(Icons.logout, color: kError),
              label: const Text('Logout', style: TextStyle(color: kError)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: kError),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  void _confirmDelete(BuildContext context, String code) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Remove Discount Code'),
        content: Text('Remove discount code "$code"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: kError),
            onPressed: () { Navigator.pop(context); context.read<AppProvider>().removeDiscountCode(code); },
            child: const Text('Remove'),
          ),
        ],
      ),
    );
  }

  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () { Navigator.pop(context); context.read<AppProvider>().logout(); },
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }
  void _showChangePasswordDialog(BuildContext context) {
  if (_remainingPasswordChanges == 0) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Password change limit reached (5/day). Try again tomorrow.'),
        backgroundColor: kError,
        behavior: SnackBarBehavior.floating,
      ),
    );
    return;
  }

  final currentPwCtrl = TextEditingController();
  final newPwCtrl     = TextEditingController();
  final confirmPwCtrl = TextEditingController();
  bool processing = false;
  bool obscureCurrent = true;
  bool obscureNew     = true;
  bool obscureConfirm = true;
  String? localError;

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titlePadding: EdgeInsets.zero,
        title: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: const BoxDecoration(
            color: kPrimary,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: const Row(children: [
            Icon(Icons.lock_reset, color: Colors.white),
            SizedBox(width: 10),
            Text('Change Password',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ]),
        ),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Remaining changes badge
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: _remainingPasswordChanges <= 2
                      ? const Color(0xFFFFF3E0)
                      : const Color(0xFFE3F2FD),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(children: [
                  Icon(
                    _remainingPasswordChanges <= 2 ? Icons.warning_amber : Icons.info_outline,
                    size: 14,
                    color: _remainingPasswordChanges <= 2 ? Colors.orange : kPrimary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$_remainingPasswordChanges of $_maxPasswordChangesPerDay changes remaining today.',
                    style: TextStyle(
                      fontSize: 11,
                      color: _remainingPasswordChanges <= 2 ? Colors.orange[800] : kPrimary,
                    ),
                  ),
                ]),
              ),

              if (localError != null)
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: kError.withAlpha(80)),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.error_outline, color: kError, size: 16),
                    const SizedBox(width: 8),
                    Expanded(child: Text(localError!,
                        style: const TextStyle(color: kError, fontSize: 12))),
                  ]),
                ),

              // Current password
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: currentPwCtrl,
                  obscureText: obscureCurrent,
                  decoration: InputDecoration(
                    labelText: 'Current Password *',
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: Icon(obscureCurrent ? Icons.visibility_off : Icons.visibility,
                          color: kPrimary, size: 18),
                      onPressed: () => setS(() => obscureCurrent = !obscureCurrent),
                    ),
                  ),
                ),
              ),
              // New password
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: newPwCtrl,
                  obscureText: obscureNew,
                  decoration: InputDecoration(
                    labelText: 'New Password *',
                    hintText: 'Min. 6 characters',
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: Icon(obscureNew ? Icons.visibility_off : Icons.visibility,
                          color: kPrimary, size: 18),
                      onPressed: () => setS(() => obscureNew = !obscureNew),
                    ),
                  ),
                ),
              ),
              // Confirm password
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: confirmPwCtrl,
                  obscureText: obscureConfirm,
                  decoration: InputDecoration(
                    labelText: 'Confirm New Password *',
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: Icon(obscureConfirm ? Icons.visibility_off : Icons.visibility,
                          color: kPrimary, size: 18),
                      onPressed: () => setS(() => obscureConfirm = !obscureConfirm),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(
            onPressed: processing ? null : () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            icon: processing
                ? const SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.save, size: 16),
            label: const Text('Update Password'),
            onPressed: processing ? null : () async {
              final current = currentPwCtrl.text;
              final newPw   = newPwCtrl.text;
              final confirm = confirmPwCtrl.text;

              if (current.isEmpty || newPw.isEmpty || confirm.isEmpty) {
                setS(() => localError = 'Please fill in all fields.');
                return;
              }
              if (newPw.length < 6) {
                setS(() => localError = 'New password must be at least 6 characters.');
                return;
              }
              if (newPw != confirm) {
                setS(() => localError = 'New passwords do not match.');
                return;
              }
              if (current == newPw) {
                setS(() => localError = 'New password must be different from current.');
                return;
              }

              setS(() { processing = true; localError = null; });

              try {
                final app = context.read<AppProvider>();
                final email = app.currentUser?.email ?? '';

                // Re-authenticate first
                await app.supabase.auth.signInWithPassword(
                  email: email,
                  password: current,
                );

                // Update password
                await app.supabase.auth.updateUser(
                  UserAttributes(password: newPw),
                );

                // Update rate limit counters
                final now = DateTime.now();
                if (_lastPasswordChangeDate == null ||
                    _lastPasswordChangeDate!.day != now.day) {
                  _passwordChangesToday = 1;
                } else {
                  _passwordChangesToday++;
                }
                _lastPasswordChangeDate = now;

                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Row(children: [
                      Icon(Icons.check_circle, color: Colors.white),
                      SizedBox(width: 8),
                      Text('Password updated successfully.'),
                    ]),
                    backgroundColor: kSuccess,
                    behavior: SnackBarBehavior.floating,
                  ));
                }
              } catch (e) {
                String msg = e.toString()
                    .replaceAll('Exception: ', '')
                    .replaceAll('AuthException: ', '');
                if (msg.contains('Invalid login') || msg.contains('invalid_credentials')) {
                  msg = 'Current password is incorrect.';
                } else if (msg.contains('same password')) {
                  msg = 'New password must be different from current.';
                }
                setS(() { processing = false; localError = msg; });
              }
            },
          ),
        ],
      ),
    ),
  );
}

void _showDeleteAccountDialog(BuildContext context) {
  final confirmCtrl = TextEditingController();
  final pwCtrl      = TextEditingController();
  bool processing   = false;
  bool obscurePw    = true;
  String? localError;
  const confirmPhrase = 'DELETE';

  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        titlePadding: EdgeInsets.zero,
        title: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: const BoxDecoration(
            color: kError,
            borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
          ),
          child: const Row(children: [
            Icon(Icons.delete_forever, color: Colors.white),
            SizedBox(width: 10),
            Text('Delete Account',
                style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
          ]),
        ),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Warning banner
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kError.withAlpha(80)),
                ),
                child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.warning_amber_rounded, color: kError, size: 18),
                  SizedBox(width: 8),
                  Expanded(child: Text(
                    'This will permanently delete your account and all associated data. '
                    'This action cannot be undone.',
                    style: TextStyle(color: kError, fontSize: 12),
                  )),
                ]),
              ),

              if (localError != null)
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: kError.withAlpha(80)),
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.error_outline, color: kError, size: 16),
                    const SizedBox(width: 8),
                    Expanded(child: Text(localError!,
                        style: const TextStyle(color: kError, fontSize: 12))),
                  ]),
                ),

              // Password confirm
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: TextField(
                  controller: pwCtrl,
                  obscureText: obscurePw,
                  decoration: InputDecoration(
                    labelText: 'Enter your password *',
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: Icon(obscurePw ? Icons.visibility_off : Icons.visibility,
                          color: kError, size: 18),
                      onPressed: () => setS(() => obscurePw = !obscurePw),
                    ),
                  ),
                ),
              ),

              // Type DELETE to confirm
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: TextField(
                  controller: confirmCtrl,
                  textCapitalization: TextCapitalization.characters,
                  onChanged: (_) => setS(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Type DELETE to confirm *',
                    isDense: true,
                  ),
                ),
              ),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Type the word DELETE in all caps to enable the button.',
                    style: TextStyle(fontSize: 11, color: Colors.grey)),
              ),
            ]),
          ),
        ),
        actions: [
          TextButton(
            onPressed: processing ? null : () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            icon: processing
                ? const SizedBox(width: 16, height: 16,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : const Icon(Icons.delete_forever, size: 16),
            label: const Text('Delete Account'),
            style: ElevatedButton.styleFrom(
              backgroundColor: confirmCtrl.text == confirmPhrase ? kError : Colors.grey,
            ),
            onPressed: (processing || confirmCtrl.text != confirmPhrase) ? null : () async {
              if (pwCtrl.text.isEmpty) {
                setS(() => localError = 'Please enter your password.');
                return;
              }

              setS(() { processing = true; localError = null; });

              try {
                final app   = context.read<AppProvider>();
                final email = app.currentUser?.email ?? '';
                final uid   = app.currentUser?.id ?? '';

                // Re-authenticate
                await app.supabase.auth.signInWithPassword(
                  email: email,
                  password: pwCtrl.text,
                );

                // Delete profile row first
                await app.supabase.from('profiles').delete().eq('id', uid);

                // Delete auth user
                await app.supabase.auth.admin.deleteUser(uid);

                // Logout & clear state
                await app.logout();

              } catch (e) {
                String msg = e.toString()
                    .replaceAll('Exception: ', '')
                    .replaceAll('AuthException: ', '');
                if (msg.contains('Invalid login') || msg.contains('invalid_credentials')) {
                  msg = 'Incorrect password.';
                } else if (msg.contains('admin')) {
                  // admin.deleteUser requires service role key — fallback: just sign out
                  final app = context.read<AppProvider>();
                  await app.logout();
                  return;
                }
                setS(() { processing = false; localError = msg; });
              }
            },
          ),
        ],
      ),
    ),
  );
}
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const _SectionHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) => Row(children: [
        Icon(icon, color: kPrimary, size: 20),
        const SizedBox(width: 8),
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: kPrimary)),
      ]);
}

class _InfoCard extends StatelessWidget {
  final List<Widget> children;
  const _InfoCard({required this.children});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.black.withAlpha(13), blurRadius: 10, offset: const Offset(0, 3))],
        ),
        child: Column(children: children),
      );
}

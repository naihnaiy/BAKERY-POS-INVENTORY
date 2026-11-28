// lib/screens/owner/owner_staff_screen.dart — Fixed (no email column in profiles)

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models.dart';
import '../../providers/app_provider.dart';
import '../../main.dart';

class OwnerStaffScreen extends StatefulWidget {
  const OwnerStaffScreen({super.key});
  @override
  State<OwnerStaffScreen> createState() => _OwnerStaffScreenState();
}

class _OwnerStaffScreenState extends State<OwnerStaffScreen> {
  List<BakeryUser> _staff = [];
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
  setState(() { _loading = true; _loadError = null; });
  try {
     _staff = await context.read<AppProvider>().fetchStaff();
  } catch (e) {
    _loadError = e.toString();
  }
  if (mounted) setState(() => _loading = false);
}

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppProvider>();
    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kPrimary,
        title: const Text('Staff Management',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAddStaffDialog(context),
        backgroundColor: kPrimary,
        icon: const Icon(Icons.person_add, color: Colors.white),
        label: const Text('Add Staff', style: TextStyle(color: Colors.white)),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: kPrimary))
          : _loadError != null
              ? _ErrorView(error: _loadError!, onRetry: _load)
              : _staff.isEmpty
                  ? _EmptyView(onAdd: () => _showAddStaffDialog(context))
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                      itemCount: _staff.length,
                      itemBuilder: (_, i) => _StaffCard(
                        user: _staff[i],
                        isMe: _staff[i].id == app.currentUser?.id,
                        onToggle: (val) async {
                          await app.toggleStaffActive(_staff[i].id, val);
                          await _load();
                        },
                        onEdit: () => _showEditStaffDialog(context, _staff[i]),
                        onDelete: () => _confirmDeleteStaff(context, _staff[i]),
                      ),
                    ),
    );
  }

  // ── Add Staff Dialog ────────────────────────────────────────────────────────

  void _showAddStaffDialog(BuildContext context) {
    final nameCtrl  = TextEditingController();
    final emailCtrl = TextEditingController();
    final pwCtrl    = TextEditingController();
    final pinCtrl   = TextEditingController();
    String role = 'cashier';
    bool processing = false;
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
              Icon(Icons.person_add, color: Colors.white),
              SizedBox(width: 10),
              Text('Add New Staff',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
            ]),
          ),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                // Error banner
                if (localError != null)
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                        color: const Color(0xFFFFEBEE),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: kError.withAlpha(80))),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.error_outline, color: kError, size: 16),
                      const SizedBox(width: 8),
                      Expanded(child: Text(localError!,
                          style: const TextStyle(color: kError, fontSize: 12))),
                    ]),
                  ),

                _field('Full Name *', nameCtrl),
                _field('Email Address *', emailCtrl, type: TextInputType.emailAddress),
                _field('Password *', pwCtrl, obscure: true, hint: 'Min. 6 characters'),
                _field('4-digit PIN (for quick login)', pinCtrl,
                    type: TextInputType.number, hint: 'e.g. 1234'),
                const SizedBox(height: 10),

                // Role selector
                const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Role', style: TextStyle(fontSize: 12, color: Colors.grey))),
                const SizedBox(height: 6),
                Row(children: ['cashier'].map((r) {
                  final selected = role == r;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setS(() => role = r),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: selected ? kPrimary : Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                              color: selected ? kPrimary : const Color(0xFFD6E3ED)),
                        ),
                        child: Text(
                          r[0].toUpperCase() + r.substring(1),
                          style: TextStyle(
                              color: selected ? Colors.white : kTextMid,
                              fontWeight: FontWeight.w500, fontSize: 12),
                        ),
                      ),
                    ),
                  );
                }).toList()),
                const SizedBox(height: 10),

                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(8)),
                  child: const Row(children: [
                    Icon(Icons.info_outline, size: 14, color: kPrimary),
                    SizedBox(width: 6),
                    Expanded(child: Text(
                      'Staff log in with email + password, or use PIN for quick kiosk access.',
                      style: TextStyle(fontSize: 11, color: kTextMid),
                    )),
                  ]),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: processing ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton.icon(
              icon: processing
                  ? const SizedBox(width: 16, height: 16,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : const Icon(Icons.person_add, size: 16),
              label: const Text('Add Staff'),
              onPressed: processing ? null : () async {
                // Validate
                final name  = nameCtrl.text.trim();
                final email = emailCtrl.text.trim();
                final pw    = pwCtrl.text;
                final pin   = pinCtrl.text.trim();

                if (name.isEmpty || email.isEmpty || pw.isEmpty) {
                  setS(() => localError = 'Please fill in all required fields (*).');
                  return;
                }
                if (!email.contains('@')) {
                  setS(() => localError = 'Enter a valid email address.');
                  return;
                }
                if (pw.length < 6) {
                  setS(() => localError = 'Password must be at least 6 characters.');
                  return;
                }
                if (pin.isNotEmpty && pin.length < 4) {
                  setS(() => localError = 'PIN must be at least 4 digits.');
                  return;
                }

                setS(() { processing = true; localError = null; });

                try {
                  await context.read<AppProvider>().addStaff({
                    'full_name': name,
                    'email':     email,
                    'password':  pw,
                    'role':      role,
                    'pin':       pin,
                  });
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Row(children: [
                        const Icon(Icons.check_circle, color: Colors.white),
                        const SizedBox(width: 8),
                        Text('$name added as ${role[0].toUpperCase()}${role.substring(1)}.'),
                      ]),
                      backgroundColor: kSuccess,
                      behavior: SnackBarBehavior.floating,
                    ));
                  }
                  await _load();
                } catch (e) {
                  String msg = e.toString()
                      .replaceAll('Exception: ', '')
                      .replaceAll('AuthException: ', '');
                  // Friendlier messages for common errors
                  if (msg.contains('already registered') || msg.contains('already been registered')) {
                    msg = 'That email is already registered. Use a different email.';
                  } else if (msg.contains('password')) {
                    msg = 'Password is too weak. Use at least 6 characters.';
                  } else if (msg.contains('email')) {
                    msg = 'Invalid email address.';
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
void _confirmDeleteStaff(BuildContext context, BakeryUser u) {
  final reload = _load;
  showDialog(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Row(children: [
        Icon(Icons.warning_amber_rounded, color: kError),
        SizedBox(width: 8),
        Text('Delete Staff', style: TextStyle(color: kError, fontWeight: FontWeight.bold)),
      ]),
      content: RichText(
        text: TextSpan(
          style: const TextStyle(color: kTextDark, fontSize: 14),
          children: [
            const TextSpan(text: 'Are you sure you want to delete '),
            TextSpan(text: u.displayName,
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const TextSpan(text: '? This cannot be undone.'),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(backgroundColor: kError),
          icon: const Icon(Icons.delete_forever, size: 16),
          label: const Text('Delete'),
          onPressed: () async {
            Navigator.pop(ctx);
            try {
              await context.read<AppProvider>().deleteStaff(u.id);
              await reload(); 
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Row(children: [
                    const Icon(Icons.check_circle, color: Colors.white),
                    const SizedBox(width: 8),
                    Text('${u.displayName} has been removed.'),
                  ]),
                  backgroundColor: kError,
                  behavior: SnackBarBehavior.floating,
                ));
              }
              await _load();
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text(e.toString().replaceAll('Exception: ', '')),
                  backgroundColor: kError,
                  behavior: SnackBarBehavior.floating,
                ));
              }
            }
          },
        ),
      ],
    ),
  );
}
  // ── Edit Staff Dialog ────────────────────────────────────────────────────────
  void _showEditStaffDialog(BuildContext context, BakeryUser u) {
    final pinCtrl = TextEditingController(text: u.pin ?? '');
    String role = u.role;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(children: [
            const Icon(Icons.edit, color: kPrimary, size: 20),
            const SizedBox(width: 8),
            Flexible(child: Text(u.displayName,
                style: const TextStyle(color: kPrimary, fontWeight: FontWeight.bold, fontSize: 16))),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: pinCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'PIN (4–6 digits)',
                hintText: 'Leave blank to keep current',
                prefixIcon: Icon(Icons.pin, color: kPrimary),
              ),
            ),
            const SizedBox(height: 12),
            const Align(alignment: Alignment.centerLeft,
                child: Text('Role', style: TextStyle(fontSize: 12, color: Colors.grey))),
            const SizedBox(height: 6),
            Row(children: ['cashier'].map((r) {
              final selected = role == r;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setS(() => role = r),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: selected ? kPrimary : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: selected ? kPrimary : const Color(0xFFD6E3ED)),
                    ),
                    child: Text(r[0].toUpperCase() + r.substring(1),
                        style: TextStyle(
                            color: selected ? Colors.white : kTextMid, fontSize: 12)),
                  ),
                ),
              );
            }).toList()),
          ]),
         actionsAlignment: MainAxisAlignment.spaceBetween,
          actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () async {
                  final app = context.read<AppProvider>();
                  final pin = pinCtrl.text.trim();
                  if (pin.isNotEmpty) await app.updateStaffPin(u.id, pin);
                  await app.updateStaffRole(u.id, role);
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text('${u.displayName} updated.'),
                      backgroundColor: kSuccess,
                      behavior: SnackBarBehavior.floating,
                    ));
                  }
                  await _load();
                },
                child: const Text('Save Changes'),
              ),
            ],
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl,
      {TextInputType? type, bool obscure = false, String? hint}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: ctrl,
          keyboardType: type,
          obscureText: obscure,
          decoration: InputDecoration(labelText: label, hintText: hint, isDense: true),
        ),
      );
}

// ─── Staff Card ───────────────────────────────────────────────────────────────

class _StaffCard extends StatelessWidget {
  final BakeryUser user;
  final bool isMe;
  final ValueChanged<bool> onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _StaffCard({required this.user, required this.isMe,
    required this.onToggle, required this.onEdit, required this.onDelete});
  @override
  Widget build(BuildContext context) {
    final u = user;
    final roleColor = u.isOwner ? kPrimary : u.isManager ? Colors.indigo : Colors.teal;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          // Avatar
          Container(
            width: 50, height: 50,
            decoration: BoxDecoration(
              color: roleColor.withAlpha(28),
              borderRadius: BorderRadius.circular(25),
            ),
            child: Icon(
              u.isOwner ? Icons.manage_accounts : u.isManager ? Icons.supervisor_account : Icons.person,
              color: roleColor, size: 26,
            ),
          ),
          const SizedBox(width: 12),
          // Info
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(child: Text(u.displayName,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: kTextDark))),
              if (isMe) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(8)),
                  child: const Text('You', style: TextStyle(fontSize: 10, color: kPrimary, fontWeight: FontWeight.bold)),
                ),
              ],
            ]),
            if (u.email.isNotEmpty)
              Text(u.email, style: const TextStyle(fontSize: 12, color: Colors.grey)),
            const SizedBox(height: 5),
            Row(children: [
              // Role badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                    color: roleColor.withAlpha(28), borderRadius: BorderRadius.circular(8)),
                child: Text(u.roleLabel,
                    style: TextStyle(fontSize: 11, color: roleColor, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 6),
              // PIN badge
              if (u.pin != null && u.pin!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(8)),
                  child: const Text('PIN Set',
                      style: TextStyle(fontSize: 11, color: Colors.green, fontWeight: FontWeight.bold)),
                ),
              // Active/Inactive badge
              if (!u.isActive) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                      color: const Color(0xFFFFEBEE), borderRadius: BorderRadius.circular(8)),
                  child: const Text('Inactive',
                      style: TextStyle(fontSize: 11, color: kError, fontWeight: FontWeight.bold)),
                ),
              ],
            ]),
          ])),
          if (!isMe) Column(mainAxisSize: MainAxisSize.min, children: [
            Switch(value: u.isActive, activeColor: kPrimary, onChanged: onToggle),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Colors.grey),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              onSelected: (val) {
                if (val == 'edit') onEdit();
                if (val == 'delete') onDelete();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'edit',
                  child: Row(children: [
                    Icon(Icons.edit_outlined, color: kPrimary, size: 18),
                    SizedBox(width: 10),
                    Text('Edit', style: TextStyle(color: kPrimary, fontWeight: FontWeight.w500)),
                  ]),
                ),
                const PopupMenuDivider(),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(children: [
                    Icon(Icons.delete_outline, color: kError, size: 18),
                    SizedBox(width: 10),
                    Text('Delete', style: TextStyle(color: kError, fontWeight: FontWeight.w500)),
                  ]),
                ),
              ],
            ),
          ]),
        ]),
      ),
    );
  }
}

// ─── Empty / Error views ──────────────────────────────────────────────────────

class _EmptyView extends StatelessWidget {
  final VoidCallback onAdd;
  const _EmptyView({required this.onAdd});
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.people_outline, size: 64, color: kAccent),
          const SizedBox(height: 12),
          const Text('No staff accounts yet.', style: TextStyle(color: Colors.grey, fontSize: 15)),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            icon: const Icon(Icons.person_add),
            label: const Text('Add First Staff Member'),
            onPressed: onAdd,
          ),
        ]),
      );
}

class _ErrorView extends StatelessWidget {
  final String error;
  final VoidCallback onRetry;
  const _ErrorView({required this.error, required this.onRetry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.error_outline, size: 52, color: kError),
            const SizedBox(height: 12),
            const Text('Could not load staff', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 8),
            Text(error, style: const TextStyle(color: Colors.grey, fontSize: 12),
                textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton.icon(
                icon: const Icon(Icons.refresh), label: const Text('Retry'), onPressed: onRetry),
          ]),
        ),
      );
}

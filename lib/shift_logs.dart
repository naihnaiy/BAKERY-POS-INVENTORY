import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'shift_log_detail.dart';

const Color kShiftPrimary  = Color(0xFF355872);
const Color kShiftSurface  = Color(0xFFF5F5F5);
const Color kShiftText     = Color(0xFF1A2D3D);
const Color kShiftSubtext  = Color(0xFF8A96A3);
const Color kShiftGreen    = Color(0xFF1B7E4B);
const Color kShiftGreenBg  = Color(0xFFE6F4ED);
const Color kShiftOrange   = Color(0xFFCC5500);
const Color kShiftOrangeBg = Color(0xFFFFF0E6);
const Color kShiftBlue     = Color(0xFF1D6FA4);
const Color kShiftBlueBg   = Color(0xFFE8F2FA);
const Color kShiftPurple   = Color(0xFF6A1B9A);
const Color kShiftPurpleBg = Color(0xFFF3E5F5);

final _sb = Supabase.instance.client;

const Map<String, Color> _roleColor = {
  'cashier': kShiftBlue,
  'baker':   kShiftGreen,
  'helper':  kShiftPurple,
};
const Map<String, Color> _roleBg = {
  'cashier': kShiftBlueBg,
  'baker':   kShiftGreenBg,
  'helper':  kShiftPurpleBg,
};
const Map<String, IconData> _roleIcon = {
  'cashier': Icons.point_of_sale_rounded,
  'baker':   Icons.bakery_dining_rounded,
  'helper':  Icons.handyman_outlined,
};
const Map<String, String> _roleLabel = {
  'cashier': 'Cashier',
  'baker':   'Baker',
  'helper':  'Helper',
};

class ShiftLogsScreen extends StatefulWidget {
  const ShiftLogsScreen({super.key});
  @override State<ShiftLogsScreen> createState() => _ShiftLogsScreenState();
}

class _ShiftLogsScreenState extends State<ShiftLogsScreen> {
  List<Map<String, dynamic>> _staff        = [];
  Map<String, Map<String, dynamic>> _latest = {}; // staffId -> latest shift
  bool   _loading = true;
  String _search  = '';
  String _filter  = 'All'; // All, On Shift, Off Shift

  final _searchC = TextEditingController();

  @override
  void initState() { super.initState(); _fetchAll(); }

  @override
  void dispose() { _searchC.dispose(); super.dispose(); }


Future<void> _fetchAll() async {
  setState(() => _loading = true);
  try {
    final staffRows = List<Map<String, dynamic>>.from(
      await _sb.from('profiles')
          .select('id, full_name, role, is_active')
          .eq('owner_id', _sb.auth.currentUser!.id)
          .neq('role', 'owner')
          .order('full_name'),
    );

    // Guard: filter out any rows with null id
    final validStaff = staffRows
        .where((s) => s['id'] != null)
        .toList();

    final staffIds = validStaff
        .map((s) => s['id'] as String)
        .toList();

    Map<String, Map<String, dynamic>> latestMap = {};

    if (staffIds.isNotEmpty) {
      final shifts = List<Map<String, dynamic>>.from(
        await _sb.from('shift_logs')
            .select('id, staff_id, clocked_in_at, clocked_out_at')
            .eq('owner_id', _sb.auth.currentUser!.id)
            .inFilter('staff_id', staffIds)
            .order('clocked_in_at', ascending: false),
      );

      for (final shift in shifts) {
        final sid = shift['staff_id'] as String?;
        if (sid == null) continue;                // ← guard
        if (!latestMap.containsKey(sid)) {
          latestMap[sid] = shift;
        }
      }
    }

    setState(() {
      _staff   = validStaff;
      _latest  = latestMap;
      _loading = false;
    });
  } catch (e) {
    debugPrint('fetchAll error: $e');
    setState(() => _loading = false);
  }
}
// ── Fix _filtered getter ──────────────────────────────────────────────────
List<Map<String, dynamic>> get _filtered {
  return _staff.where((s) {
    final name = (s['full_name'] as String? ?? '').toLowerCase();
    if (_search.isNotEmpty && !name.contains(_search.toLowerCase())) {
      return false;
    }
    if (_filter == 'On Shift') {
      final latest = _latest[s['id'] as String? ?? ''];
      return latest != null && latest['clocked_out_at'] == null;
    }
    if (_filter == 'Off Shift') {
      final latest = _latest[s['id'] as String? ?? ''];
      return latest == null || latest['clocked_out_at'] != null;
    }
    return true;
  }).toList();
}

// ── Fix _onShiftCount ─────────────────────────────────────────────────────
int get _onShiftCount => _staff.where((s) {
  final latest = _latest[s['id'] as String? ?? ''];
  return latest != null && latest['clocked_out_at'] == null;
}).length;

// ── Fix _fmtLastSeen ──────────────────────────────────────────────────────
String _fmtLastSeen(Map<String, dynamic>? shift) {
  if (shift == null) return 'No shifts yet';
  final outT = shift['clocked_out_at'] as String?;
  final inT  = shift['clocked_in_at']  as String?;
  if (inT == null) return 'No shifts yet';

  if (outT == null) {
    final dt = DateTime.tryParse(inT)?.toLocal();
    if (dt == null) return 'No shifts yet';
    final h  = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final m  = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'PM' : 'AM';
    return 'Since $h:$m $ap';
  }

  final dt = DateTime.tryParse(outT)?.toLocal();
  if (dt == null) return 'No shifts yet';
  final now  = DateTime.now();
  final diff = now.difference(dt);
  if (diff.inMinutes < 60) return 'Left ${diff.inMinutes}m ago';
  if (diff.inHours   < 24) return 'Left ${diff.inHours}h ago';
  if (diff.inDays    == 1) return 'Left yesterday';
  return 'Left ${diff.inDays} days ago';
}

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: kShiftSurface,
    body: SafeArea(child: Column(children: [

      // ── Header ──────────────────────────────────────────────────────────
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

          // Title row
          Row(children: [
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: const Padding(padding: EdgeInsets.only(right: 10),
                child: Icon(Icons.arrow_back_ios_new_rounded,
                    size: 18, color: kShiftText))),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Shift Logs',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800,
                      color: kShiftText, fontFamily: 'Poppins',
                      letterSpacing: -0.5)),
              Text('Staff time in & out',
                  style: TextStyle(fontSize: 12, color: kShiftSubtext,
                      fontFamily: 'Poppins')),
            ])),
            // On shift badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                  color: kShiftGreenBg,
                  borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 7, height: 7,
                    decoration: const BoxDecoration(
                        color: kShiftGreen, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text('$_onShiftCount on shift',
                    style: const TextStyle(fontSize: 12,
                        fontWeight: FontWeight.w600, color: kShiftGreen,
                        fontFamily: 'Poppins')),
              ])),
          ]),
          const SizedBox(height: 14),

          // Search bar
          TextField(
            controller: _searchC,
            onChanged: (v) => setState(() => _search = v),
            style: const TextStyle(fontSize: 13, fontFamily: 'Poppins'),
            decoration: InputDecoration(
              hintText: 'Search staff...',
              hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400,
                  fontFamily: 'Poppins'),
              prefixIcon: Icon(Icons.search_rounded,
                  color: Colors.grey.shade400, size: 20),
              suffixIcon: _search.isNotEmpty
                  ? GestureDetector(
                      onTap: () {
                        _searchC.clear();
                        setState(() => _search = '');
                      },
                      child: Icon(Icons.close_rounded,
                          color: Colors.grey.shade400, size: 18))
                  : null,
              filled: true,
              fillColor: Colors.grey.shade50,
              contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16, vertical: 12),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade200)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                      color: kShiftPrimary, width: 1.5)),
            )),
          const SizedBox(height: 12),

          // Filter chips
          Row(children: ['All', 'On Shift', 'Off Shift'].map((f) {
            final selected = f == _filter;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => setState(() => _filter = f),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                      color: selected ? kShiftPrimary : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(20)),
                  child: Text(f,
                      style: TextStyle(fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: selected
                              ? Colors.white : Colors.grey.shade500,
                          fontFamily: 'Poppins')))));
          }).toList()),
        ])),

      // ── Staff List ───────────────────────────────────────────────────────
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator(
              color: kShiftPrimary))
          : _filtered.isEmpty
              ? _buildEmpty()
              : RefreshIndicator(
                  color: kShiftPrimary,
                  onRefresh: _fetchAll,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    itemCount: _filtered.length,
                    itemBuilder: (_, i) => _staffCard(_filtered[i])))),
    ])),
  );

Widget _staffCard(Map<String, dynamic> s) {
  final name     = s['full_name']  as String? ?? '—';
  final role     = s['role']       as String? ?? 'cashier';
  final isActive = s['is_active']  as bool?   ?? true;
  final sid      = s['id']         as String? ?? '';       // ← guard
  final latest   = _latest[sid];                           // ← safe lookup
  final onShift  = latest != null && latest['clocked_out_at'] == null;
  final roleC    = _roleColor[role]  ?? kShiftBlue;
  final roleBg   = _roleBg[role]     ?? kShiftBlueBg;
  final roleIc   = _roleIcon[role]   ?? Icons.person_outline;
  final roleLbl  = _roleLabel[role]  ?? role;

  return GestureDetector(
    onTap: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => ShiftLogsDetailScreen(
          staffId:   sid,
          staffName: name,
          staffRole: role,
        ))).then((_) => _fetchAll()),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: onShift
              ? Border.all(color: kShiftGreen.withOpacity(0.3))
              : null,
          boxShadow: [BoxShadow(color: Colors.grey.shade200,
              blurRadius: 6, offset: const Offset(0, 3))],
        ),
        child: Row(children: [

          // Avatar
          Stack(children: [
            Container(width: 52, height: 52,
              decoration: BoxDecoration(
                  color: isActive ? roleBg : Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(14)),
              child: Center(child: Text(
                name.isNotEmpty ? name[0].toUpperCase() : '?',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800,
                    color: isActive ? roleC : Colors.grey.shade400,
                    fontFamily: 'Poppins')))),
            // Online dot
            if (onShift)
              Positioned(right: 2, top: 2,
                child: Container(width: 10, height: 10,
                  decoration: BoxDecoration(
                      color: kShiftGreen,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5)))),
          ]),
          const SizedBox(width: 14),

          // Info
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name,
                style: const TextStyle(fontSize: 15,
                    fontWeight: FontWeight.w700, color: kShiftText,
                    fontFamily: 'Poppins')),
            const SizedBox(height: 5),
            Row(children: [
              // Role chip
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: isActive ? roleBg : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(20)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(roleIc, size: 11,
                      color: isActive ? roleC : Colors.grey.shade400),
                  const SizedBox(width: 4),
                  Text(roleLbl,
                      style: TextStyle(fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: isActive ? roleC : Colors.grey.shade400,
                          fontFamily: 'Poppins')),
                ])),
              const SizedBox(width: 6),
              // Status chip
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                    color: onShift ? kShiftGreenBg : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(20)),
                child: Text(onShift ? 'On Shift' : 'Off Shift',
                    style: TextStyle(fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: onShift
                            ? kShiftGreen : Colors.grey.shade400,
                        fontFamily: 'Poppins'))),
            ]),
            const SizedBox(height: 6),
            // Last seen
            Row(children: [
              Icon(onShift
                  ? Icons.login_rounded : Icons.access_time_rounded,
                  size: 12, color: kShiftSubtext),
              const SizedBox(width: 4),
              Text(_fmtLastSeen(latest),
                  style: TextStyle(fontSize: 11, color: kShiftSubtext,
                      fontFamily: 'Poppins')),
            ]),
          ])),

          // Arrow
          Icon(Icons.arrow_forward_ios_rounded,
              size: 14, color: Colors.grey.shade300),
        ]),
      ),
    );
  }

  Widget _buildEmpty() => Center(child: Column(
      mainAxisSize: MainAxisSize.min, children: [
    Container(width: 64, height: 64,
        decoration: const BoxDecoration(
            color: kShiftBlueBg, shape: BoxShape.circle),
        child: const Icon(Icons.people_outline_rounded,
            size: 28, color: kShiftBlue)),
    const SizedBox(height: 14),
    const Text('No staff found',
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
            color: kShiftText, fontFamily: 'Poppins')),
    const SizedBox(height: 4),
    Text('Try a different search or filter',
        style: TextStyle(fontSize: 12, color: kShiftSubtext,
            fontFamily: 'Poppins')),
  ]));
}
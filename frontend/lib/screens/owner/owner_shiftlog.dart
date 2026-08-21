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
const Color kShiftBorder   = Color(0xFFE8EDF2);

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

TextStyle _ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color);

class OwnerShiftLogsScreen extends StatefulWidget {
  const OwnerShiftLogsScreen({super.key});
  @override State<OwnerShiftLogsScreen> createState() => _OwnerShiftLogsScreenState();
}

class _OwnerShiftLogsScreenState extends State<OwnerShiftLogsScreen> {
  List<Map<String, dynamic>>        _staff  = [];
  Map<String, Map<String, dynamic>> _latest = {};
  bool   _loading = true;
  String _search  = '';
  String _filter  = 'All';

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

      final validStaff = staffRows.where((s) => s['id'] != null).toList();
      final staffIds   = validStaff.map((s) => s['id'] as String).toList();
      final latestMap  = <String, Map<String, dynamic>>{};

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
          if (sid == null) continue;
          if (!latestMap.containsKey(sid)) latestMap[sid] = shift;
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

  List<Map<String, dynamic>> get _filtered => _staff.where((s) {
    final name = (s['full_name'] as String? ?? '').toLowerCase();
    if (_search.isNotEmpty && !name.contains(_search.toLowerCase())) return false;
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

  int get _onShiftCount => _staff.where((s) {
    final latest = _latest[s['id'] as String? ?? ''];
    return latest != null && latest['clocked_out_at'] == null;
  }).length;

  int get _offShiftCount => _staff.length - _onShiftCount;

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
    final dt   = DateTime.tryParse(outT)?.toLocal();
    if (dt == null) return 'No shifts yet';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return 'Left ${diff.inMinutes}m ago';
    if (diff.inHours   < 24) return 'Left ${diff.inHours}h ago';
    if (diff.inDays    == 1) return 'Left yesterday';
    return 'Left ${diff.inDays} days ago';
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;

    return Scaffold(
      backgroundColor: kShiftSurface,
      appBar: AppBar(
        backgroundColor: kShiftPrimary,
        title: const Text('Shift Logs',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchAll,
          ),
        ],
      ),
      body: Column(children: [

        // ── Stat cards ───────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(children: [
            _statCard('Total Staff',  '${_staff.length}',  'registered',
                kShiftBlue,   kShiftBlueBg,   Icons.people_outline_rounded),
            const SizedBox(width: 8),
            _statCard('On Shift',     '$_onShiftCount',    'currently active',
                kShiftGreen,  kShiftGreenBg,  Icons.login_rounded),
            const SizedBox(width: 8),
            _statCard('Off Shift',    '$_offShiftCount',   'clocked out',
                kShiftSubtext, const Color(0xFFF0F2F5), Icons.logout_rounded),
          ]),
        ),

        // ── Search + filter ──────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Row(children: [
            Expanded(
              flex: 3,
              child: SizedBox(
                height: 40,
                child: TextField(
                  controller: _searchC,
                  style: _ts(13, color: kShiftText),
                  onChanged: (v) => setState(() => _search = v),
                  decoration: InputDecoration(
                    hintText: 'Search staff...',
                    hintStyle: _ts(13, color: kShiftSubtext),
                    prefixIcon: const Icon(Icons.search_rounded,
                        color: kShiftSubtext, size: 18),
                    suffixIcon: _search.isNotEmpty
                        ? GestureDetector(
                            onTap: () {
                              _searchC.clear();
                              setState(() => _search = '');
                            },
                            child: const Icon(Icons.close_rounded,
                                color: kShiftSubtext, size: 16))
                        : null,
                    filled: true, fillColor: Colors.white,
                    contentPadding: EdgeInsets.zero,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kShiftBorder)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kShiftBorder)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                            color: kShiftPrimary, width: 1.5)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ...['All', 'On Shift', 'Off Shift'].map((f) {
              final selected = f == _filter;
              return Padding(
                padding: const EdgeInsets.only(left: 6),
                child: GestureDetector(
                  onTap: () => setState(() => _filter = f),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: selected ? kShiftPrimary : Colors.white,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: selected ? kShiftPrimary : kShiftBorder),
                    ),
                    alignment: Alignment.center,
                    child: Text(f,
                        style: _ts(12,
                            w: FontWeight.w600,
                            color: selected ? Colors.white : kShiftSubtext)),
                  ),
                ),
              );
            }),
          ]),
        ),

        // ── Count badge ──────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                  color: kShiftBlueBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: kShiftBlue.withOpacity(0.2))),
              child: Text(
                '${filtered.length} staff member${filtered.length == 1 ? '' : 's'}',
                style: _ts(12, w: FontWeight.w600, color: kShiftPrimary),
              ),
            ),
            if (_onShiftCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                    color: kShiftGreenBg,
                    borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  Container(width: 6, height: 6,
                      decoration: const BoxDecoration(
                          color: kShiftGreen, shape: BoxShape.circle)),
                  const SizedBox(width: 5),
                  Text('$_onShiftCount on shift now',
                      style: _ts(11, w: FontWeight.w600, color: kShiftGreen)),
                ]),
              ),
            ],
          ]),
        ),

        // ── Staff grid ───────────────────────────────────────────────────
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kShiftPrimary))
              : filtered.isEmpty
                  ? _buildEmpty()
                  : RefreshIndicator(
                      color: kShiftPrimary,
                      onRefresh: _fetchAll,
                      child: GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 280,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 1.1,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (_, i) => _staffCard(filtered[i]),
                      ),
                    ),
        ),
      ]),
    );
  }

  Widget _statCard(String label, String value, String sub,
      Color fg, Color bg, IconData icon) =>
      Expanded(child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kShiftBorder)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: _ts(10, color: kShiftSubtext)),
          const SizedBox(height: 4),
          Text(value, style: _ts(22, w: FontWeight.w800, color: fg)),
          const SizedBox(height: 2),
          Text(sub, style: _ts(9, color: kShiftSubtext)),
        ]),
      ));

  Widget _staffCard(Map<String, dynamic> s) {
    final name     = s['full_name'] as String? ?? '—';
    final role     = s['role']      as String? ?? 'cashier';
    final isActive = s['is_active'] as bool?   ?? true;
    final sid      = s['id']        as String? ?? '';
    final latest   = _latest[sid];
    final onShift  = latest != null && latest['clocked_out_at'] == null;
    final roleC    = _roleColor[role]  ?? kShiftBlue;
    final roleBg   = _roleBg[role]     ?? kShiftBlueBg;
    final roleIc   = _roleIcon[role]   ?? Icons.person_outline;
    final roleLbl  = _roleLabel[role]  ?? role;

    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ShiftLogsDetailScreen(
            staffId:   sid,
            staffName: name,
            staffRole: role,
          ),
        ),
      ).then((_) => _fetchAll()),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: onShift ? kShiftGreen.withOpacity(0.35) : kShiftBorder,
            width: onShift ? 1.5 : 1,
          ),
          boxShadow: [
            BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 6,
                offset: const Offset(0, 2)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top accent bar
            Container(
              height: 4,
              decoration: BoxDecoration(
                color: onShift ? kShiftGreen : roleC.withOpacity(0.4),
                borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(13)),
              ),
            ),

            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Avatar + status
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Stack(children: [
                          Container(
                            width: 50, height: 50,
                            decoration: BoxDecoration(
                                color: isActive ? roleBg : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(14)),
                            child: Center(child: Text(
                              name.isNotEmpty ? name[0].toUpperCase() : '?',
                              style: TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.w800,
                                  color: isActive ? roleC : Colors.grey.shade400),
                            )),
                          ),
                          if (onShift)
                            Positioned(right: 2, top: 2,
                              child: Container(
                                width: 11, height: 11,
                                decoration: BoxDecoration(
                                    color: kShiftGreen,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color: Colors.white, width: 2)),
                              )),
                        ]),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                              color: onShift
                                  ? kShiftGreenBg : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(20)),
                          child: Text(
                            onShift ? 'On Shift' : 'Off Shift',
                            style: _ts(10,
                                w: FontWeight.w600,
                                color: onShift
                                    ? kShiftGreen : Colors.grey.shade400),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // Name
                    Text(name,
                        style: _ts(14, w: FontWeight.w700, color: kShiftText),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 4),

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
                            style: _ts(10,
                                w: FontWeight.w600,
                                color: isActive ? roleC : Colors.grey.shade400)),
                      ]),
                    ),
                    const SizedBox(height: 8),

                    // Last seen
                    Row(children: [
                      Icon(
                        onShift
                            ? Icons.login_rounded
                            : Icons.access_time_rounded,
                        size: 11, color: kShiftSubtext),
                      const SizedBox(width: 4),
                      Flexible(child: Text(
                        _fmtLastSeen(latest),
                        style: _ts(10, color: kShiftSubtext),
                        overflow: TextOverflow.ellipsis,
                      )),
                    ]),
                  ],
                ),
              ),
            ),

            // View shifts button
            Container(
              margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                color: kShiftPrimary.withOpacity(0.07),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.history_rounded, size: 13, color: kShiftPrimary),
                  const SizedBox(width: 5),
                  Text('View Shifts',
                      style: _ts(11, w: FontWeight.w600, color: kShiftPrimary)),
                ],
              ),
            ),
          ],
        ),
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
    Text('No staff found',
        style: _ts(15, w: FontWeight.w700, color: kShiftText)),
    const SizedBox(height: 4),
    Text('Try a different search or filter',
        style: _ts(12, color: kShiftSubtext)),
  ]));
}
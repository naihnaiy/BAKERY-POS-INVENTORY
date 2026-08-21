import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const Color kDetailPrimary  = Color(0xFF355872);
const Color kDetailText     = Color(0xFF1A2D3D);
const Color kDetailSubtext  = Color(0xFF8A96A3);
const Color kDetailGreen    = Color(0xFF1B7E4B);
const Color kDetailGreenBg  = Color(0xFFE6F4ED);
const Color kDetailOrange   = Color(0xFFCC5500);
const Color kDetailOrangeBg = Color(0xFFFFF0E6);
const Color kDetailBlue     = Color(0xFF1D6FA4);
const Color kDetailBlueBg   = Color(0xFFE8F2FA);
const Color kDetailPurple   = Color(0xFF6A1B9A);
const Color kDetailPurpleBg = Color(0xFFF3E5F5);

const Map<String, Color> _roleColor = {
  'cashier': kDetailBlue,
  'baker':   kDetailGreen,
  'helper':  kDetailPurple,
};
const Map<String, Color> _roleBg = {
  'cashier': kDetailBlueBg,
  'baker':   kDetailGreenBg,
  'helper':  kDetailPurpleBg,
};
const Map<String, String> _roleLabel = {
  'cashier': 'Cashier',
  'baker':   'Baker',
  'helper':  'Helper',
};

final _sb = Supabase.instance.client;

class ShiftLogsDetailScreen extends StatefulWidget {
  final String staffId;
  final String staffName;
  final String staffRole;

  const ShiftLogsDetailScreen({
    super.key,
    required this.staffId,
    required this.staffName,
    required this.staffRole,
  });

  @override State<ShiftLogsDetailScreen> createState() =>
      _ShiftLogsDetailScreenState();
}

class _ShiftLogsDetailScreenState extends State<ShiftLogsDetailScreen> {
  List<Map<String, dynamic>> _shifts = [];
  bool   _loading = true;
  String _filter  = 'Today';

  static const List<String> _filters =
      ['Today', 'This Week', 'This Month', 'All'];

  @override
  void initState() { super.initState(); _fetchShifts(); }

  Future<void> _fetchShifts() async {
    setState(() => _loading = true);
    try {
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('shift_logs')
            .select('id, clocked_in_at, clocked_out_at, notes')
            .eq('staff_id', widget.staffId)
            .eq('owner_id', _sb.auth.currentUser!.id)
            .order('clocked_in_at', ascending: false),
      );

      final now   = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final filtered = rows.where((r) {
      final inTStr = r['clocked_in_at'] as String?;
      if (inTStr == null) return false;                        // ← guard
      final dt = DateTime.tryParse(inTStr)?.toLocal();
      if (dt == null) return false;                            // ← guard
      final now   = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      switch (_filter) {
        case 'Today':
          return dt.isAfter(today);
        case 'This Week':
          final weekStart = today.subtract(Duration(days: today.weekday - 1));
          return dt.isAfter(weekStart);
        case 'This Month':
          return dt.year == now.year && dt.month == now.month;
        default:
          return true;
      }
    }).toList();

      setState(() { _shifts = filtered; _loading = false; });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  String _fmtTime(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '—';
    final h  = dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour);
    final m  = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'PM' : 'AM';
    return '$h:$m $ap';
  }

  String _fmtDate(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '—';
    const months = ['Jan','Feb','Mar','Apr','May','Jun',
                    'Jul','Aug','Sep','Oct','Nov','Dec'];
    const days   = ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'];
    return '${days[dt.weekday - 1]}, ${months[dt.month - 1]} ${dt.day}';
  }

  String _duration(String inIso, String? outIso) {
    if (outIso == null) return 'Active';
    final inDt  = DateTime.tryParse(inIso);
    final outDt = DateTime.tryParse(outIso);
    if (inDt == null || outDt == null) return '—';          // ← guard
    final diff = outDt.difference(inDt);
    final h = diff.inHours;
    final m = diff.inMinutes % 60;
    if (h == 0) return '${m}m';
    return '${h}h ${m}m';
  }
  int get _totalShifts => _shifts.length;

  String get _totalHours {
    int mins = 0;
    for (final s in _shifts) {
      final inT  = s['clocked_in_at']  as String?;
      final outT = s['clocked_out_at'] as String?;
      if (inT != null && outT != null) {
        mins += DateTime.parse(outT)
            .difference(DateTime.parse(inT)).inMinutes;
      }
    }
    final h = mins ~/ 60;
    final m = mins % 60;
    return '${h}h ${m}m';
  }

  bool get _isClockedIn =>
      _shifts.isNotEmpty && _shifts.first['clocked_out_at'] == null;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F5F5),
    body: SafeArea(child: Column(children: [

      // ── Header ─────────────────────────────────────────────────────────
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            children: [

          // Back + name
          Row(children: [
            GestureDetector(
              onTap: () => Navigator.pop(context),
              child: const Padding(padding: EdgeInsets.only(right: 10),
                child: Icon(Icons.arrow_back_ios_new_rounded,
                    size: 18, color: kDetailText))),

            // Avatar
            Container(width: 42, height: 42,
              decoration: BoxDecoration(
                  color: _roleBg[widget.staffRole] ?? kDetailBlueBg,
                  borderRadius: BorderRadius.circular(12)),
              child: Center(child: Text(
                widget.staffName.isNotEmpty
                    ? widget.staffName[0].toUpperCase() : '?',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800,
                    color: _roleColor[widget.staffRole] ?? kDetailBlue,
                    fontFamily: 'Poppins')))),
            const SizedBox(width: 12),

            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.staffName,
                  style: const TextStyle(fontSize: 17,
                      fontWeight: FontWeight.w800, color: kDetailText,
                      fontFamily: 'Poppins', letterSpacing: -0.3)),
              Row(children: [
                Text(_roleLabel[widget.staffRole] ?? widget.staffRole,
                    style: TextStyle(fontSize: 12, color: kDetailSubtext,
                        fontFamily: 'Poppins')),
                if (_isClockedIn) ...[
                  const SizedBox(width: 8),
                  Container(width: 6, height: 6,
                      decoration: const BoxDecoration(
                          color: kDetailGreen, shape: BoxShape.circle)),
                  const SizedBox(width: 4),
                  const Text('On shift',
                      style: TextStyle(fontSize: 12,
                          color: kDetailGreen,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'Poppins')),
                ],
              ]),
            ])),
          ]),
          const SizedBox(height: 16),

          // Stats row
          Row(children: [
            _statCard(Icons.calendar_today_outlined,
                '$_totalShifts', 'shifts',
                kDetailBlue, kDetailBlueBg),
            const SizedBox(width: 12),
            _statCard(Icons.timer_outlined,
                _totalHours, 'total',
                kDetailGreen, kDetailGreenBg),
            const SizedBox(width: 12),
            _statCard(Icons.today_outlined,
                _filter == 'All' ? 'All' : _filter,
                'period', kDetailPrimary,
                const Color(0xFFEAF1F8)),
          ]),
          const SizedBox(height: 14),

          // Filter chips
          SizedBox(
            height: 32,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: _filters.map((f) {
                final sel = f == _filter;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: GestureDetector(
                    onTap: () async {
                      setState(() => _filter = f);
                      await _fetchShifts();
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 6),
                      decoration: BoxDecoration(
                          color: sel
                              ? kDetailPrimary : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(20)),
                      child: Text(f,
                          style: TextStyle(fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: sel
                                  ? Colors.white : Colors.grey.shade500,
                              fontFamily: 'Poppins')))));
              }).toList())),
        ])),

      // ── Shifts ──────────────────────────────────────────────────────────
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator(
              color: kDetailPrimary))
          : _shifts.isEmpty
              ? _buildEmpty()
              : RefreshIndicator(
                  color: kDetailPrimary,
                  onRefresh: _fetchShifts,
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                    itemCount: _shifts.length,
                    itemBuilder: (_, i) => _shiftCard(_shifts[i])))),
    ])),
  );

  // ── Shift Card ──────────────────────────────────────────────────────────────
  Widget _shiftCard(Map<String, dynamic> s) {
    final inT    = s['clocked_in_at']  as String?;
    final outT   = s['clocked_out_at'] as String?;
    final active = outT == null;
    final dur    = inT != null ? _duration(inT, outT) : '—';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: active
            ? Border.all(color: kDetailGreen.withOpacity(0.35)) : null,
        boxShadow: [BoxShadow(color: Colors.grey.shade200,
            blurRadius: 6, offset: const Offset(0, 3))],
      ),
      child: Column(children: [

        // Top — date + duration
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
          child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
            Row(children: [
              Icon(Icons.calendar_today_outlined,
                  size: 13, color: kDetailSubtext),
              const SizedBox(width: 6),
              Text(inT != null ? _fmtDate(inT) : '—',
                  style: const TextStyle(fontSize: 13,
                      fontWeight: FontWeight.w700, color: kDetailText,
                      fontFamily: 'Poppins')),
            ]),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: active ? kDetailGreenBg : kDetailBlueBg,
                  borderRadius: BorderRadius.circular(20)),
              child: Text(dur,
                  style: TextStyle(fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: active ? kDetailGreen : kDetailBlue,
                      fontFamily: 'Poppins'))),
          ])),

        Divider(height: 1, color: Colors.grey.shade100),

        // Clock in / out
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(children: [
            Expanded(child: _timeBlock(
              icon: Icons.login_rounded,
              label: 'Clock In',
              time: inT != null ? _fmtTime(inT) : '—',
              color: kDetailGreen,
              bg: kDetailGreenBg,
            )),
            Container(width: 1, height: 40,
                color: Colors.grey.shade100),
            Expanded(child: _timeBlock(
              icon: active
                  ? Icons.hourglass_top_rounded
                  : Icons.logout_rounded,
              label: active ? 'Still Active' : 'Clock Out',
              time: active ? '—' : (outT != null ? _fmtTime(outT) : '—'),
              color: active ? kDetailOrange : Colors.grey.shade500,
              bg: active ? kDetailOrangeBg : Colors.grey.shade100,
            )),
          ])),

        // Notes
        if (s['notes'] != null &&
            (s['notes'] as String).isNotEmpty) ...[
          Divider(height: 1, color: Colors.grey.shade100),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Row(children: [
              Icon(Icons.notes_rounded, size: 14,
                  color: Colors.grey.shade400),
              const SizedBox(width: 8),
              Expanded(child: Text(s['notes'] as String,
                  style: TextStyle(fontSize: 12,
                      color: Colors.grey.shade500,
                      fontFamily: 'Poppins'))),
            ])),
        ],
      ]),
    );
  }

  Widget _timeBlock({
    required IconData icon,
    required String label,
    required String time,
    required Color color,
    required Color bg,
  }) =>
      Column(children: [
        Container(width: 36, height: 36,
            decoration: BoxDecoration(
                color: bg, borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 18, color: color)),
        const SizedBox(height: 6),
        Text(label, style: TextStyle(fontSize: 11,
            color: kDetailSubtext, fontFamily: 'Poppins')),
        const SizedBox(height: 2),
        Text(time, style: const TextStyle(fontSize: 14,
            fontWeight: FontWeight.w800, color: kDetailText,
            fontFamily: 'Poppins')),
      ]);

  Widget _statCard(IconData icon, String value, String label,
      Color color, Color bg) =>
      Expanded(child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
            color: bg, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value, style: TextStyle(fontSize: 14,
                fontWeight: FontWeight.w800, color: color,
                fontFamily: 'Poppins')),
            Text(label, style: TextStyle(fontSize: 10,
                color: color.withOpacity(0.7), fontFamily: 'Poppins')),
          ])),
        ])));

  Widget _buildEmpty() => Center(child: Column(
      mainAxisSize: MainAxisSize.min, children: [
    Container(width: 64, height: 64,
        decoration: const BoxDecoration(
            color: kDetailOrangeBg, shape: BoxShape.circle),
        child: const Icon(Icons.access_time_rounded,
            size: 28, color: kDetailOrange)),
    const SizedBox(height: 14),
    const Text('No shifts found',
        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
            color: kDetailText, fontFamily: 'Poppins')),
    const SizedBox(height: 4),
    Text('No records for this period',
        style: TextStyle(fontSize: 12, color: kDetailSubtext,
            fontFamily: 'Poppins')),
  ]));
}
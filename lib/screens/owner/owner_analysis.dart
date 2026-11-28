import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../models.dart';
import '../../utils/analysis_helper.dart';
import '../../utils/gemini_helper.dart';
import '../../main.dart';

class OwnerAnalysisScreen extends StatefulWidget {
  const OwnerAnalysisScreen({super.key});

  @override
  State<OwnerAnalysisScreen> createState() => _OwnerAnalysisScreenState();
}

class _OwnerAnalysisScreenState extends State<OwnerAnalysisScreen> {
  String _searchQuery = '';
  String _dateFilter = 'All';
  bool _sortNewest = true;
  int _currentPage = 0;
  static const int _pageSize = 6;
  bool _generating = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AppProvider>().loadDailyReports();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Analysis & Reports'),
        backgroundColor: kPrimaryDark,
        foregroundColor: Colors.white,
        elevation: 2,
      ),
      body: Consumer<AppProvider>(
        builder: (context, app, _) {
          if (app.loadingReports) {
            return const Center(
              child: CircularProgressIndicator(color: kPrimary),
            );
          }
          final filtered = _getFiltered(app.dailyReports);
          final paged = _getPage(filtered);
          final totalPages = (filtered.length / _pageSize).ceil();
          // Narrow screens (phone / small tablet): stack the side panels above
          // the report list instead of a fixed 264px column beside it.
          final compact = MediaQuery.sizeOf(context).width < 800;
          final sidePanels = Column(
            children: [
              _GeneratePanel(
                onGenerate: _handleGenerateReport(context, app),
              ),
              const SizedBox(height: 12),
              _WeeklyGlancePanel(reports: app.dailyReports),
            ],
          );
          final reportList = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (app.reportsError != null) ...[
                        _ErrorBanner(message: app.reportsError!),
                        const SizedBox(height: 16),
                      ],
                      const Text(
                        'Report History',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'Poppins',
                          color: Color(0xFF8A96A3),
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(height: 10),
                       Row(
                          children: [
                            // Date chips (wrap onto a second line if narrow)
                            Expanded(child: Wrap(spacing: 6, runSpacing: 6, children: [
                            for (final label in ['All','This Week', 'This Month'])
                              Padding(
                                padding: EdgeInsets.zero,
                                child: ChoiceChip(
                                  label: Text(label, style: const TextStyle(fontSize: 11, fontFamily: 'Poppins')),
                                  selected: _dateFilter == label,
                                  onSelected: (_) => setState(() {_dateFilter = label; _currentPage = 0;}),
                                  selectedColor: kPrimary.withValues(alpha: 0.15),
                                  labelStyle: TextStyle(color: _dateFilter == label ? kPrimary : const Color(0xFF8A96A3)),
                                ),
                              ),
                            ])),
                            IconButton(
                              icon: Icon(
                                Icons.sort_rounded,
                                color: _sortNewest ? kPrimary : const Color(0xFF8A96A3),
                              ),
                              tooltip: _sortNewest ? 'Newest first' : 'Oldest first',
                              onPressed: () => setState(() {_sortNewest = !_sortNewest; _currentPage = 0;}),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            ),
                          ],
                        ),
                      const SizedBox(height: 10),

                      if (app.dailyReports.isEmpty)
                        _EmptyState()
                        else if (filtered.isEmpty)
                      _NoResultsState(
                        onClear: () => setState(() {
                          _searchQuery = '';
                          _dateFilter = 'All';
                        }),
                      )
                      else
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: paged.length,
                          itemBuilder: (context, index) {
                            final report = paged[index];
                            final isToday = _isToday(report.reportDate);
                            return _ReportPanel(
                              report: report,
                              isToday: isToday,
                              onDelete: () => _handleDeleteReport(context, app, report.id),
                            );
                          },
                        ),
                        Padding(
                          padding: const EdgeInsets.only(top: 16, bottom: 8),
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 4,
                            children: [
                              // Previous button
                              TextButton.icon(
                                onPressed: _currentPage > 0 ? () => setState(() => _currentPage--) : null,
                                icon: const Icon(Icons.chevron_left, size: 16),
                                label: const Text('Previous', style: TextStyle(fontSize: 12, fontFamily: 'Poppins')),
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFF1A2535),
                                  disabledForegroundColor: const Color(0xFFD1D5DB),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                ),
                              ),

                              const SizedBox(width: 4),

                              // Page number buttons
                              ...List.generate(totalPages == 0 ? 1 : totalPages, (i) {
                                final isSelected = i == _currentPage;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 2),
                                  child: InkWell(
                                    onTap: () => setState(() => _currentPage = i),
                                    borderRadius: BorderRadius.circular(20),
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: BoxDecoration(
                                        color: isSelected ? kPrimary : Colors.transparent,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      alignment: Alignment.center,
                                      child: Text(
                                        '${i + 1}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontFamily: 'Poppins',
                                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                                          color: isSelected ? Colors.white : const Color(0xFF1A2535),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),

                              const SizedBox(width: 4),

                              // Next button
                              TextButton.icon(
                                onPressed: _currentPage < totalPages - 1 ? () => setState(() => _currentPage++) : null,
                                icon: const Icon(Icons.chevron_right, size: 16),
                                label: const Text('Next', style: TextStyle(fontSize: 12, fontFamily: 'Poppins')),
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFF1A2535),
                                  disabledForegroundColor: const Color(0xFFD1D5DB),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  iconAlignment: IconAlignment.end,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );

          if (compact) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [sidePanels, const SizedBox(height: 20), reportList],
              ),
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Left: report list ──────────────────────────────────────
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: reportList,
                ),
              ),
              SizedBox(
                width: 264,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(0, 16, 16, 16),
                  child: sidePanels,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
  List<DailyReport> _getFiltered(List<DailyReport> source) {
  var list = List<DailyReport>.from(source);
 
  if (_searchQuery.isNotEmpty) {
    list = list.where((r) => r.reportDate.contains(_searchQuery)).toList();
  }

  final now = DateTime.now();
  if(_dateFilter == 'This Week') {
    list = list.where((r) {
      final d = DateTime.tryParse(r.reportDate);
      return d != null && d.isAfter(now.subtract(const Duration(days: 7)));
    }).toList();
  } else if (_dateFilter == 'This Month') {
    list = list.where((r) {
      final d = DateTime.tryParse(r.reportDate);
      return d != null && d.month == now.month && d.year == now.year;
    }).toList();
  }

  list.sort((a, b) => _sortNewest
      ? b.reportDate.compareTo(a.reportDate)
      : a.reportDate.compareTo(b.reportDate));

  return list;
}
List<DailyReport> _getPage(List<DailyReport> filtered) {
  final start = _currentPage * _pageSize;
  final end = (start + _pageSize).clamp(0, filtered.length);
  return filtered.sublist(start, end);
}
  bool _isToday(String reportDate) {
    final now = DateTime.now();
    final date = DateTime.tryParse(reportDate);
    if (date == null) return false;
    return date.year == now.year && date.month == now.month && date.day == now.day;
  }

  VoidCallback? _handleGenerateReport(BuildContext context, AppProvider app) {
    if (_generating) return null; 
    return () async {
      setState(() => _generating = true);
      try {
        final hasReport = await app.hasTodayReport();
        if (!mounted) return;

        if (hasReport) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Report already exists for today'),
              backgroundColor: const Color(0xFFB91C1C),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            ),
          );
          return;
        }

        final success = await app.generateTodayReport();
        if (!mounted) return;

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success ? 'Report generated successfully' : (app.reportsError ?? 'Failed')),
            backgroundColor: success ? const Color(0xFF1B7E4B) : const Color(0xFFB91C1C),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          ),
        );
      } finally {
        if (mounted) setState(() => _generating = false); // ✅ always re-enable
      }
    };
  }
  Future<void> _handleDeleteReport(
    BuildContext context,
    AppProvider app,
    String reportId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Report?'),
        content: const Text(
          'Are you sure you want to delete this report? '
          'You can generate it again with current data.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFB91C1C),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final success = await app.deleteDailyReport(reportId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success ? 'Report deleted' : 'Failed to delete report'),
            backgroundColor: success ? const Color(0xFF1B7E4B) : const Color(0xFFB91C1C),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          ),
        );
      }
    }
  }
}

// ── Sidebar: Generate panel ─────────────────────────────────────────────────
class _GeneratePanel extends StatelessWidget {
  final VoidCallback? onGenerate;
  const _GeneratePanel({required this.onGenerate});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFECEEF1)),
        boxShadow: [
           BoxShadow(color: Colors.grey.shade300, blurRadius: 8, spreadRadius: 1, offset: const Offset(0, 4)),
           BoxShadow(color: Colors.grey.shade100, blurRadius: 2, offset: const Offset(0, 1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Generate Report',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFamily: 'Poppins',
              color: Color(0xFF1A2535),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Compile today\'s inventory, sales, and waste data into a full report.',
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'Poppins',
              color: Color(0xFF8A96A3),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 11),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
              onPressed: onGenerate,
              icon: const Icon(Icons.add, size: 16),
              label: const Text(
                'Generate Today\'s Report',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFamily: 'Poppins',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Sidebar: Weekly glance ──────────────────────────────────────────────────

class _WeeklyGlancePanel extends StatelessWidget {
  final List<DailyReport> reports;
  const _WeeklyGlancePanel({required this.reports});

  @override
  Widget build(BuildContext context) {
    final weekAgo = DateTime.now().subtract(const Duration(days: 7));
    final weekReports = reports.where((r) {
      final d = DateTime.tryParse(r.reportDate);
      return d != null && d.isAfter(weekAgo);
    }).toList();

    final totalReorder = weekReports.fold(0, (s, r) => s + r.reorderAlerts.length);
    final totalExpiry  = weekReports.fold(0, (s, r) => s + r.expiryRisks.length);
    final totalPricing = weekReports.fold(0, (s, r) => s + r.pricingSuggestions.length);
    final count = weekReports.length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFECEEF1)),
        boxShadow: [
           BoxShadow(color: Colors.grey.shade300, blurRadius: 8, spreadRadius: 1, offset: const Offset(0, 4)),
           BoxShadow(color: Colors.grey.shade100, blurRadius: 2, offset: const Offset(0, 1)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This Week at a Glance',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              fontFamily: 'Poppins',
              color: Color(0xFF1A2535),
            ),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.6,
            children: [
              _GlanceTile(label: 'Reorder Alerts', value: '$totalReorder', color: const Color(0xFFCC5500), bg: const Color(0xFFFFF0E6)),
              _GlanceTile(label: 'Expiry Risks',   value: '$totalExpiry',  color: const Color(0xFFB91C1C), bg: const Color(0xFFFFEEEE)),
              _GlanceTile(label: 'Pricing Tips',   value: '$totalPricing', color: const Color(0xFF1B7E4B), bg: const Color(0xFFE6F4ED)),
              _GlanceTile(label: 'Reports',        value: '$count',        color: const Color(0xFF1D6FA4), bg: const Color(0xFFE8F2FA)),
            ],
          ),
        ],
      ),
    );
  }
}

class _GlanceTile extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final Color bg;

  const _GlanceTile({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              fontFamily: 'Poppins',
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10,
              fontFamily: 'Poppins',
              color: Color(0xFF8A96A3),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Sidebar: AI Insights ────────────────────────────────────────────────────
class _AiInsightsSidePanel extends StatefulWidget {
  final DailyReport report;
  const _AiInsightsSidePanel({required this.report});

  @override
  State<_AiInsightsSidePanel> createState() => _AiInsightsSidePanelState();
}
class _AiInsightsSidePanelState extends State<_AiInsightsSidePanel> {
  String? _insights;
  bool _loading = false;
  bool _generated = false;
  final List<Map<String, String>> _chatHistory = []; // {role: 'user'/'ai', text: '...'}
  final TextEditingController _chatController = TextEditingController();
  bool _chatLoading = false;
  final ScrollController _scrollController = ScrollController();

 @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<AppProvider>();
      provider.loadChatHistory(widget.report.reportDate).then((_) {
        if (provider.chatHistory.isNotEmpty) {
          setState(() {
            _chatHistory.addAll(provider.chatHistory);
            _generated = true;
          });
          _scrollToBottom();
        }
      });
    });
  }
  @override
  void dispose() {
    _chatController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _generateInsights() async {
    setState(() => _loading = true);
    final result = await GeminiHelper.analyzeReport(widget.report);
    setState(() {
      _insights = result;
      _loading = false;
      _generated = true;
      _chatHistory.clear();
      _chatHistory.add({'role': 'ai', 'text': result});
    });
    _scrollToBottom(); 
  }
  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

Future<void> _sendQuestion() async {
  final question = _chatController.text.trim();
  if (question.isEmpty || _chatLoading) return;

  final provider = context.read<AppProvider>();
  _chatController.clear();

  setState(() {
    _chatHistory.add({'role': 'user', 'text': question});
    _chatLoading = true;
  });
  _scrollToBottom();

  // Save user message to Supabase
  print('=== SAVING USER MSG: $question for date: ${widget.report.reportDate}');
  await provider.saveChatMessage(widget.report.reportDate, 'user', question);

  final answer = await GeminiHelper.askFollowUp(
    report: widget.report,
    chatHistory: _chatHistory,
    question: question,
  );

  // Save AI response to Supabase
  print('=== SAVING AI MSG for date: ${widget.report.reportDate}');
  await provider.saveChatMessage(widget.report.reportDate, 'assistant', answer);

  setState(() {
    _chatHistory.add({'role': 'ai', 'text': answer});
    _chatLoading = false;
  });
  _scrollToBottom();
}
  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1D6FA4), Color(0xFF1A2535)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              // Material icon instead of the 🤖 emoji, which Flutter web
              // can't draw without an emoji font.
              Icon(Icons.smart_toy_outlined, color: Colors.white, size: 18),
              SizedBox(width: 6),
              Text(
                'AI Business Insights',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  fontFamily: 'Poppins',
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // ── Not generated yet ──
          if (!_generated && !_loading) ...[
            const Text('Get an AI-generated analysis of your report.',
              style: TextStyle(fontSize: 11, fontFamily: 'Poppins',color: Colors.white70, height: 1.5),),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF1D6FA4),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                onPressed: _generateInsights,
                child: const Text('Generate AI Insights',
                    style: TextStyle(fontFamily: 'Poppins',
                        fontWeight: FontWeight.w600, fontSize: 12)),
              ),
            ),
          ],

          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: CircularProgressIndicator(color: Colors.white),
              ),
            ),

          if (_generated) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: SingleChildScrollView(
                  controller: _scrollController,
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: _chatHistory.map((msg) {
                      final isUser = msg['role'] == 'user';
                      return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: isUser
                            ? Colors.white.withValues(alpha: 0.15)
                            : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: isUser
                            ? Border.all(color: Colors.white30)
                            : null,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(
                              isUser ? Icons.person_outline : Icons.smart_toy_outlined,
                              size: 11,
                              color: isUser ? Colors.white70 : Colors.white54,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              isUser ? 'You' : 'AI Analyst',
                              style: TextStyle(
                                fontSize: 9,
                                fontFamily: 'Poppins',
                                fontWeight: FontWeight.w600,
                                color: isUser ? Colors.white70 : Colors.white54,
                              ),
                            ),
                          ]),
                          const SizedBox(height: 3),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 500),
                            child: SingleChildScrollView(
                              child: Text(
                                msg['text'] ?? '',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontFamily: 'Poppins',
                                  color: Colors.white,
                                  height: 1.6,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                  );
                }).toList(),
              ),
            ),
          ),

            // ── Chat loading indicator ──
            if (_chatLoading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SizedBox(
                      width: 14, height: 14,
                      child: CircularProgressIndicator(
                          color: Colors.white54, strokeWidth: 2),
                    ),
                    SizedBox(width: 8),
                    Text('Thinking...',
                        style: TextStyle(fontSize: 11,
                            fontFamily: 'Poppins', color: Colors.white54)),
                  ],
                ),
              ),

            const SizedBox(height: 8),

            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _chatController,
                    style: const TextStyle(
                        fontSize: 11, fontFamily: 'Poppins',
                        color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Ask about this report...',
                      hintStyle: const TextStyle(
                          fontSize: 11, fontFamily: 'Poppins',
                          color: Colors.white38),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.1),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                    ),
                    onSubmitted: (_) => _sendQuestion(),
                    maxLines: 1,
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: _chatLoading ? null : _sendQuestion,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _chatLoading
                          ? Colors.white24
                          : Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.send,
                        color: Colors.white, size: 14),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 6),

            // Regenerate
            GestureDetector(
              onTap: _generateInsights,
              child: const Text('↺ Regenerate',
                  style: TextStyle(color: Colors.white54,
                      fontFamily: 'Poppins', fontSize: 11)),
            ),
          ],
        ],
      ),
    );
  }
}
// ── _ReportPanel (updated to open wide dialog) ─────────────────────────────

class _ReportPanel extends StatefulWidget {
  final DailyReport report;
  final bool isToday;
  final VoidCallback onDelete;

  const _ReportPanel({
    required this.report,
    required this.isToday,
    required this.onDelete,
  });

  @override
  State<_ReportPanel> createState() => _ReportPanelState();
}

class _ReportPanelState extends State<_ReportPanel> {
  void _openModal(BuildContext context) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (_) => _ReportDetailDialog(
        report: widget.report,
        isToday: widget.isToday,
        onDelete: () {
          Navigator.pop(context);
          widget.onDelete();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _openModal(context),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: widget.isToday
                ? kPrimary.withValues(alpha: 0.4)
                : const Color(0xFFECEEF1),
          ),
          boxShadow: [
             BoxShadow(color: Colors.grey.shade300, blurRadius: 8, spreadRadius: 1, offset: const Offset(0, 4)),
  BoxShadow(color: Colors.grey.shade100, blurRadius: 2, offset: const Offset(0, 1)),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      runSpacing: 4,
                      children: [
                        Text(
                          AnalysisHelper.formatDateReadable(
                            DateTime.tryParse(widget.report.reportDate) ?? DateTime.now()
                          ),
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'Poppins',
                            color: Color(0xFF1A2535),
                          ),
                        ),
                        if (widget.isToday) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8F2FA),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'Today',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                fontFamily: 'Poppins',
                                color: kPrimary,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Generated ${AnalysisHelper.formatTimeReadable(widget.report.generatedAt)}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'Poppins',
                        color: Color(0xFF8A96A3),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      children: [
                        _Badge(
                          label: '${widget.report.reorderAlerts.length} Reorder',
                          color: const Color(0xFFCC5500),
                          bg: const Color(0xFFFFF0E6),
                        ),
                        _Badge(
                          label: '${widget.report.expiryRisks.length} Expiry',
                          color: const Color(0xFFB91C1C),
                          bg: const Color(0xFFFFEEEE),
                        ),
                        _Badge(
                          label: '${widget.report.pricingSuggestions.length} Pricing',
                          color: const Color(0xFF1B7E4B),
                          bg: const Color(0xFFE6F4ED),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Column(
                children: [
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    color: const Color(0xFFB91C1C),
                    iconSize: 18,
                    onPressed: widget.onDelete,
                    tooltip: 'Delete report',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  ),
                  const Icon(Icons.chevron_right, color: Color(0xFF8A96A3), size: 20),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Report Detail Dialog (wide, two-column) ─────────────────────────────────
class _ReportDetailDialog extends StatefulWidget {
  final DailyReport report;
  final bool isToday;
  final VoidCallback onDelete;

  const _ReportDetailDialog({
    required this.report,
    required this.isToday,
    required this.onDelete,
  });

  @override
  State<_ReportDetailDialog> createState() => _ReportDetailDialogState();
}

class _ReportDetailDialogState extends State<_ReportDetailDialog> {
  int _selectedSection = 0;
  bool _showAi = false; // narrow-screen only: AI Insights tab selected

  static const _sections = [
    (icon: Icons.warning_amber_rounded, label: 'Reorder Alerts',   color: Color(0xFFCC5500)),
    (icon: Icons.trending_down,         label: 'Expiry Risks',      color: Color(0xFFB91C1C)),
    (icon: Icons.factory,               label: 'Production',        color: Color(0xFF1D6FA4)),
    (icon: Icons.attach_money,          label: 'Financials',        color: Color(0xFF1B7E4B)),
    (icon: Icons.recycling,             label: 'Waste Reduction',   color: Color(0xFF1B7E4B)),
    (icon: Icons.trending_up,           label: 'Pricing Watch',     color: Color(0xFF1B7E4B)),
  ];

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    // Three columns need ~176 + 340 + a readable content column. Below that,
    // stack everything in one scrolling column with section tabs on top.
    final compact = screenSize.width < 1000;
    final phone   = screenSize.width < 600;

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: phone
          ? const EdgeInsets.symmetric(horizontal: 8, vertical: 16)
          : EdgeInsets.symmetric(
              horizontal: screenSize.width * 0.04,
              vertical: screenSize.height * 0.04,
            ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Scaffold(
            backgroundColor: const Color(0xFFF8F9FA),
            body: Column(
              children: [
                _DialogHeader(
                  report: widget.report,
                  isToday: widget.isToday,
                  onDelete: widget.onDelete,
                  compact: compact,
                ),

                if (compact) ...[
                  // On narrow screens "AI Insights" is the first tab instead
                  // of a panel at the very bottom of a long scroll.
                  _SectionTabStrip(
                    sections: [
                      (icon: Icons.smart_toy_outlined, label: 'AI Insights',
                       color: kPrimary),
                      ..._sections,
                    ],
                    indexOffset: 1,
                    selected: _showAi ? 0 : _selectedSection + 1,
                    report: widget.report,
                    onSelect: (i) => setState(() {
                      if (i == 0) {
                        _showAi = true;
                      } else {
                        _showAi = false;
                        _selectedSection = i - 1;
                      }
                    }),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(phone ? 14 : 20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // Both stay mounted (Offstage) so generated insights
                          // and chat aren't lost when switching tabs.
                          Offstage(
                            offstage: !_showAi,
                            child: _AiInsightsSidePanel(report: widget.report),
                          ),
                          Offstage(
                            offstage: _showAi,
                            child: _SectionContent(
                              sectionIndex: _selectedSection,
                              report: widget.report,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ] else
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SectionNavRail(
                        sections: _sections,
                        selected: _selectedSection,
                        report: widget.report,
                        onSelect: (i) => setState(() => _selectedSection = i),
                      ),
                      const VerticalDivider(width: 1, color: Color(0xFFECEEF1)),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(24),
                          child: _SectionContent(
                            sectionIndex: _selectedSection,
                            report: widget.report,
                          ),
                        ),
                      ),
                      const VerticalDivider(width: 1, color: Color(0xFFECEEF1)),
                      SizedBox(
                        width: 340,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: _AiInsightsSidePanel(report: widget.report),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DialogHeader extends StatelessWidget {
  final DailyReport report;
  final bool isToday;
  final VoidCallback onDelete;
  final bool compact;

  const _DialogHeader({
    required this.report,
    required this.isToday,
    required this.onDelete,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final badges = Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        _Badge(
          label: '${report.reorderAlerts.length} Reorder',
          color: const Color(0xFFCC5500),
          bg: const Color(0xFFFFF0E6),
        ),
        _Badge(
          label: '${report.expiryRisks.length} Expiry',
          color: const Color(0xFFB91C1C),
          bg: const Color(0xFFFFEEEE),
        ),
        _Badge(
          label: '${report.pricingSuggestions.length} Pricing Watch',
          color: const Color(0xFF1B7E4B),
          bg: const Color(0xFFE6F4ED),
        ),
      ],
    );

    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(16, 12, 4, 12)
          : const EdgeInsets.fromLTRB(24, 16, 12, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFECEEF1))),
      ),
      child: Row(
        crossAxisAlignment:
            compact ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          // Date & subtitle (+ badges underneath on narrow screens)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 10,
                  runSpacing: 4,
                  children: [
                    Text(
                      AnalysisHelper.formatDateReadable( DateTime.tryParse(report.reportDate) ?? DateTime.now()),
                      style: TextStyle(fontSize: compact ? 16 : 18, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: const Color(0xFF1A2535),),
                    ),
                    if (isToday)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE8F2FA),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Today',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'Poppins',
                            color: kPrimary,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text('Generated ${AnalysisHelper.formatTimeReadable(report.generatedAt)}',
                  style: const TextStyle(fontSize: 12, fontFamily: 'Poppins', color: Color(0xFF8A96A3),
                  ),
                ),
                if (compact) ...[
                  const SizedBox(height: 8),
                  badges,
                ],
              ],
            ),
          ),

          if (!compact) ...[
            badges,
            const SizedBox(width: 16),
          ],
          IconButton(
            icon: const Icon(Icons.delete_outline),
            color: const Color(0xFFB91C1C),
            iconSize: 20,
            onPressed: onDelete,
            tooltip: 'Delete report',
          ),
          IconButton(
            icon: const Icon(Icons.close),
            color: const Color(0xFF8A96A3),
            iconSize: 20,
            onPressed: () => Navigator.pop(context),
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }
}

/// Narrow-screen replacement for [_SectionNavRail]: a horizontal, scrollable
/// row of section chips under the header.
class _SectionTabStrip extends StatelessWidget {
  final List<({IconData icon, String label, Color color})> sections;
  final int selected;
  final DailyReport report;
  final ValueChanged<int> onSelect;

  /// Number of extra tabs placed before the report sections (e.g. AI Insights),
  /// so badge counts still line up with the right section.
  final int indexOffset;

  const _SectionTabStrip({
    required this.sections,
    required this.selected,
    required this.report,
    required this.onSelect,
    this.indexOffset = 0,
  });

  int _badgeCount(int index) {
    switch (index - indexOffset) {
      case 0: return report.reorderAlerts.length;
      case 1: return report.expiryRisks.length;
      case 5: return report.pricingSuggestions.length;
      default: return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    // Wraps onto extra lines so every section is visible on phones
    // (a horizontal scroll can't be mouse-dragged on Flutter web).
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: List.generate(sections.length, (i) {
          final s = sections[i];
          final isSelected = i == selected;
          final count = _badgeCount(i);
          return GestureDetector(
            onTap: () => onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: isSelected ? s.color.withValues(alpha: 0.1) : const Color(0xFFF5F6F8),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? s.color.withValues(alpha: 0.35) : Colors.transparent,
                ),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(s.icon, size: 15, color: isSelected ? s.color : const Color(0xFF8A96A3)),
                const SizedBox(width: 6),
                Text(s.label, style: TextStyle(
                  fontSize: 12, fontFamily: 'Poppins',
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected ? s.color : const Color(0xFF5F6B78),
                )),
                if (count > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: s.color.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('$count', style: TextStyle(
                      fontSize: 10, fontWeight: FontWeight.w700,
                      fontFamily: 'Poppins', color: s.color)),
                  ),
                ],
              ]),
            ),
          );
        }),
      ),
    );
  }
}

class _SectionNavRail extends StatelessWidget {
  final List<({IconData icon, String label, Color color})> sections;
  final int selected;
  final DailyReport report;
  final ValueChanged<int> onSelect;

  const _SectionNavRail({
    required this.sections,
    required this.selected,
    required this.report,
    required this.onSelect,
  });

  int _badgeCount(int index) {
    switch (index) {
      case 0: return report.reorderAlerts.length;
      case 1: return report.expiryRisks.length;
      case 5: return report.pricingSuggestions.length;
      default: return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 176,
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Column(
        children: List.generate(sections.length, (i) {
          final s = sections[i];
          final isSelected = i == selected;
          final count = _badgeCount(i);

          return GestureDetector(
            onTap: () => onSelect(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isSelected
                    ? s.color.withValues(alpha: 0.1)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isSelected
                      ? s.color.withValues(alpha: 0.25)
                      : Colors.transparent,
                ),
              ),
              child: Row(
                children: [
                  Icon(s.icon, size: 16, color: isSelected ? s.color : const Color(0xFF8A96A3),),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      s.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontFamily: 'Poppins',
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                        color: isSelected ? s.color : const Color(0xFF8A96A3),
                      ),
                    ),
                  ),
                  if (count > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: s.color.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '$count',
                         style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: s.color,),
                      ),
                    ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}
class _NoResultsState extends StatelessWidget {
  final VoidCallback onClear;
  const _NoResultsState({required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Column(
          children: [
            const Icon(Icons.search_off, size: 40, color: Color(0xFF8A96A3)),
            const SizedBox(height: 10),
            const Text('No reports match your filters', style: TextStyle(fontSize: 13, fontFamily: 'Poppins', color: Color(0xFF8A96A3))),
            const SizedBox(height: 10),
            TextButton(onPressed: onClear, child: const Text('Clear Filters')),
          ],
        ),
      ),
    );
  }
}
// ── Section content switcher ─────────────────────────────────────────────────
class _SectionContent extends StatelessWidget {
  final int sectionIndex;
  final DailyReport report;

  const _SectionContent({required this.sectionIndex, required this.report});

  @override
  Widget build(BuildContext context) {
    switch (sectionIndex) {
      case 0:
        return _ReportSection(
          title: 'Reorder / Replenish Alerts',
          icon: Icons.warning_amber_rounded,
          iconColor: const Color(0xFFCC5500),
          children: report.reorderAlerts.isEmpty
              ? [const _EmptySection(text: 'No reorder alerts')]
              : report.reorderAlerts.map((a) => _ReorderAlertTile(alert: a)).toList(),
        );
      case 1:
        return _ReportSection(
          title: 'Expiry Risk Flags',
          icon: Icons.trending_down,
          iconColor: const Color(0xFFB91C1C),
          children: report.expiryRisks.isEmpty
              ? [const _EmptySection(text: 'No expiry risks detected')]
              : report.expiryRisks.map((r) => _ExpiryRiskTile(risk: r)).toList(),
        );
      case 2:
        return _ReportSection(
          title: 'Production Schedule Recommendation',
          icon: Icons.factory,
          iconColor: const Color(0xFF1D6FA4),
          children: [_ProductionRecTile(rec: report.productionRec)],
        );
      case 3:
        return _ReportSection(
          title: 'Daily Financial Summary',
          icon: Icons.attach_money,
          iconColor: const Color(0xFF1B7E4B),
          children: [_FinancialSummaryTile(summary: report.financialSummary)],
        );
      case 4:
        return _ReportSection(
          title: 'Waste Reduction Directive',
          icon: Icons.recycling,
          iconColor: const Color(0xFF1B7E4B),
          children: [_WasteDirectiveTile(directive: report.wasteDirective)],
        );
      case 5:
        return _ReportSection(
          title: 'Pricing Watch List',
          icon: Icons.trending_up,
          iconColor: const Color(0xFF1B7E4B),
          children: report.pricingSuggestions.isEmpty
              ? [const _EmptySection(text: 'No pricing opportunities at this time')]
              : report.pricingSuggestions.map((s) => _PricingSuggestionTile(sugg: s)).toList(),
        );
      default:
        return const SizedBox();
    }
  }
}
class _Badge extends StatelessWidget {
  final String label;
  final Color color;
  final Color bg;
  const _Badge({required this.label, required this.color, required this.bg});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, fontFamily: 'Poppins', color: color)),
        ],
      ),
    );
  }
}

class _EmptySection extends StatelessWidget {
  final String text;
  const _EmptySection({required this.text});

  @override
  Widget build(BuildContext context) {
    return Text(text, style: const TextStyle(color: Color(0xFF8A96A3), fontSize: 13, fontFamily: 'Poppins'));
  }
}

class _EmptyState extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(top: 40),
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(color: Color(0xFFE8F2FA), shape: BoxShape.circle),
              child: const Icon(Icons.assessment_outlined, size: 36, color: Color(0xFF1D6FA4)),
            ),
            const SizedBox(height: 14),
            const Text('No Reports Yet', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, fontFamily: 'Poppins', color: Color(0xFF1A2535)),),
            const SizedBox(height: 6),
            const Text('Use the panel on the right to\ngenerate your first daily report.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, fontFamily: 'Poppins', color: Color(0xFF8A96A3)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;
  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEEEE),
        border: Border.all(color: const Color(0xFFB91C1C)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFB91C1C)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: const TextStyle(color: Color(0xFFB91C1C), fontFamily: 'Poppins', fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _ReportSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final List<Widget> children;
  const _ReportSection({required this.title, required this.icon, required this.iconColor, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icon, color: iconColor, size: 18),
            const SizedBox(width: 7),
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: Color(0xFF1A2535))),
          ]),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 11, fontFamily: 'Poppins', color: Color(0xFF8A96A3))),
          Text(value, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFamily: 'Poppins', color: Color(0xFF1A2535))),
        ],
      ),
    );
  }
}

class _ReorderAlertTile extends StatelessWidget {
  final ReorderAlert alert;
  const _ReorderAlertTile({required this.alert});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF0E6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFCC5500).withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(alert.itemName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: Color(0xFFCC5500))),
        const SizedBox(height: 5),
        _InfoRow(label: 'Current Stock', value: '${alert.currentStock} ${alert.unit}'),
        // Runout time is only meaningful when there's stock left AND a sales
        // rate to project from; otherwise say why instead of showing the
        // report's own timestamp.
        _InfoRow(
          label: 'Projected Runout',
          value: alert.currentStock <= 0
              ? 'Out of stock'
              : alert.consumptionRate <= 0
                  ? 'No sales yet to project'
                  : AnalysisHelper.formatTimeReadable(alert.projectedRunoutTime),
        ),
        _InfoRow(label: 'Recommended Batch', value: '${alert.recommendedBatchSize} ${alert.unit}'),
      ]),
    );
  }
}

class _ExpiryRiskTile extends StatelessWidget {
  final ExpiryRisk risk;
  const _ExpiryRiskTile({required this.risk});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFEEEE),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFB91C1C).withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(
            child: Text(risk.itemName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: Color(0xFFB91C1C)), overflow: TextOverflow.ellipsis),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: const Color(0xFFB91C1C), borderRadius: BorderRadius.circular(12)),
            child: Text('Batch #${risk.batchNumberOrId}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, fontFamily: 'Poppins', color: Colors.white)),
          ),
        ]),
        const SizedBox(height: 6),
        _InfoRow(label: 'Remaining', value: '${risk.remainingQty} pcs'),
        _InfoRow(label: 'Expires', value: AnalysisHelper.formatDateShort(risk.expiryDate)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
          child: Text('💡 ${risk.recommendedAction}', style: const TextStyle(fontSize: 11, fontFamily: 'Poppins', color: Color(0xFF1A2535), fontWeight: FontWeight.w500)),
        ),
      ]),
    );
  }
}

class _ProductionRecTile extends StatelessWidget {
  final ProductionRecommendation rec;
  const _ProductionRecTile({required this.rec});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F2FA),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1D6FA4).withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(rec.recommendation, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: Color(0xFF1D6FA4))),
        const SizedBox(height: 5),
        Text(rec.reasoning, style: const TextStyle(fontSize: 12, fontFamily: 'Poppins', color: Color(0xFF1A2535))),
        if (rec.suggestedPercentChange != 0) ...[
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: rec.suggestedPercentChange > 0 ? const Color(0xFF1B7E4B).withValues(alpha: 0.15) : const Color(0xFFB91C1C).withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '${rec.suggestedPercentChange > 0 ? '+' : ''}${rec.suggestedPercentChange.toStringAsFixed(0)}%',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: rec.suggestedPercentChange > 0 ? const Color(0xFF1B7E4B) : const Color(0xFFB91C1C)),
            ),
          ),
        ],
      ]),
    );
  }
}

class _FinancialSummaryTile extends StatelessWidget {
  final DailyFinancialSummary summary;
  const _FinancialSummaryTile({required this.summary});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFE6F4ED),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1B7E4B).withValues(alpha: 0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          _FinancialMetric(label: 'Total Revenue', value: '₱${summary.totalRevenue.toStringAsFixed(2)}', color: const Color(0xFF1B7E4B)),
          _FinancialMetric(label: 'Net Profit', value: '₱${summary.netProfit.toStringAsFixed(2)}', color: summary.netProfit >= 0 ? const Color(0xFF1B7E4B) : const Color(0xFFB91C1C)),
          _FinancialMetric(label: 'Net Margin', value: '${summary.netMarginPercent.toStringAsFixed(1)}%', color: summary.netMarginPercent >= 0 ? const Color(0xFF1B7E4B) : const Color(0xFFB91C1C)),
        ]),
        const Divider(height: 16, color: Color(0xFFECEEF1)),
        _InfoRow(label: 'Transactions', value: '${summary.transactionCount} sales'),
        _InfoRow(label: 'Units Sold', value: '${summary.itemsUnitsSold} units'),
        const SizedBox(height: 4),
        _InfoRow(label: 'Cost of Goods Sold', value: '₱${summary.costOfGoodsSold.toStringAsFixed(2)}'),
        _InfoRow(label: 'Production Expenses', value: '₱${summary.productionExpenses.toStringAsFixed(2)}'),
        _InfoRow(label: 'Total Expenses', value: '₱${summary.totalExpenses.toStringAsFixed(2)}'),
        const SizedBox(height: 4),
        _InfoRow(label: 'Gross Profit', value: '₱${summary.grossProfit.toStringAsFixed(2)}'),
        _InfoRow(label: 'Gross Margin', value: '${summary.grossMarginPercent.toStringAsFixed(1)}%'),
      ]),
    );
  }
}

class _FinancialMetric extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _FinancialMetric({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Text(label, style: const TextStyle(fontSize: 10, fontFamily: 'Poppins', color: Color(0xFF8A96A3)), textAlign: TextAlign.center),
        const SizedBox(height: 3),
        Text(value, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: color), textAlign: TextAlign.center),
      ]),
    );
  }
}

class _WasteDirectiveTile extends StatelessWidget {
  final WasteReductionDirective directive;
  const _WasteDirectiveTile({required this.directive});

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0xFFE6F4ED), borderRadius: BorderRadius.circular(8), border: Border.all(color: const Color(0xFF1B7E4B).withValues(alpha: 0.3))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(directive.directive, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: Color(0xFF1B7E4B))),
          const SizedBox(height: 5),
          Text(directive.explanation, style: const TextStyle(fontSize: 12, fontFamily: 'Poppins', color: Color(0xFF1A2535))),
        ]),
      ),
      if (directive.slowMovingSkus.isNotEmpty) ...[
        const SizedBox(height: 10),
        const Text('Bottom 3 Slow-Moving Items:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'Poppins', color: Color(0xFF1A2535))),
        const SizedBox(height: 8),
        ...directive.slowMovingSkus.map((sku) => Container(
          margin: const EdgeInsets.only(bottom: 7),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFECEEF1))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(sku.itemName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'Poppins', color: Color(0xFF1A2535))),
            const SizedBox(height: 3),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Sold today: ${sku.weeklyMovement} units', style: const TextStyle(fontSize: 11, fontFamily: 'Poppins', color: Color(0xFF8A96A3))),
              Text('Reduce by ${sku.suggestedReductionPercent}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, fontFamily: 'Poppins', color: Color(0xFFCC5500))),
            ]),
          ]),
        )),
      ],
    ]);
  }
}

class _PricingSuggestionTile extends StatelessWidget {
  final PricingSuggestion sugg;
  const _PricingSuggestionTile({required this.sugg});

  bool get isReduction => sugg.priceChange < 0;

  @override
  Widget build(BuildContext context) {
    final bgColor = isReduction ? const Color(0xFFFFEEEE) : const Color(0xFFE6F4ED);
    final borderColor = isReduction ? const Color(0xFFB91C1C) : const Color(0xFF1B7E4B);
    final textColor = isReduction ? const Color(0xFFB91C1C) : const Color(0xFF1B7E4B);
    final label = isReduction ? '📉 Price Reduction' : '📈 Price Watch';
    final changeLabel = isReduction
        ? '-₱${sugg.priceChange.abs().toStringAsFixed(2)}'
        : '+₱${sugg.priceChange.toStringAsFixed(2)}';
    final newPrice = sugg.suggestedPrice;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label,style: TextStyle(fontSize: 10, fontFamily: 'Poppins', color: textColor, fontWeight: FontWeight.w600,),),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: borderColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  changeLabel,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, fontFamily: 'Poppins',color: textColor,),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            sugg.itemName,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: textColor,),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                '₱${sugg.currentPrice.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 11,
                  fontFamily: 'Poppins',
                  color: Color(0xFF8A96A3),
                  decoration: TextDecoration.lineThrough,
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.arrow_forward, size: 11, color: Color(0xFF8A96A3)),
              const SizedBox(width: 6),
              Text(
                '₱${newPrice.toStringAsFixed(2)}',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, fontFamily: 'Poppins', color: textColor,),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              sugg.reasoning,
              style: const TextStyle(fontSize: 11, fontFamily: 'Poppins', color: Color(0xFF1A2535), fontWeight: FontWeight.w500,),
            ),
          ),
        ],
      ),
    );
  }
}
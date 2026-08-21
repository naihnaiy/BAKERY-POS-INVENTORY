import 'dart:convert';
import 'dart:math';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import '../models.dart';

class GeminiHelper {
  static String get _apiKey => dotenv.env['GEMINI_API_KEY'] ?? '';
  static String get _endpoint => dotenv.env['GEMINI_ENDPOINT'] ?? '';
  static Future<String> analyzeReport(DailyReport report) async {
    final prompt = _buildPrompt(report);
    return await _callWithRetry(prompt);
  }
  
  
  static Future<String> _callWithRetry(String prompt, {int maxRetries = 3}) async {
  for (int attempt = 0; attempt < maxRetries; attempt++) {
    try {
      final response = await http.post(
        Uri.parse('$_endpoint?key=$_apiKey'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
          'generationConfig': {
            'temperature': 0.4,
            'maxOutputTokens': 8192,
            'topP': 0.85,

          },
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        print('FULL RESPONSE: ${response.body}'); 
        return data['candidates'][0]['content']['parts'][0]['text'] as String;

      } else if (response.statusCode == 429) {
        if (attempt == maxRetries - 1) {
          print('Rate limited. No more retries left.');
          return 'AI insights unavailable right now (rate limited). Please try again in a few minutes.';
        }

        final parsedDelay = _parseRetryDelay(response.body);
        final waitSeconds = (parsedDelay != null && parsedDelay > 0)
            ? parsedDelay
            : (pow(2, attempt).toInt() * 5).clamp(5, 60);

        print('Rate limited. Retrying in ${waitSeconds}s (attempt ${attempt + 1}/$maxRetries)...');
        await Future.delayed(Duration(seconds: waitSeconds));

      } else {
        print('Gemini status: ${response.statusCode}');
        print('Gemini body: ${response.body}');
        print('Gemini error: ${response.statusCode} - ${response.body}');
        return 'Unable to generate AI insights at this time.';
      }

    } catch (e) {
      if (attempt == maxRetries - 1) {
        return 'Error connecting to AI service.';
      }
      final waitSeconds = pow(2, attempt).toInt() * 5;
      await Future.delayed(Duration(seconds: waitSeconds));
    }
  }

  return 'Unable to generate AI insights after multiple attempts. Please try again later.';
}

static int? _parseRetryDelay(String responseBody) {
  try {
    final data = jsonDecode(responseBody);
    final details = data['error']?['details'] as List?;
    if (details == null) return null;

    for (final detail in details) {
      if (detail['@type']?.toString().contains('RetryInfo') == true) {
        final delay = detail['retryDelay']?.toString();
        if (delay != null && delay.isNotEmpty) {
          final cleaned = delay.replaceAll('s', '').trim();
          final parsed = double.tryParse(cleaned);
          if (parsed != null && parsed > 0) {
            return parsed.ceil(); 
          }
        }
      }
    }
  } catch (_) {}
  return null;
}
static String _buildPrompt(DailyReport report) {
  final fin = report.financialSummary;
  final rec = report.productionRec;

  final reorderList = report.reorderAlerts.isEmpty
      ? 'None'
      : report.reorderAlerts
          .map((a) => '- ${a.itemName}: ${a.currentStock} ${a.unit} remaining, '
              'recommended restock: ${a.recommendedBatchSize} ${a.unit}')
          .join('\n');

  final expiryList = report.expiryRisks.isEmpty
      ? 'None'
      : report.expiryRisks
          .map((e) => '- ${e.itemName} (Batch #${e.batchNumberOrId}): '
              '${e.remainingQty} pcs, expires in ${e.daysTillExpiry} day(s), '
              'estimated loss if unsold: ₱${e.estimatedLose.toStringAsFixed(2)}, '
              'action: ${e.recommendedAction}')
          .join('\n');

  final slowList = report.wasteDirective.slowMovingSkus.isEmpty
      ? 'None'
      : report.wasteDirective.slowMovingSkus
          .map((s) => '- ${s.itemName}: sold ${s.weeklyMovement} units today, '
              'suggested batch reduction: ${s.suggestedReductionPercent}')
          .join('\n');

  final pricingList = report.pricingSuggestions.isEmpty
      ? 'None'
      : report.pricingSuggestions
          .map((p) => '- ${p.itemName}: ₱${p.currentPrice.toStringAsFixed(2)} current price, '
              'under observation for potential increase. ${p.reasoning}')
          .join('\n');
return '''
You are a ruthless but helpful business analyst for RenJoy Bakery, a small Filipino bakery.
You have been given the raw data. Your job is to INTERPRET it — not repeat it.

STRICT RULES:
- Do NOT restate the numbers as-is. Every point must be an insight or action derived FROM the numbers.
- Bad example: "Pianono has 0 stock." Good example: "Pianono is fully stocked out — you lost every sale attempted today."
- Bad example: "Net profit is ₱109." Good example: "₱109 net profit on ₱1,050 production cost means you're barely breaking even — one bad day wipes this out."
- Be brutally honest. If the business is losing money, say it clearly.
- Mention specific product names and peso amounts only to support your insight.
- Max 3 bullets per section. Each bullet max 15 words.
- Use this EXACT format, no deviations:

Biggest Risk
- [what will hurt the business most TODAY if ignored]
- [second risk if critical]

Root Cause
- [WHY is this happening — low sales? overproduction? expiry mismanagement?]
- [another cause if relevant]

Fix It Tomorrow
- [one specific production or pricing action for tomorrow]
- [one waste or expiry action]

Bottom Line
- [one sentence verdict on today's business health]
- [one forward-looking motivational point specific to today's numbers]

--- TODAY'S DATA: ${report.reportDate} ---

FINANCIALS:
Revenue ₱${fin.totalRevenue.toStringAsFixed(2)} | COGS ₱${fin.costOfGoodsSold.toStringAsFixed(2)} | Production Cost ₱${fin.productionExpenses.toStringAsFixed(2)} | Gross Profit ₱${fin.grossProfit.toStringAsFixed(2)} | Net Profit ₱${fin.netProfit.toStringAsFixed(2)} (${fin.netMarginPercent.toStringAsFixed(1)}%) | ${fin.transactionCount} transactions | ${fin.itemsUnitsSold} units sold

STOCKOUTS (${report.reorderAlerts.length} items at zero/critical stock):
$reorderList

EXPIRY RISKS (${report.expiryRisks.length} items — potential loss):
$expiryList

SLOW MOVERS (selling poorly today):
$slowList

PRICING WATCH (observe only, do NOT raise yet):
$pricingList

PRODUCTION REC: ${rec.recommendation} — ${rec.reasoning}
''';
}

static Future<String> askFollowUp({
  required DailyReport report,
  required List<Map<String, String>> chatHistory,
  required String question,
}) async {
  final fin = report.financialSummary; 
  final historyText = chatHistory
      .map((m) => '${m['role'] == 'user' ? 'Owner' : 'Analyst'}: ${m['text']}')
      .join('\n\n');

final prompt = '''
You are a ruthless but helpful business analyst for RenJoy Bakery.
The owner is asking about their report for ${report.reportDate}.

STRICT RULES:
- Answer conversationally in 3–5 sentences. No bullet points, no headers.
- Be specific — name exact products, quantities, and peso amounts from the report.
- Do NOT summarize. Give the full reasoning behind your recommendation.
- If the owner asks what to lessen, name the specific slow movers and explain why each one.
- If the owner asks what to focus on, name the specific stocked-out items and explain the opportunity cost.
- Ground every answer in the actual numbers. Never be vague.
- If unrelated to bakery/report, redirect in one sentence.
- Never recommend immediate price increases on pricing watch items.
KEY NUMBERS FOR CONTEXT:
Revenue ₱${fin.totalRevenue.toStringAsFixed(2)} | Net Profit ₱${fin.netProfit.toStringAsFixed(2)} | ${fin.transactionCount} transactions | ${fin.itemsUnitsSold} units sold
Stockouts: ${report.reorderAlerts.length} items | Expiry risks: ${report.expiryRisks.length} items

CONVERSATION SO FAR:
$historyText

Owner's question: $question

Answer (bullets only, real insight):''';
  return await _callWithRetry(prompt);
}
}

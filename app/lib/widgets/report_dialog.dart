import 'package:flutter/material.dart';

const reportReasons = {
  'harassment': 'Harassment',
  'inappropriate': 'Inappropriate content',
  'safety': 'I felt unsafe',
  'spam': 'Spam',
  'impersonation': 'Impersonation',
  'other': 'Something else',
};

/// Returns (reason, details) or null if cancelled.
Future<(String, String)?> showReportDialog(BuildContext context) {
  return showDialog<(String, String)?>(
    context: context,
    builder: (ctx) {
      var reason = 'inappropriate';
      final details = TextEditingController();
      return StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Report'),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Reports are confidential. If you are in danger, contact local emergency services first.'),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in reportReasons.entries)
                  ChoiceChip(label: Text(e.value), selected: reason == e.key, onSelected: (_) => setState(() => reason = e.key)),
              ]),
              const SizedBox(height: 12),
              TextField(controller: details, maxLength: 1000, maxLines: 3, decoration: const InputDecoration(hintText: 'Anything else we should know? (optional)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, (reason, details.text.trim())), child: const Text('Send report')),
          ],
        ),
      );
    },
  );
}

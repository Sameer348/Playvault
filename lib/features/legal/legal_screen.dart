import 'package:flutter/material.dart';

import '../../app/theme.dart';
import 'legal_content.dart';

/// Full-page reader for the privacy policy or the terms of service.
class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.doc});
  final LegalDoc doc;

  static Route<void> route(LegalDoc doc) =>
      MaterialPageRoute(builder: (_) => LegalScreen(doc: doc));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final body = TextStyle(
      color: AppColors.textMuted,
      fontSize: 15,
      height: 1.55,
    );
    return Scaffold(
      appBar: AppBar(title: Text(doc.title)),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                Space.lg,
                Space.sm,
                Space.lg,
                Space.xxl,
              ),
              children: [
                Text(
                  'Last updated: $kLegalUpdated',
                  style: t.bodySmall?.copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: Space.lg),
                Container(
                  padding: const EdgeInsets.all(Space.lg),
                  decoration: BoxDecoration(
                    color: AppColors.emerald.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: Border.all(
                      color: AppColors.emerald.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.verified_user_outlined,
                        color: AppColors.emerald,
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Text(
                          doc.summary,
                          style: TextStyle(
                            color: AppColors.text,
                            fontSize: 15,
                            height: 1.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                for (final s in doc.sections) ...[
                  if (s.heading.isNotEmpty) ...[
                    const SizedBox(height: Space.xl),
                    Semantics(
                      header: true,
                      child: Text(s.heading, style: t.titleMedium),
                    ),
                  ],
                  for (final p in s.paragraphs) ...[
                    const SizedBox(height: Space.sm),
                    SelectableText(p, style: body),
                  ],
                  for (final b in s.bullets)
                    Padding(
                      padding: const EdgeInsets.only(top: Space.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(top: 8, right: Space.md),
                            child: CircleAvatar(
                              radius: 3,
                              backgroundColor: AppColors.gold,
                            ),
                          ),
                          Expanded(child: Text(b, style: body)),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

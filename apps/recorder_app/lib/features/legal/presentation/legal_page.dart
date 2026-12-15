import 'package:flutter/material.dart';
import 'package:rec_ui/rec_ui.dart';

import '../../../l10n/strings_ext.dart';
import '../domain/legal_document.dart';

/// 隐私政策 / 用户协议。两份文档共用一套排版，只是内容不同。
///
/// 放在 App 内而不是打开网页：机场、电梯、仓库里经常没网，
/// 而审核要求订阅页能随时读到这两份文本。
class LegalPage extends StatelessWidget {
  const LegalPage({super.key, required this.document});

  final LegalDocument document;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final c = context.colors;
    final (title, sections) = switch (document) {
      LegalDocument.privacy => (s.legalPrivacy, s.privacySections),
      LegalDocument.terms => (s.legalTerms, s.termsSections),
    };
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
        children: [
          RecPageBody(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: AppSpacing.md),
                for (final section in sections) ...[
                  Text(section.title, style: AppTextStyles.subtitle),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    section.body,
                    style: AppTextStyles.body.copyWith(
                      color: c.textSecondary,
                      height: 1.7,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
                Text(
                  s.legalFooter,
                  style: AppTextStyles.caption.copyWith(color: c.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

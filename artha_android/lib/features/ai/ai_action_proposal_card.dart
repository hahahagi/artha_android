import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/ai/ai_action_proposal.dart';

class AiActionProposalCard extends StatefulWidget {
  const AiActionProposalCard({
    super.key,
    required this.messageId,
    required this.proposal,
    required this.status,
    this.executionResult,
    required this.onConfirm,
    required this.onCancel,
  });

  final int messageId;
  final AiActionProposal proposal;
  final String status;
  final String? executionResult;
  final Future<void> Function() onConfirm;
  final Future<void> Function() onCancel;

  @override
  State<AiActionProposalCard> createState() => _AiActionProposalCardState();
}

class _AiActionProposalCardState extends State<AiActionProposalCard> {
  bool _isSubmitting = false;

  Future<void> _handleConfirm() async {
    if (_isSubmitting || widget.status != 'pending') return;
    setState(() => _isSubmitting = true);
    try {
      await widget.onConfirm();
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _handleCancel() async {
    if (_isSubmitting || widget.status != 'pending') return;
    setState(() => _isSubmitting = true);
    try {
      await widget.onCancel();
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  String _domainLabel(AiActionDomain domain) {
    return switch (domain) {
      AiActionDomain.transaction => 'Transaksi',
      AiActionDomain.budget => 'Budget',
      AiActionDomain.wallet => 'Dompet',
      AiActionDomain.debt => 'Utang',
      AiActionDomain.recurring => 'Rutin',
      AiActionDomain.report => 'Laporan',
    };
  }

  Color _valueColor(String? semanticTone, ArthaColors tokens) {
    return switch (semanticTone) {
      'income' => tokens.income,
      'expense' || 'destructive' => tokens.expense,
      'warning' => tokens.warning,
      'transfer' => tokens.transfer,
      _ => tokens.textPrimary,
    };
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final proposal = widget.proposal;
    final isPending = widget.status == 'pending';
    final isDestructive = proposal.isDestructive;

    final badgeBg =
        isDestructive ? tokens.expenseContainer : tokens.subtle;
    final badgeFg =
        isDestructive ? tokens.expense : tokens.textSecondary;

    final borderColor =
        isPending ? tokens.borderStrong : tokens.borderSubtle;

    return Container(
      key: Key('ai_proposal_card_${widget.messageId}'),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 3,
                ),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  _domainLabel(proposal.domain),
                  style: textTheme.labelSmall?.copyWith(
                    color: badgeFg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                proposal.title,
                style: textTheme.titleSmall?.copyWith(
                  color: tokens.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          if (proposal.previewFields.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: tokens.subtle,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < proposal.previewFields.length; i++) ...[
                    if (i > 0) const SizedBox(height: 6),
                    _PreviewFieldRow(
                      field: proposal.previewFields[i],
                      valueColor: _valueColor(
                        proposal.previewFields[i].semanticTone,
                        tokens,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: KeyedSubtree(
              key: ValueKey<String>(widget.status),
              child: _buildFooter(tokens, textTheme, isDestructive),
            ),
          ),
        ],
      ),
    );
  }

  String _confirmLabel(AiActionProposal proposal) {
    if (proposal.isDestructive) {
      final op = proposal.operation.toLowerCase();
      final title = proposal.title.toLowerCase();
      if (op.contains('archive') || title.contains('arsip')) {
        return 'Ya, Arsipkan';
      }
      return 'Ya, Hapus';
    }
    return 'Ya, Simpan';
  }

  Widget _buildFooter(
    ArthaColors tokens,
    TextTheme textTheme,
    bool isDestructive,
  ) {
    switch (widget.status) {
      case 'pending':
        final confirmBg =
            isDestructive ? tokens.coral : tokens.actionPrimary;
        final confirmFg =
            isDestructive ? tokens.onAccent : tokens.actionOnPrimary;
        return Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton(
              key: Key('ai_proposal_cancel_${widget.messageId}'),
              onPressed: _isSubmitting ? null : _handleCancel,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(84, 44),
                foregroundColor: tokens.textSecondary,
                side: BorderSide(color: tokens.borderSubtle),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text('Batal'),
            ),
            FilledButton(
              key: Key('ai_proposal_confirm_${widget.messageId}'),
              onPressed: _isSubmitting ? null : _handleConfirm,
              style: FilledButton.styleFrom(
                minimumSize: const Size(124, 44),
                backgroundColor: confirmBg,
                foregroundColor: confirmFg,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: _isSubmitting
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: confirmFg,
                      ),
                    )
                  : Text(_confirmLabel(widget.proposal)),
            ),
          ],
        );
      case 'executed':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: tokens.incomeContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(
                Icons.check_circle_rounded,
                size: 18,
                color: tokens.income,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tersimpan',
                      style: textTheme.labelMedium?.copyWith(
                        color: tokens.income,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if ((widget.executionResult ?? '').trim().isNotEmpty)
                      Text(
                        widget.executionResult!.trim(),
                        style: textTheme.labelSmall?.copyWith(
                          color: tokens.income,
                          fontFeatures: amountFontFeatures,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      case 'cancelled':
        return Text(
          'Dibatalkan',
          style: textTheme.labelMedium?.copyWith(
            color: tokens.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        );
      case 'failed':
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: tokens.expenseContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.warning_rounded,
                size: 18,
                color: tokens.expense,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  (widget.executionResult ?? '').trim().isNotEmpty
                      ? widget.executionResult!.trim()
                      : 'Aksi nggak berhasil dijalankan.',
                  style: textTheme.labelMedium?.copyWith(
                    color: tokens.expense,
                    fontWeight: FontWeight.w600,
                    fontFeatures: amountFontFeatures,
                  ),
                ),
              ),
            ],
          ),
        );
      default:
        return Text(
          widget.status,
          style: textTheme.labelMedium?.copyWith(color: tokens.textSecondary),
        );
    }
  }
}

class _PreviewFieldRow extends StatelessWidget {
  const _PreviewFieldRow({
    required this.field,
    required this.valueColor,
  });

  final AiPreviewField field;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final isAmount =
        field.label.toLowerCase().contains('nominal') ||
        field.value.contains('Rp');

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            field.label,
            style: textTheme.labelSmall?.copyWith(
              color: tokens.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 3,
          child: Text(
            field.value,
            textAlign: TextAlign.end,
            style: (isAmount ? textTheme.bodyMedium : textTheme.labelMedium)
                ?.copyWith(
                  color: valueColor,
                  fontWeight: FontWeight.w700,
                  fontFeatures: amountFontFeatures,
                ),
          ),
        ),
      ],
    );
  }
}

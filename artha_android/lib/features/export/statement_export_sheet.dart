import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/widgets/artha_toast.dart';
import '../../data/database/daos/wallet_dao.dart';
import '../../data/export/csv_statement_exporter.dart';
import '../../data/export/pdf_statement_exporter.dart';
import '../../data/export/statement_export_models.dart';
import '../../data/export/xlsx_statement_exporter.dart';
import '../../domain/services/financial_insight_service.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';

enum StatementExportFormat { pdf, xlsx, csv }

enum _PeriodPreset { thisMonth, lastMonth, threeMonths, custom }

typedef StatementExportCallback = Future<bool> Function(
  StatementFilter filter,
  StatementExportFormat format,
);

Future<void> showStatementExportSheet(
  BuildContext context, {
  DateTime? initialMonth,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => StatementExportSheet(initialMonth: initialMonth),
  );
}

class StatementExportSheet extends ConsumerStatefulWidget {
  final DateTime? initialMonth;
  final StatementExportCallback? onExport;

  const StatementExportSheet({
    super.key,
    this.initialMonth,
    this.onExport,
  });

  @override
  ConsumerState<StatementExportSheet> createState() =>
      _StatementExportSheetState();
}

class _StatementExportSheetState extends ConsumerState<StatementExportSheet> {
  static const List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  late DateTime _anchorMonth;
  late DateTime _startDate;
  late DateTime _endDate;
  _PeriodPreset _preset = _PeriodPreset.thisMonth;
  final Set<int> _selectedWalletIds = <int>{};
  StatementExportFormat _format = StatementExportFormat.pdf;
  bool _isExporting = false;
  bool _isPickerOpen = false;

  @override
  void initState() {
    super.initState();
    final refDate = widget.initialMonth ?? DateTime.now();
    _anchorMonth = DateTime(refDate.year, refDate.month, 1);
    _applyPreset(_PeriodPreset.thisMonth, rebuild: false);
  }

  void _applyPreset(_PeriodPreset preset, {bool rebuild = true}) {
    final DateTime start;
    final DateTime end;
    switch (preset) {
      case _PeriodPreset.thisMonth:
        start = DateTime(_anchorMonth.year, _anchorMonth.month, 1);
        end = DateTime(_anchorMonth.year, _anchorMonth.month + 1, 0);
        break;
      case _PeriodPreset.lastMonth:
        start = DateTime(_anchorMonth.year, _anchorMonth.month - 1, 1);
        end = DateTime(_anchorMonth.year, _anchorMonth.month, 0);
        break;
      case _PeriodPreset.threeMonths:
        start = DateTime(_anchorMonth.year, _anchorMonth.month - 2, 1);
        end = DateTime(_anchorMonth.year, _anchorMonth.month + 1, 0);
        break;
      case _PeriodPreset.custom:
        start = _startDate;
        end = _endDate;
        break;
    }

    if (rebuild) {
      setState(() {
        _preset = preset;
        _startDate = start;
        _endDate = end;
      });
    } else {
      _preset = preset;
      _startDate = start;
      _endDate = end;
    }
  }

  Future<void> _pickDateRange() async {
    if (_isPickerOpen || _isExporting) return;
    _isPickerOpen = true;
    DateTimeRange? picked;
    try {
      final now = DateTime.now();
      final lastDate = DateTime(
        now.year > _endDate.year ? now.year + 1 : _endDate.year + 1,
        12,
        31,
      );
      picked = await showDateRangePicker(
        context: context,
        initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
        firstDate: DateTime(2000, 1, 1),
        lastDate: lastDate,
      );
    } finally {
      _isPickerOpen = false;
    }

    if (picked == null || !mounted) return;
    setState(() {
      _preset = _PeriodPreset.custom;
      _startDate = picked!.start;
      _endDate = picked.end;
    });
  }

  Future<void> _handleExport() async {
    if (_isExporting) return;
    setState(() => _isExporting = true);

    final filter = StatementFilter(
      startDate: _startDate,
      endDate: _endDate,
      walletIds: Set<int>.from(_selectedWalletIds),
    );
    final selectedFormat = _format;

    try {
      final bool saved;
      if (widget.onExport != null) {
        saved = await widget.onExport!(filter, selectedFormat);
      } else {
        saved = await _defaultExport(filter, selectedFormat);
      }

      if (!mounted) return;
      if (saved) {
        final label = switch (selectedFormat) {
          StatementExportFormat.pdf => 'PDF',
          StatementExportFormat.xlsx => 'Excel',
          StatementExportFormat.csv => 'CSV',
        };
        showArthaToast(
          context,
          'Laporan mutasi $label berhasil disimpan.',
          type: ArthaToastType.success,
        );
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        }
      } else {
        showArthaToast(
          context,
          'Ekspor mutasi dibatalkan.',
          type: ArthaToastType.info,
        );
      }
    } catch (e) {
      if (!mounted) return;
      showArthaToast(
        context,
        'Gagal mengekspor mutasi: ${formatUserError(e)}',
        type: ArthaToastType.error,
      );
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  Future<bool> _defaultExport(
    StatementFilter filter,
    StatementExportFormat format,
  ) async {
    final db = ref.read(appDatabaseProvider);
    final baseReport = await db.transactionDao.getStatementReport(filter);
    final StatementReportData report;
    if (format == StatementExportFormat.csv) {
      report = baseReport;
    } else {
      final insight = await FinancialInsightService(db)
          .computeStatementInsight(filter);
      StatementAiSummary? aiSummary;
      final monthKey = filter.fullCalendarMonthKey;
      if (monthKey != null) {
        final stored = await db.aiDao.getMonthlyInsight(monthKey);
        if (stored != null) {
          aiSummary = StatementAiSummary(
            summaryText: stored.summaryText,
            providerLabel: stored.providerLabel,
            generatedAt: DateTime.fromMillisecondsSinceEpoch(
              stored.generatedAt,
            ),
            isStale: stored.dataFingerprint != insight.dataFingerprint,
          );
        }
      }
      report = baseReport.copyWith(insight: insight, aiSummary: aiSummary);
    }
    final ext = switch (format) {
      StatementExportFormat.pdf => 'pdf',
      StatementExportFormat.xlsx => 'xlsx',
      StatementExportFormat.csv => 'csv',
    };
    final fileName = formatStatementFileName(filter, ext);

    final Uint8List bytes;
    switch (format) {
      case StatementExportFormat.pdf:
        bytes = await const PdfStatementExporter().generate(report);
        break;
      case StatementExportFormat.xlsx:
        bytes = const XlsxStatementExporter().generate(report);
        break;
      case StatementExportFormat.csv:
        final csv = const CsvStatementExporter().generate(report);
        bytes = Uint8List.fromList(utf8.encode(csv));
        break;
    }

    final savedLocation = await FilePicker.saveFile(
      dialogTitle: 'Simpan Laporan Mutasi Artha',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: [ext],
      bytes: bytes,
    );
    return savedLocation != null && savedLocation.isNotEmpty;
  }

  String _formatDateLabel(DateTime dt) {
    final day = dt.day.toString().padLeft(2, '0');
    return '$day ${_months[dt.month - 1]} ${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final wallets =
        ref.watch(activeWalletsProvider).value ?? const <WalletWithBalance>[];
    final dateRangeText =
        '${_formatDateLabel(_startDate)} - ${_formatDateLabel(_endDate)}';
    final ctaLabel = _isExporting
        ? 'Mengekspor...'
        : switch (_format) {
            StatementExportFormat.pdf => 'Ekspor PDF',
            StatementExportFormat.xlsx => 'Ekspor Excel',
            StatementExportFormat.csv => 'Ekspor CSV',
          };

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.9,
      ),
      decoration: BoxDecoration(
        color: tokens.canvas,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            10,
            16,
            MediaQuery.viewInsetsOf(context).bottom + 16,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 32,
                    height: 4,
                    decoration: BoxDecoration(
                      color: tokens.borderStrong.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Ekspor Mutasi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleMedium?.copyWith(fontSize: 18),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tutup',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: tokens.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text('Periode', style: textTheme.labelMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildPeriodChip(
                      key: const Key('export_preset_this_month'),
                      label: 'Bulan Ini',
                      selected: _preset == _PeriodPreset.thisMonth,
                      onTap: () => _applyPreset(_PeriodPreset.thisMonth),
                    ),
                    _buildPeriodChip(
                      key: const Key('export_preset_last_month'),
                      label: 'Bulan Lalu',
                      selected: _preset == _PeriodPreset.lastMonth,
                      onTap: () => _applyPreset(_PeriodPreset.lastMonth),
                    ),
                    _buildPeriodChip(
                      key: const Key('export_preset_three_months'),
                      label: '3 Bulan',
                      selected: _preset == _PeriodPreset.threeMonths,
                      onTap: () => _applyPreset(_PeriodPreset.threeMonths),
                    ),
                    _buildPeriodChip(
                      key: const Key('export_preset_custom'),
                      label: 'Pilih Tanggal',
                      selected: _preset == _PeriodPreset.custom,
                      onTap: _pickDateRange,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Material(
                  color: tokens.input,
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    key: const Key('export_date_range_row'),
                    borderRadius: BorderRadius.circular(16),
                    onTap: _pickDateRange,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.calendar_today_rounded,
                              size: 18,
                              color: tokens.textSecondary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                dateRangeText,
                                style: textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w500,
                                  fontFeatures: amountFontFeatures,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: tokens.textSecondary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Dompet', style: textTheme.labelMedium),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildWalletChip(
                      key: const Key('export_wallet_all'),
                      label: 'Semua',
                      selected: _selectedWalletIds.isEmpty,
                      onTap: () => setState(() => _selectedWalletIds.clear()),
                    ),
                    for (final item in wallets)
                      _buildWalletChip(
                        key: Key('export_wallet_${item.wallet.id}'),
                        label: item.wallet.name,
                        selected: _selectedWalletIds.contains(item.wallet.id),
                        onTap: () {
                          setState(() {
                            if (_selectedWalletIds.contains(item.wallet.id)) {
                              _selectedWalletIds.remove(item.wallet.id);
                            } else {
                              _selectedWalletIds.add(item.wallet.id);
                            }
                          });
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('Format', style: textTheme.labelMedium),
                const SizedBox(height: 8),
                _FormatSegmentedControl(
                  selected: _format,
                  onChanged: (next) => setState(() => _format = next),
                ),
                const SizedBox(height: 20),
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    key: const Key('export_submit_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.actionPrimary,
                      foregroundColor: tokens.actionOnPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    onPressed: _isExporting ? null : _handleExport,
                    child: Text(
                      ctaLabel,
                      style: textTheme.titleSmall?.copyWith(
                        color: tokens.actionOnPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPeriodChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    return ChoiceChip(
      key: key,
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      backgroundColor: tokens.subtle,
      selectedColor: tokens.actionPrimary,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
      ),
      labelStyle: textTheme.labelMedium?.copyWith(
        color: selected ? tokens.actionOnPrimary : tokens.textPrimary,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
      onSelected: (_) => onTap(),
    );
  }

  Widget _buildWalletChip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    return ChoiceChip(
      key: key,
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      selected: selected,
      showCheckmark: false,
      backgroundColor: tokens.subtle,
      selectedColor: tokens.mustard,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
      ),
      labelStyle: textTheme.labelMedium?.copyWith(
        color: selected ? tokens.onAccent : tokens.textPrimary,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _FormatSegmentedControl extends StatelessWidget {
  final StatementExportFormat selected;
  final ValueChanged<StatementExportFormat> onChanged;

  const _FormatSegmentedControl({
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.input,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          Expanded(
            child: _SegmentOption(
              key: const Key('export_format_pdf'),
              label: 'PDF',
              selected: selected == StatementExportFormat.pdf,
              onTap: () => onChanged(StatementExportFormat.pdf),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SegmentOption(
              key: const Key('export_format_xlsx'),
              label: 'Excel',
              selected: selected == StatementExportFormat.xlsx,
              onTap: () => onChanged(StatementExportFormat.xlsx),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _SegmentOption(
              key: const Key('export_format_csv'),
              label: 'CSV',
              selected: selected == StatementExportFormat.csv,
              onTap: () => onChanged(StatementExportFormat.csv),
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentOption({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    return Material(
      color: selected ? tokens.actionPrimary : Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: textTheme.labelMedium?.copyWith(
                    color: selected
                        ? tokens.actionOnPrimary
                        : tokens.textPrimary,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

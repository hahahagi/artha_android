import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/artha_error.dart';
import '../../core/utils/currency_formatter.dart';
import '../../core/widgets/artha_toast.dart';
import '../../core/widgets/artha_widgets.dart';
import '../../data/database/app_database.dart';
import '../../data/database/daos/wallet_dao.dart';
import '../../domain/services/recurring_scheduler_service.dart';
import '../../providers/automation_providers.dart';
import '../../providers/dashboard_providers.dart';
import '../../providers/database_providers.dart';

Future<void> showRecurringRuleFormSheet(
  BuildContext context, {
  RecurringRule? existing,
  DateTime? referenceDate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => RecurringRuleFormSheet(
      existing: existing,
      referenceDate: referenceDate,
    ),
  );
}

class RecurringRuleFormSheet extends ConsumerStatefulWidget {
  final RecurringRule? existing;
  final DateTime? referenceDate;

  const RecurringRuleFormSheet({
    super.key,
    this.existing,
    this.referenceDate,
  });

  @override
  ConsumerState<RecurringRuleFormSheet> createState() =>
      _RecurringRuleFormSheetState();
}

class _RecurringRuleFormSheetState
    extends ConsumerState<RecurringRuleFormSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _dayController;

  late String _type;
  late bool _autoPost;
  int? _walletId;
  int? _categoryId;
  String? _errorMessage;
  bool _isSaving = false;

  bool get _isEditing => widget.existing != null;
  DateTime get _now => widget.referenceDate ?? DateTime.now();

  void _onDayChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _type = existing.type;
      _autoPost = existing.autoPost;
      _walletId = existing.walletId;
      _categoryId = existing.categoryId;
      _titleController = TextEditingController(text: existing.title);
      _amountController = TextEditingController(
        text: formatRupiah(existing.amount, withSymbol: false),
      );
      _dayController = TextEditingController(text: '${existing.dayOfMonth}');
    } else {
      _type = 'expense';
      _autoPost = false;
      _titleController = TextEditingController();
      _amountController = TextEditingController();
      _dayController = TextEditingController(text: '${_now.day}');
    }
    _dayController.addListener(_onDayChanged);
  }

  @override
  void dispose() {
    _dayController.removeListener(_onDayChanged);
    _titleController.dispose();
    _amountController.dispose();
    _dayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final wallets =
        ref.watch(activeWalletsProvider).value ?? const <WalletWithBalance>[];
    final categories =
        ref
            .watch(
              _type == 'income'
                  ? activeIncomeCategoriesProvider
                  : activeExpenseCategoriesProvider,
            )
            .value ??
        const <Category>[];

    _ensureDefaults(wallets, categories);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.94,
      ),
      decoration: BoxDecoration(
        color: tokens.canvas,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 10,
            bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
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
                      color: tokens.borderStrong,
                      borderRadius: BorderRadius.circular(2),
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
                          _isEditing
                              ? 'Edit Transaksi Rutin'
                              : 'Tambah Transaksi Rutin',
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
                _TwoOptionSegmented(
                  leftValue: 'expense',
                  leftLabel: 'Pengeluaran',
                  rightValue: 'income',
                  rightLabel: 'Pemasukan',
                  selectedValue: _type,
                  onChanged: (next) {
                    setState(() {
                      _type = next;
                      _categoryId = null;
                      _errorMessage = null;
                    });
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('recurring_title_field'),
                  controller: _titleController,
                  textInputAction: TextInputAction.next,
                  decoration: InputDecoration(
                    labelText: 'Nama Jadwal',
                    hintText: 'Contoh: Gaji Bulanan, Internet Rumah',
                    filled: true,
                    fillColor: tokens.card,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: tokens.borderSubtle),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(color: tokens.borderSubtle),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  height: 76,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: tokens.card,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: tokens.borderStrong, width: 1.5),
                  ),
                  alignment: Alignment.centerLeft,
                  child: Row(
                    children: [
                      Text(
                        'Rp',
                        style: textTheme.titleMedium?.copyWith(
                          fontSize: 20,
                          color: tokens.textSecondary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const Key('recurring_amount_field'),
                          controller: _amountController,
                          keyboardType: TextInputType.number,
                          inputFormatters: const [RupiahInputFormatter()],
                          style: textTheme.displaySmall?.copyWith(
                            fontSize: 34,
                            height: 40 / 34,
                            fontFeatures: amountFontFeatures,
                          ),
                          decoration: InputDecoration(
                            hintText: '0',
                            hintStyle: textTheme.displaySmall?.copyWith(
                              fontSize: 34,
                              color: tokens.textSecondary.withValues(alpha: 0.45),
                            ),
                            border: InputBorder.none,
                            isDense: true,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text('Setiap Tanggal (1-31)', style: textTheme.labelMedium),
                const SizedBox(height: 6),
                Row(
                  children: [
                    _StepCircleButton(
                      icon: Icons.remove_rounded,
                      tooltip: 'Kurangi tanggal',
                      onTap: () => _adjustDay(-1),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: tokens.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: tokens.borderSubtle),
                        ),
                        alignment: Alignment.center,
                        child: TextField(
                          key: const Key('recurring_day_field'),
                          controller: _dayController,
                          textAlign: TextAlign.center,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(2),
                          ],
                          style: textTheme.titleMedium?.copyWith(
                            fontFeatures: amountFontFeatures,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            isDense: true,
                            hintText: '1-31',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StepCircleButton(
                      icon: Icons.add_rounded,
                      tooltip: 'Tambah tanggal',
                      onTap: () => _adjustDay(1),
                    ),
                  ],
                ),
                if (_buildStartHint() case final startHint?) ...[
                  const SizedBox(height: 6),
                  Text(
                    startHint,
                    key: const Key('recurring_start_hint'),
                    style: textTheme.bodySmall?.copyWith(
                      color: tokens.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Text('Dompet', style: textTheme.labelMedium),
                const SizedBox(height: 6),
                if (wallets.isEmpty)
                  Text(
                    'Belum ada dompet aktif. Tambahkan di tab Dompet.',
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.expense,
                    ),
                  )
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: wallets.map((item) {
                        final isSelected = item.wallet.id == _walletId;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: WalletBalanceChipLabel(
                              name: item.wallet.name,
                              balance: item.currentBalance,
                              isArchived: item.wallet.isArchived,
                              textColor: isSelected
                                  ? tokens.onAccent
                                  : tokens.textPrimary,
                            ),
                            selected: isSelected,
                            showCheckmark: false,
                            backgroundColor: tokens.subtle,
                            selectedColor: tokens.mustard,
                            side: BorderSide.none,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(999),
                            ),
                            onSelected: (_) {
                              setState(() {
                                _walletId = item.wallet.id;
                                _errorMessage = null;
                              });
                            },
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                const SizedBox(height: 12),
                Text('Kategori', style: textTheme.labelMedium),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: categories.map((cat) {
                    final isSelected = cat.id == _categoryId;
                    return ChoiceChip(
                      label: Text(cat.name),
                      selected: isSelected,
                      showCheckmark: false,
                      backgroundColor: tokens.subtle,
                      selectedColor: tokens.coral,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      labelStyle: textTheme.labelMedium?.copyWith(
                        color: isSelected
                            ? tokens.onAccent
                            : tokens.textPrimary,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                      onSelected: (_) {
                        setState(() {
                          _categoryId = cat.id;
                          _errorMessage = null;
                        });
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Text('Mode Eksekusi', style: textTheme.labelMedium),
                const SizedBox(height: 6),
                _TwoOptionSegmented(
                  leftValue: 'verify',
                  leftLabel: 'Verifikasi dulu',
                  rightValue: 'auto',
                  rightLabel: 'Catat otomatis',
                  selectedValue: _autoPost ? 'auto' : 'verify',
                  onChanged: (next) {
                    setState(() => _autoPost = next == 'auto');
                  },
                ),
                if (_errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorMessage!,
                    style: textTheme.labelMedium?.copyWith(
                      color: tokens.expense,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    key: const Key('recurring_save_button'),
                    style: FilledButton.styleFrom(
                      backgroundColor: tokens.actionPrimary,
                      foregroundColor: tokens.actionOnPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    onPressed: _isSaving ? null : _submit,
                    child: Text(
                      _isSaving
                          ? 'Menyimpan...'
                          : (_isEditing ? 'Simpan Perubahan' : 'Simpan Jadwal'),
                      style: textTheme.titleSmall?.copyWith(
                        color: tokens.actionOnPrimary,
                      ),
                    ),
                  ),
                ),
                if (_isEditing) ...[
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: _isSaving ? null : _delete,
                    style: TextButton.styleFrom(
                      foregroundColor: tokens.expense,
                    ),
                    child: const Text('Hapus Jadwal'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _ensureDefaults(
    List<WalletWithBalance> wallets,
    List<Category> categories,
  ) {
    if (wallets.isNotEmpty) {
      final walletIds = wallets.map((w) => w.wallet.id).toSet();
      if (_walletId == null || !walletIds.contains(_walletId)) {
        _walletId = wallets.first.wallet.id;
      }
    }
    if (categories.isNotEmpty) {
      final catIds = categories.map((c) => c.id).toSet();
      if (_categoryId == null || !catIds.contains(_categoryId)) {
        _categoryId = categories.first.id;
      }
    }
  }

  String? _buildStartHint() {
    if (_isEditing) return null;
    final day = int.tryParse(_dayController.text.trim());
    if (day == null || day < 1 || day > 31) return null;
    final now = _now;
    if (day < now.day) {
      final nextMonth = DateTime(now.year, now.month + 1, 1);
      final effectiveDay = min(
        day,
        RecurringSchedulerService.daysInMonth(nextMonth.year, nextMonth.month),
      );
      const monthLabels = [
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
      return 'Mulai aktif bulan depan ($effectiveDay ${monthLabels[nextMonth.month - 1]})';
    }
    return 'Mulai aktif bulan ini (tgl $day)';
  }

  void _adjustDay(int delta) {
    final current = int.tryParse(_dayController.text.trim()) ?? 1;
    final next = (current + delta).clamp(1, 31);
    _dayController.text = '$next';
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _errorMessage = 'Nama jadwal wajib diisi.');
      return;
    }
    final amount = parseRupiahInput(_amountController.text);
    if (amount <= 0) {
      setState(() => _errorMessage = 'Nominal harus lebih dari Rp 0.');
      return;
    }
    final day = int.tryParse(_dayController.text.trim());
    if (day == null || day < 1 || day > 31) {
      setState(() => _errorMessage = 'Tanggal harus antara 1 sampai 31.');
      return;
    }
    final walletId = _walletId;
    if (walletId == null) {
      setState(() => _errorMessage = 'Pilih dompet terlebih dahulu.');
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final db = ref.read(appDatabaseProvider);
    final bridge = ref.read(notificationBridgeServiceProvider);
    try {
      if (_isEditing) {
        await db.recurringDao.updateRule(
          widget.existing!.id,
          title: title,
          type: _type,
          amount: amount,
          walletId: walletId,
          categoryId: _categoryId,
          dayOfMonth: day,
          isActive: widget.existing!.isActive,
          autoPost: _autoPost,
        );
      } else {
        await db.recurringDao.createRule(
          title: title,
          type: _type,
          amount: amount,
          walletId: walletId,
          categoryId: _categoryId,
          dayOfMonth: day,
          autoPost: _autoPost,
          lastTriggeredPeriod:
              RecurringSchedulerService.initialLastTriggeredPeriod(
                dayOfMonth: day,
                now: _now,
              ),
        );
      }
      unawaited(syncRecurringAlarmsSafely(db, bridge));
      if (!mounted) return;
      showArthaToast(
        context,
        _isEditing
            ? 'Jadwal rutin diperbarui.'
            : 'Jadwal rutin berhasil ditambahkan.',
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = formatUserError(e);
        _isSaving = false;
      });
    }
  }

  Future<void> _delete() async {
    if (_isSaving || !_isEditing) return;
    setState(() => _isSaving = true);
    final db = ref.read(appDatabaseProvider);
    final bridge = ref.read(notificationBridgeServiceProvider);
    try {
      await db.recurringDao.deleteRule(
        widget.existing!.id,
      );
      unawaited(syncRecurringAlarmsSafely(db, bridge));
      if (!mounted) return;
      showArthaToast(context, 'Jadwal rutin dihapus.');
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = formatUserError(e);
        _isSaving = false;
      });
    }
  }
}

class _TwoOptionSegmented extends StatelessWidget {
  final String leftValue;
  final String leftLabel;
  final String rightValue;
  final String rightLabel;
  final String selectedValue;
  final ValueChanged<String> onChanged;

  const _TwoOptionSegmented({
    required this.leftValue,
    required this.leftLabel,
    required this.rightValue,
    required this.rightLabel,
    required this.selectedValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;

    Widget buildTab(String value, String label) {
      final isActive = selectedValue == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: isActive ? tokens.actionPrimary : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: textTheme.labelMedium?.copyWith(
                  color: isActive
                      ? tokens.actionOnPrimary
                      : tokens.textSecondary,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tokens.input,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          buildTab(leftValue, leftLabel),
          const SizedBox(width: 4),
          buildTab(rightValue, rightLabel),
        ],
      ),
    );
  }
}

class _StepCircleButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _StepCircleButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    return Material(
      color: tokens.subtle,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Icon(icon, size: 20, color: tokens.textPrimary),
          ),
        ),
      ),
    );
  }
}

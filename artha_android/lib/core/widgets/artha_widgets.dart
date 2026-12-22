import 'package:flutter/material.dart';

import '../../data/database/daos/transaction_dao.dart';
import '../theme/app_theme.dart';
import '../utils/currency_formatter.dart';

Color parseHexColor(String hex, {Color fallback = const Color(0xFF34796B)}) {
  final cleaned = hex.replaceFirst('#', '').trim();
  if (cleaned.length == 6) {
    final value = int.tryParse('FF$cleaned', radix: 16);
    if (value != null) return Color(value);
  } else if (cleaned.length == 8) {
    final value = int.tryParse(cleaned, radix: 16);
    if (value != null) return Color(value);
  }
  return fallback;
}

IconData resolveArthaIcon(String iconName) {
  switch (iconName) {
    case 'payments':
      return Icons.payments_rounded;
    case 'account_balance':
      return Icons.account_balance_rounded;
    case 'account_balance_wallet':
      return Icons.account_balance_wallet_rounded;
    case 'restaurant':
      return Icons.restaurant_rounded;
    case 'directions_car':
      return Icons.directions_car_rounded;
    case 'shopping_bag':
      return Icons.shopping_bag_rounded;
    case 'receipt':
      return Icons.receipt_rounded;
    case 'movie':
      return Icons.movie_rounded;
    case 'category':
      return Icons.category_rounded;
    case 'receipt_long':
      return Icons.receipt_long_rounded;
    case 'south_west':
      return Icons.south_west_rounded;
    case 'redeem':
      return Icons.redeem_rounded;
    case 'savings':
      return Icons.savings_rounded;
    default:
      return Icons.label_rounded;
  }
}

/// Static single bottom-wave clipper (`shouldReclip => false` per `DESIGN.md` §1).
class ArthaHeaderWaveClipper extends CustomClipper<Path> {
  final double waveDepth;

  const ArthaHeaderWaveClipper({this.waveDepth = 18});

  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    final base = h - waveDepth * 0.55;
    final path = Path()
      ..lineTo(0, base)
      ..cubicTo(
        w * 0.25,
        h,
        w * 0.40,
        h,
        w * 0.52,
        base + waveDepth * 0.15,
      )
      ..cubicTo(
        w * 0.65,
        base - waveDepth * 0.45,
        w * 0.85,
        base - waveDepth * 0.45,
        w,
        base + waveDepth * 0.25,
      )
      ..lineTo(w, 0)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) =>
      oldClipper is! ArthaHeaderWaveClipper || oldClipper.waveDepth != waveDepth;
}

/// Collapsible pinned header delegate matching Artha's curved wave header at
/// top scroll offset and shrinking smoothly into a compact bar when scrolled.
class ArthaCollapsibleHeaderDelegate extends SliverPersistentHeaderDelegate {
  final double topPadding;
  final double expandedHeight;
  final double collapsedHeight;
  final Color backgroundColor;
  final double waveDepth;
  final String eyebrow;
  final String title;
  final Color foregroundColor;
  final Widget action;
  final Widget? collapsedRow;
  final String statusBarBackdropKey;

  const ArthaCollapsibleHeaderDelegate({
    required this.topPadding,
    required this.expandedHeight,
    required this.collapsedHeight,
    required this.backgroundColor,
    this.waveDepth = 18,
    required this.eyebrow,
    required this.title,
    required this.foregroundColor,
    required this.action,
    this.collapsedRow,
    required this.statusBarBackdropKey,
  });

  @override
  double get minExtent => topPadding + collapsedHeight;

  @override
  double get maxExtent => topPadding + expandedHeight;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final range = (maxExtent - minExtent).clamp(1.0, double.infinity);
    final t = (shrinkOffset / range).clamp(0.0, 1.0);
    final currentWaveDepth = waveDepth * (1.0 - t);
    final eyebrowOpacity = (1.0 - t * 2.2).clamp(0.0, 1.0);
    final expandedTitleOpacity = (1.0 - t * 1.8).clamp(0.0, 1.0);
    final collapsedTitleOpacity = ((t - 0.35) / 0.5).clamp(0.0, 1.0);

    return Stack(
      fit: StackFit.expand,
      children: [
        ClipPath(
          clipper: ArthaHeaderWaveClipper(waveDepth: currentWaveDepth),
          child: ColoredBox(
            color: backgroundColor,
            child: (collapsedRow != null && t >= 0.45)
                ? Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      topPadding + 4,
                      8,
                      4 + currentWaveDepth * 0.55,
                    ),
                    child: Align(
                      alignment: Alignment.center,
                      child: Opacity(
                        opacity: collapsedTitleOpacity,
                        child: collapsedRow!,
                      ),
                    ),
                  )
                : Padding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      topPadding + (10 * (1.0 - t) + 6 * t),
                      16,
                      10 * (1.0 - t) + 6 * t + currentWaveDepth * 0.55,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          height: (44.0).clamp(40.0, collapsedHeight - 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Stack(
                                  alignment: Alignment.centerLeft,
                                  children: [
                                    if (eyebrowOpacity > 0.01)
                                      Opacity(
                                        opacity: eyebrowOpacity,
                                        child: Text(
                                          eyebrow,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.labelSmall?.copyWith(
                                            color: foregroundColor.withValues(
                                              alpha: 0.78,
                                            ),
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.8,
                                          ),
                                        ),
                                      ),
                                    if (t >= 0.45)
                                      Opacity(
                                        opacity: collapsedTitleOpacity,
                                        child: Text(
                                          title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: textTheme.titleMedium?.copyWith(
                                            color: foregroundColor,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 196),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerRight,
                                  child: action,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (t < 0.45)
                          Flexible(
                            child: Opacity(
                              opacity: expandedTitleOpacity,
                              child: Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.headlineMedium?.copyWith(
                                  color: foregroundColor,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ),
        if (topPadding > 0)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topPadding,
            child: IgnorePointer(
              child: ColoredBox(
                key: Key(statusBarBackdropKey),
                color: backgroundColor,
              ),
            ),
          ),
      ],
    );
  }

  @override
  bool shouldRebuild(covariant ArthaCollapsibleHeaderDelegate oldDelegate) =>
      oldDelegate.topPadding != topPadding ||
      oldDelegate.expandedHeight != expandedHeight ||
      oldDelegate.collapsedHeight != collapsedHeight ||
      oldDelegate.backgroundColor != backgroundColor ||
      oldDelegate.waveDepth != waveDepth ||
      oldDelegate.eyebrow != eyebrow ||
      oldDelegate.title != title ||
      oldDelegate.foregroundColor != foregroundColor ||
      oldDelegate.action != action ||
      oldDelegate.collapsedRow != collapsedRow ||
      oldDelegate.statusBarBackdropKey != statusBarBackdropKey;
}

class ArthaMonthPill extends StatelessWidget {
  final String label;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final Color backgroundColor;
  final Color foregroundColor;
  final double height;

  const ArthaMonthPill({
    super.key,
    required this.label,
    required this.onPrevious,
    required this.onNext,
    required this.backgroundColor,
    required this.foregroundColor,
    this.height = 40,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MonthArrowButton(
            icon: Icons.chevron_left_rounded,
            color: foregroundColor,
            tooltip: 'Bulan sebelumnya',
            onTap: onPrevious,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          _MonthArrowButton(
            icon: Icons.chevron_right_rounded,
            color: foregroundColor,
            tooltip: 'Bulan berikutnya',
            onTap: onNext,
          ),
        ],
      ),
    );
  }
}

class _MonthArrowButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  const _MonthArrowButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 20, color: color),
        ),
      ),
    );
  }
}

class ArthaDashedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double radius;
  final double dashLength;
  final double gapLength;

  const ArthaDashedBorderPainter({
    required this.color,
    this.strokeWidth = 1.5,
    this.radius = 22,
    this.dashLength = 6,
    this.gapLength = 4,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    final path = Path()..addRRect(rrect);
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashLength).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant ArthaDashedBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.radius != radius;
}

class ArthaDiagonalStripePainter extends CustomPainter {
  final Color stripeColor;

  const ArthaDiagonalStripePainter({required this.stripeColor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = stripeColor.withValues(alpha: 0.12)
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke;

    const spacing = 10.0;
    for (var x = -size.height; x < size.width + size.height; x += spacing) {
      canvas.drawLine(
        Offset(x, size.height),
        Offset(x + size.height, 0),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant ArthaDiagonalStripePainter oldDelegate) =>
      oldDelegate.stripeColor != stripeColor;
}

class ArthaTxRow extends StatelessWidget {
  final TransactionDetail detail;
  final VoidCallback? onTap;

  const ArthaTxRow({super.key, required this.detail, this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = context.arthaColors;
    final textTheme = Theme.of(context).textTheme;
    final tx = detail.transaction;
    final isTransfer = tx.type == 'transfer';
    final isIncome = tx.type == 'income';
    final isDebtTx = tx.type == 'debt_in' || tx.type == 'debt_out';

    final Color accentColor;
    final Color containerColor;
    final IconData iconData;
    final String titleText;
    final String subtitleText;
    final String amountText;
    String? badgeLabel;

    if (isTransfer) {
      accentColor = tokens.transfer;
      containerColor = tokens.transferContainer;
      iconData = Icons.swap_horiz_rounded;
      final destName = detail.destinationWallet?.name ?? '?';
      titleText = '${detail.wallet.name} -> $destName';
      subtitleText = tx.note?.isNotEmpty == true ? tx.note! : 'Transfer saldo';
      amountText = formatRupiah(tx.amount);
    } else if (isDebtTx) {
      final isDebtIn = tx.type == 'debt_in';
      accentColor = tokens.transfer;
      containerColor = tokens.transferContainer;
      iconData = isDebtIn
          ? Icons.south_west_rounded
          : Icons.north_east_rounded;
      badgeLabel = detail.debt?.direction == 'receivable'
          ? 'Piutang'
          : (detail.debt?.direction == 'payable'
                ? 'Utang'
                : (isDebtIn ? 'Utang' : 'Piutang'));
      titleText = detail.debt?.partyName ?? badgeLabel;
      final kindLabel = tx.debtEntryKind == 'disbursement'
          ? 'Pencairan'
          : 'Pembayaran';
      subtitleText = tx.note?.isNotEmpty == true
          ? '${detail.wallet.name} • $kindLabel • ${tx.note}'
          : '${detail.wallet.name} • $kindLabel';
      amountText = isDebtIn
          ? formatRupiah(tx.amount, forcePlusSign: true)
          : formatRupiah(-tx.amount);
    } else if (isIncome) {
      accentColor = tokens.income;
      containerColor = tokens.incomeContainer;
      iconData = resolveArthaIcon(detail.category?.iconName ?? 'south_west');
      titleText = detail.category?.name ?? 'Pemasukan';
      subtitleText = tx.note?.isNotEmpty == true
          ? '${detail.wallet.name} • ${tx.note}'
          : detail.wallet.name;
      amountText = formatRupiah(tx.amount, forcePlusSign: true);
    } else {
      accentColor = tokens.expense;
      containerColor = tokens.expenseContainer;
      iconData = resolveArthaIcon(detail.category?.iconName ?? 'restaurant');
      titleText = detail.category?.name ?? 'Pengeluaran';
      final partyPart = detail.debt != null ? ' • ${detail.debt!.partyName}' : '';
      final notePart = tx.note?.isNotEmpty == true ? ' • ${tx.note}' : '';
      subtitleText = '${detail.wallet.name}$partyPart$notePart';
      amountText = formatRupiah(-tx.amount);
    }

    final adminFee = detail.linkedAdminFee?.amount;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 72),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: containerColor,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(iconData, size: 20, color: accentColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 3,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (badgeLabel == null)
                      Text(
                        titleText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            titleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: containerColor,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              badgeLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.labelSmall?.copyWith(
                                color: accentColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.labelMedium,
                    ),
                    if (adminFee != null && adminFee > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Termasuk biaya admin ${formatRupiah(adminFee, nonBreaking: true)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.labelSmall,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 2,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    amountText,
                    softWrap: false,
                    style: textTheme.titleSmall?.copyWith(
                      color: accentColor,
                      fontFeatures: amountFontFeatures,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ArthaCategoryMetadata {
  final String name;
  final IconData icon;

  const ArthaCategoryMetadata(this.name, this.icon);
}

const List<ArthaCategoryMetadata> arthaSelectableIcons = [
  ArthaCategoryMetadata('restaurant', Icons.restaurant_rounded),
  ArthaCategoryMetadata('directions_car', Icons.directions_car_rounded),
  ArthaCategoryMetadata('shopping_bag', Icons.shopping_bag_rounded),
  ArthaCategoryMetadata('receipt', Icons.receipt_rounded),
  ArthaCategoryMetadata('movie', Icons.movie_rounded),
  ArthaCategoryMetadata('category', Icons.category_rounded),
  ArthaCategoryMetadata('payments', Icons.payments_rounded),
  ArthaCategoryMetadata('account_balance', Icons.account_balance_rounded),
  ArthaCategoryMetadata(
    'account_balance_wallet',
    Icons.account_balance_wallet_rounded,
  ),
  ArthaCategoryMetadata('savings', Icons.savings_rounded),
  ArthaCategoryMetadata('redeem', Icons.redeem_rounded),
];

const List<String> arthaSelectableColors = [
  '#EC6280',
  '#F0AE31',
  '#1F6E58',
  '#2B617A',
  '#925B00',
  '#C22E4D',
  '#34796B',
  '#6C7360',
];

String formatIndonesianDayHeader(DateTime date) {
  const days = [
    'Senin',
    'Selasa',
    'Rabu',
    'Kamis',
    'Jumat',
    'Sabtu',
    'Minggu',
  ];
  const months = [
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
  final dayName = days[date.weekday - 1];
  final monthName = months[date.month - 1];
  return '$dayName, ${date.day} $monthName';
}

String formatIndonesianShortDate(DateTime date) {
  const days = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  const months = [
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
  return '${days[date.weekday - 1]}, ${date.day} ${months[date.month - 1]} ${date.year}';
}

String formatIndonesianBackupTimestamp(DateTime date) {
  const months = [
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
  final day = date.day.toString().padLeft(2, '0');
  final month = months[date.month - 1];
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$day $month, $hour:$minute';
}

String walletTypeDisplayLabel(String type) {
  switch (type) {
    case 'cash':
      return 'Cash';
    case 'bank':
      return 'Bank';
    case 'ewallet':
      return 'E-Wallet';
    default:
      return 'Lainnya';
  }
}

/// Adaptive light/dark A-arch brand mark exported from Artha Brand Identity System.
class ArthaBrandMark extends StatelessWidget {
  final double size;

  const ArthaBrandMark({super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final assetPath = isDark
        ? 'assets/icon/splash_mark_dark.png'
        : 'assets/icon/splash_mark.png';

    return Image.asset(
      assetPath,
      width: size,
      height: size,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: 'Logo Artha',
    );
  }
}

/// Compact `Nama Dompet • Rp X.XXX` label for wallet selector chips across forms.
///
/// Keeps the Rupiah balance intact with tabular numerals while ellipsizing long
/// wallet names safely at high text scales (e.g. `360x800` at `1.6x`).
class WalletBalanceChipLabel extends StatelessWidget {
  final String name;
  final int balance;
  final Color textColor;
  final bool isArchived;
  final bool hasAvatar;

  const WalletBalanceChipLabel({
    super.key,
    required this.name,
    required this.balance,
    required this.textColor,
    this.isArchived = false,
    this.hasAvatar = false,
  });

  @override
  Widget build(BuildContext context) {
    final baseStyle = Theme.of(context).textTheme.labelMedium?.copyWith(
      color: textColor,
      fontWeight: FontWeight.w600,
    );
    final displayName = isArchived ? '$name (Arsip)' : name;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final maxWidth = (screenWidth - (hasAvatar ? 116.0 : 88.0)).clamp(
      120.0,
      360.0,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: baseStyle,
            ),
          ),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth * 0.68),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                ' • ${formatRupiah(balance, nonBreaking: true)}',
                maxLines: 1,
                softWrap: false,
                style: baseStyle?.copyWith(fontFeatures: amountFontFeatures),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

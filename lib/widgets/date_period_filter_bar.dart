import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../theme/app_theme.dart';

enum DatePeriodPreset {
  all,
  today,
  last7Days,
  last30Days,
  thisMonth,
  custom,
}

/// Representasi filter periode tanggal inklusif (start 00:00:00 s/d end 23:59:59)
class DatePeriodSelection {
  final DatePeriodPreset preset;
  final DateTimeRange? customRange;

  const DatePeriodSelection({
    this.preset = DatePeriodPreset.all,
    this.customRange,
  });

  static DateTime _startOfDay(DateTime d) => DateTime(d.year, d.month, d.day);
  static DateTime _endOfDay(DateTime d) =>
      DateTime(d.year, d.month, d.day, 23, 59, 59, 999);

  DateTimeRange? resolveRange([DateTime? referenceNow]) {
    final now = referenceNow ?? DateTime.now();
    return switch (preset) {
      DatePeriodPreset.all => null,
      DatePeriodPreset.today => DateTimeRange(
          start: _startOfDay(now),
          end: _endOfDay(now),
        ),
      DatePeriodPreset.last7Days => DateTimeRange(
          start: _startOfDay(now.subtract(const Duration(days: 6))),
          end: _endOfDay(now),
        ),
      DatePeriodPreset.last30Days => DateTimeRange(
          start: _startOfDay(now.subtract(const Duration(days: 29))),
          end: _endOfDay(now),
        ),
      DatePeriodPreset.thisMonth => DateTimeRange(
          start: DateTime(now.year, now.month, 1),
          end: _endOfDay(now),
        ),
      DatePeriodPreset.custom => customRange == null
          ? null
          : DateTimeRange(
              start: _startOfDay(customRange!.start),
              end: _endOfDay(customRange!.end),
            ),
    };
  }

  bool matches(DateTime dt, [DateTime? referenceNow]) {
    final range = resolveRange(referenceNow);
    if (range == null) return true;
    return !dt.isBefore(range.start) && !dt.isAfter(range.end);
  }

  String label([DateTime? referenceNow]) {
    final df = DateFormat('dd MMM yyyy');
    final now = referenceNow ?? DateTime.now();
    return switch (preset) {
      DatePeriodPreset.all => 'Semua Periode',
      DatePeriodPreset.today => 'Hari Ini (${df.format(now)})',
      DatePeriodPreset.last7Days => '7 Hari Terakhir',
      DatePeriodPreset.last30Days => '30 Hari Terakhir',
      DatePeriodPreset.thisMonth =>
        'Bulan Ini (${LyFormat.indonesianMonthYear(now)})',
      DatePeriodPreset.custom => customRange == null
          ? 'Pilih Periode'
          : '${df.format(customRange!.start)} – ${df.format(customRange!.end)}',
    };
  }
}

/// Bar filter periode tanggal bergaya butik Ly & Co.
/// Mendukung preset cepat (Semua, Hari Ini, 7 Hari, 30 Hari, Bulan Ini) + Rentang Tanggal Kustom.
class DatePeriodFilterBar extends StatelessWidget {
  final DatePeriodSelection selection;
  final ValueChanged<DatePeriodSelection> onChanged;
  final bool showAllOption;
  final bool showThisMonthOption;
  final bool compact;

  const DatePeriodFilterBar({
    super.key,
    required this.selection,
    required this.onChanged,
    this.showAllOption = true,
    this.showThisMonthOption = true,
    this.compact = false,
  });

  Future<void> _pickCustomRange(BuildContext context) async {
    final now = DateTime.now();
    final initial = selection.customRange ??
        DateTimeRange(
          start: now.subtract(const Duration(days: 6)),
          end: now,
        );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024, 1, 1),
      lastDate: DateTime(2030, 12, 31),
      initialDateRange: initial,
      helpText: 'Pilih Rentang Periode Tanggal',
      saveText: 'Terapkan',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: LyColors.espresso,
                onPrimary: LyColors.alabaster,
                secondary: LyColors.champagneBrass,
                surface: LyColors.alabaster,
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      onChanged(DatePeriodSelection(
        preset: DatePeriodPreset.custom,
        customRange: picked,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final dfShort = DateFormat('dd MMM yy');
    final isCustom =
        selection.preset == DatePeriodPreset.custom &&
            selection.customRange != null;

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (showAllOption)
          _chip('Semua', DatePeriodPreset.all),
        _chip('Hari Ini', DatePeriodPreset.today),
        _chip('7 Hari', DatePeriodPreset.last7Days),
        _chip('30 Hari', DatePeriodPreset.last30Days),
        if (showThisMonthOption)
          _chip('Bulan Ini', DatePeriodPreset.thisMonth),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: Size(40, compact ? 34 : 36),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            backgroundColor: isCustom ? LyColors.espresso : LyColors.pureWhite,
            foregroundColor: isCustom ? LyColors.brassGlow : LyColors.espresso,
            side: BorderSide(
              color: isCustom ? LyColors.champagneBrass : LyColors.oakBorder,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () => _pickCustomRange(context),
          icon: const Icon(Icons.date_range_rounded, size: 15),
          label: Text(
            isCustom
                ? '${dfShort.format(selection.customRange!.start)} - ${dfShort.format(selection.customRange!.end)}'
                : 'Pilih Tanggal',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _chip(String label, DatePeriodPreset preset) {
    final active = selection.preset == preset;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 11.5)),
      selected: active,
      visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
      onSelected: (_) => onChanged(DatePeriodSelection(preset: preset)),
    );
  }
}

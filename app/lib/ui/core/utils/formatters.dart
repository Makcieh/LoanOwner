import 'package:intl/intl.dart';

final _wholeNumberFormat = NumberFormat('#,##0', 'en_US');
final _centavoNumberFormat = NumberFormat('#,##0.00', 'en_US');

const List<String> kShortMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const List<String> kFullMonths = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// Rounds any peso amount to exact 2-decimal centavos.
double roundPesos(num value) {
  final d = value.toDouble();
  if (!d.isFinite) return 0.0;
  return (d * 100.0).round() / 100.0;
}

/// Parses user input like "5,746.99" or "₱1,245.3" into exact centavos.
double parsePesos(String raw) {
  final cleaned = raw.replaceAll(RegExp(r'[₱P,\s]', caseSensitive: false), '');
  final parsed = double.tryParse(cleaned);
  if (parsed == null || !parsed.isFinite || parsed < 0) return 0.0;
  return roundPesos(parsed);
}

/// Formats a peso amount for TextField prefill ("15000" for whole, "5746.99" for decimals).
String formatPesoInput(num amount) {
  final rounded = roundPesos(amount);
  if (rounded <= 0) return '';
  if ((rounded - rounded.roundToDouble()).abs() < 0.001) {
    return rounded.round().toString();
  }
  return rounded.toStringAsFixed(2);
}

String formatPeso(num amount, {bool alwaysShowCentavos = false}) {
  final rounded = roundPesos(amount);
  final sign = rounded < 0 ? '-' : '';
  final abs = rounded.abs();
  final isWhole = (abs - abs.roundToDouble()).abs() < 0.001;
  final formatted = (!alwaysShowCentavos && isWhole)
      ? _wholeNumberFormat.format(abs.round())
      : _centavoNumberFormat.format(abs);
  return '$sign₱$formatted';
}

String formatCompactPeso(num amount) {
  final rounded = roundPesos(amount);
  final abs = rounded.abs();
  final sign = rounded < 0 ? '-' : '';
  if (abs >= 1000000) {
    final m = abs / 1000000;
    return '$sign₱${m == m.roundToDouble() ? m.toStringAsFixed(0) : m.toStringAsFixed(1)}M';
  }
  if (abs >= 1000) {
    final k = abs / 1000;
    return '$sign₱${k == k.roundToDouble() ? k.toStringAsFixed(0) : k.toStringAsFixed(1)}k';
  }
  return formatPeso(rounded);
}

String formatNumber(num value) => _wholeNumberFormat.format(value.round());

String formatRate(double rate) {
  if (rate <= 0) return '0%';
  if (rate == rate.roundToDouble()) return '${rate.toStringAsFixed(0)}%';
  final s = rate.toStringAsFixed(2);
  if (s.endsWith('0')) return '${s.substring(0, s.length - 1)}%';
  return '$s%';
}

String formatOrdinalDay(int day) {
  if (day >= 11 && day <= 13) return '${day}th';
  return switch (day % 10) {
    1 => '${day}st',
    2 => '${day}nd',
    3 => '${day}rd',
    _ => '${day}th',
  };
}

String formatMonthDay(String isoDate) {
  final parsed = DateTime.tryParse(isoDate);
  if (parsed == null) return isoDate;
  final day = parsed.day.toString().padLeft(2, '0');
  return '${kShortMonths[parsed.month - 1]} $day';
}

String formatMonthDayYear(String isoDate) {
  final parsed = DateTime.tryParse(isoDate);
  if (parsed == null) return isoDate;
  final day = parsed.day.toString().padLeft(2, '0');
  return '${kShortMonths[parsed.month - 1]} $day, ${parsed.year}';
}

String formatMonthYear(int year, int month) {
  final safeMonth = month.clamp(1, 12);
  return '${kFullMonths[safeMonth - 1]} $year';
}

String planTypeLabel(String planType) {
  return switch (planType) {
    'spaylater' => 'SPayLater',
    'savings' => 'Savings',
    _ => 'Loan',
  };
}

String termLabel(int months, {bool isSpayLater = false}) {
  if (months <= 1) {
    return isSpayLater ? 'Pay Next Month' : '1 mo';
  }
  if (months % 12 == 0) {
    final yrs = months ~/ 12;
    return yrs == 1 ? '12 mos' : '$months mos (${yrs}y)';
  }
  return '$months mos';
}

String structureDisplayName(String structureType) {
  switch (structureType) {
    case 'farm':
      return 'Farm Plot';
    case 'house':
      return 'House Plot';
    case 'hotel':
      return 'Hotel Plot';
    case 'orchard':
      return 'Orchard / Market';
    case 'spaylater':
      return 'SPayLater Bazaar';
    default:
      return 'Land Plot';
  }
}

String structureSubtitle(String structureType) {
  switch (structureType) {
    case 'farm':
      return 'E-wallet & quick loans';
    case 'house':
      return 'Family or home loans';
    case 'hotel':
      return 'Large or shared loans';
    case 'orchard':
      return 'Savings & group goals';
    case 'spaylater':
      return 'Single hub for all SPayLater orders';
    default:
      return 'Custom goal plot';
  }
}

String planetDisplayName(String planetType) {
  return switch (planetType) {
    'sloan' => 'SLoan Planet',
    'gloan' => 'GLoan Planet',
    _ => 'Loan Planet',
  };
}

String planetSubtitle(String planetType) {
  return switch (planetType) {
    'sloan' => 'Shopee SLoan · Multi-loan world',
    'gloan' => 'GCash GLoan · Fuse Financing world',
    _ => 'Grouped loan world',
  };
}

/// Maps a Planet type (`sloan` | `gloan`) + evolution stage (1..4) to its pixel-art sprite.
String planetStageAssetPath(String planetType, int stage) {
  final clamped = stage.clamp(1, 4);
  if (planetType == 'gloan') {
    return 'assets/images/planet_gloan_stage$clamped.png';
  }
  return 'assets/images/planet_sloan_stage$clamped.png';
}

/// Maps any structure type + stage (1..4) directly to its pixel-art asset.
String landStageAssetPath(String structureType, int stage) {
  if (structureType == 'spaylater') {
    if (stage <= 1) return 'assets/images/land_spaylater_stage1.png';
    if (stage == 2) return 'assets/images/land_spaylater_stage2.png';
    if (stage == 3) return 'assets/images/land_spaylater_stage3.png';
    return 'assets/images/land_spaylater.png';
  }
  if (stage <= 1) return 'assets/images/land_stage1_poor.png';
  if (stage == 2) return 'assets/images/land_stage2_starter.png';
  if (stage == 3) {
    switch (structureType) {
      case 'farm':
        return 'assets/images/land_farm_stage3.png';
      case 'house':
        return 'assets/images/land_house_stage3.png';
      case 'hotel':
        return 'assets/images/land_hotel_stage3.png';
      case 'orchard':
        return 'assets/images/land_orchard_stage3.png';
      default:
        return 'assets/images/land_farm_stage3.png';
    }
  }
  switch (structureType) {
    case 'farm':
      return 'assets/images/land_farm.png';
    case 'house':
      return 'assets/images/land_house.png';
    case 'hotel':
      return 'assets/images/land_hotel.png';
    case 'orchard':
      return 'assets/images/land_orchard.png';
    default:
      return 'assets/images/land_farm.png';
  }
}

String caretakerAssetPath(String avatarKey) {
  switch (avatarKey) {
    case 'farmer':
    case 'caretaker_farmer':
      return 'assets/images/caretaker_farmer.png';
    case 'builder':
    case 'caretaker_builder':
      return 'assets/images/caretaker_builder.png';
    case 'gardener':
    case 'caretaker_gardener':
      return 'assets/images/caretaker_gardener.png';
    case 'harvester':
    case 'caretaker_harvester':
      return 'assets/images/caretaker_harvester.png';
    case 'land_farm':
      return 'assets/images/land_farm.png';
    case 'land_orchard':
      return 'assets/images/land_orchard.png';
    default:
      return 'assets/images/caretaker_farmer.png';
  }
}

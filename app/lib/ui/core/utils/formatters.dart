import 'package:intl/intl.dart';

final _numberFormat = NumberFormat('#,##0', 'en_US');

const List<String> kShortMonths = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const List<String> kFullMonths = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

String formatPeso(int amount) {
  final sign = amount < 0 ? '-' : '';
  return '$sign₱${_numberFormat.format(amount.abs())}';
}

String formatCompactPeso(int amount) {
  final abs = amount.abs();
  final sign = amount < 0 ? '-' : '';
  if (abs >= 1000000) {
    final m = abs / 1000000;
    return '$sign₱${m == m.roundToDouble() ? m.toStringAsFixed(0) : m.toStringAsFixed(1)}M';
  }
  if (abs >= 1000) {
    final k = abs / 1000;
    return '$sign₱${k == k.roundToDouble() ? k.toStringAsFixed(0) : k.toStringAsFixed(1)}k';
  }
  return '$sign₱$abs';
}

String formatNumber(int value) => _numberFormat.format(value);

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

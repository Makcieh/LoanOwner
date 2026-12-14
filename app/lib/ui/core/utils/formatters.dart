import 'package:intl/intl.dart';

final _numberFormat = NumberFormat('#,##0', 'en_US');

String formatPeso(int amount) {
  final sign = amount < 0 ? '-' : '';
  return '$sign₱${_numberFormat.format(amount.abs())}';
}

String formatNumber(int value) => _numberFormat.format(value);

String formatMonthDay(String isoDate) {
  final parsed = DateTime.tryParse(isoDate);
  if (parsed == null) return isoDate;
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final day = parsed.day.toString().padLeft(2, '0');
  return '${months[parsed.month - 1]} $day';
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
    default:
      return 'Custom goal plot';
  }
}

/// Maps any structure type + stage (1..4) directly to its official Stitch pixel-art asset.
String landStageAssetPath(String structureType, int stage) {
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

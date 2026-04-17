const String franchiseNumberPrefix = 'O-';
const int franchiseNumberDigitsLength = 4;
const String franchiseNumberDigitsPlaceholder = '0000';

String normalizeFranchiseText(dynamic value) {
  return (value ?? '').toString().trim();
}

String extractFranchiseDigits(dynamic value) {
  final digits = normalizeFranchiseText(value).replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return '';

  if (digits.length <= franchiseNumberDigitsLength) {
    return digits;
  }

  return digits.substring(digits.length - franchiseNumberDigitsLength);
}

String franchiseDigitsForInput(dynamic value) {
  final digits = extractFranchiseDigits(value);
  if (digits.isEmpty) return '';

  return digits.padLeft(franchiseNumberDigitsLength, '0');
}

String normalizeFranchiseNumber(dynamic value) {
  final digits = extractFranchiseDigits(value);
  if (digits.isEmpty) return '';

  return '$franchiseNumberPrefix${digits.padLeft(franchiseNumberDigitsLength, '0')}';
}

String formatFranchiseDigitsInput(
  String value, {
  required String previousValue,
}) {
  final digits = extractFranchiseDigits(value);
  if (digits.isEmpty) return '';

  final isDeleting = value.length < previousValue.length;
  final hasOnlyZeros = digits.replaceAll('0', '').isEmpty;

  if (isDeleting && hasOnlyZeros) {
    return '';
  }

  return digits.padLeft(franchiseNumberDigitsLength, '0');
}

bool franchiseNumberEquals(String left, String right) {
  final normalizedLeft = normalizeFranchiseNumber(left);
  final normalizedRight = normalizeFranchiseNumber(right);

  if (normalizedLeft.isNotEmpty && normalizedRight.isNotEmpty) {
    return normalizedLeft.toLowerCase() == normalizedRight.toLowerCase();
  }

  return normalizeFranchiseText(left).toLowerCase() ==
      normalizeFranchiseText(right).toLowerCase();
}

bool franchiseNumberContains(String source, String query) {
  final trimmedQuery = normalizeFranchiseText(query);
  if (trimmedQuery.isEmpty) return true;

  final normalizedSource = normalizeFranchiseNumber(source);
  final normalizedQuery = normalizeFranchiseNumber(trimmedQuery);
  final rawSource =
      (normalizedSource.isNotEmpty ? normalizedSource : source).toLowerCase();
  final rawQuery = trimmedQuery.toLowerCase();

  if (rawSource.contains(rawQuery)) {
    return true;
  }

  if (normalizedQuery.isEmpty) {
    return false;
  }

  return rawSource.contains(normalizedQuery.toLowerCase());
}

String readFranchiseNumber(Map<String, dynamic>? data, {String fallback = ''}) {
  final current = normalizeFranchiseNumber(data?['franchiseNumber']);
  if (current.isNotEmpty) return current;

  return fallback;
}

String readFranchiseExpiry(Map<String, dynamic>? data, {String fallback = ''}) {
  final current = normalizeFranchiseText(data?['franchiseExpiry']);
  if (current.isNotEmpty) return current;

  return fallback;
}

String readFranchise(Map<String, dynamic>? data, {String fallback = ''}) {
  final current = normalizeFranchiseText(data?['franchise']);
  if (current.isNotEmpty) return current;

  return fallback;
}

bool franchiseNumberMatches(
  Map<String, dynamic>? data,
  String franchiseNumber,
) {
  final current = readFranchiseNumber(data);
  if (current.isEmpty) return false;

  return franchiseNumberEquals(current, franchiseNumber);
}

Map<String, dynamic> franchiseNumberFields(String franchiseNumber) {
  final value = normalizeFranchiseNumber(franchiseNumber);
  return {'franchiseNumber': value};
}

Map<String, dynamic> franchiseExpiryFields(String franchiseExpiry) {
  final value = normalizeFranchiseText(franchiseExpiry);
  return {'franchiseExpiry': value};
}

Map<String, dynamic> franchiseFields(String franchise) {
  final value = normalizeFranchiseText(franchise);
  return {'franchise': value};
}

String normalizeFranchiseText(dynamic value) {
  return (value ?? '').toString().trim();
}

String readFranchiseNumber(
  Map<String, dynamic>? data, {
  String fallback = '',
}) {
  final current = normalizeFranchiseText(data?['franchiseNumber']);
  if (current.isNotEmpty) return current;

  return fallback;
}

String readFranchiseExpiry(
  Map<String, dynamic>? data, {
  String fallback = '',
}) {
  final current = normalizeFranchiseText(data?['franchiseExpiry']);
  if (current.isNotEmpty) return current;

  return fallback;
}

String readFranchise(
  Map<String, dynamic>? data, {
  String fallback = '',
}) {
  final current = normalizeFranchiseText(data?['franchise']);
  if (current.isNotEmpty) return current;

  return fallback;
}

bool franchiseNumberMatches(
    Map<String, dynamic>? data, String franchiseNumber) {
  final expected = normalizeFranchiseText(franchiseNumber).toLowerCase();
  if (expected.isEmpty) return false;

  return readFranchiseNumber(data).toLowerCase() == expected;
}

Map<String, dynamic> franchiseNumberFields(String franchiseNumber) {
  final value = normalizeFranchiseText(franchiseNumber);
  return {
    'franchiseNumber': value,
  };
}

Map<String, dynamic> franchiseExpiryFields(String franchiseExpiry) {
  final value = normalizeFranchiseText(franchiseExpiry);
  return {
    'franchiseExpiry': value,
  };
}

Map<String, dynamic> franchiseFields(String franchise) {
  final value = normalizeFranchiseText(franchise);
  return {
    'franchise': value,
  };
}

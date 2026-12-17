
// ============================================
// FILE: lib/fatures/language/data/models/language_model.dart
// ============================================

class LanguageModel {
  final String id;
  final String nameAr;
  final String nameEn;
  final String code;
  final String direction;
  final bool isDefault;
  final int sortOrder;
  final String? imageUrl;

  const LanguageModel({
    required this.id,
    required this.nameAr,
    required this.nameEn,
    required this.code,
    required this.direction,
    required this.isDefault,
    required this.sortOrder,
    this.imageUrl,
  });

  factory LanguageModel.fromJson(Map<String, dynamic> json) {
    final image = json['image'];
    return LanguageModel(
      id:        json['id']?.toString() ?? '',
      nameAr:    json['name_ar']?.toString() ?? '',
      nameEn:    json['name_en']?.toString() ?? '',
      code:      json['code']?.toString() ?? '',
      direction: json['direction']?.toString() ?? 'ltr',
      isDefault: json['is_default'] == true,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
      imageUrl:  image is Map ? image['url'] as String? : null,
    );
  }

  bool get isRtl => direction == 'rtl';

  /// Display name based on current locale
  String displayName(String locale) =>
      locale == 'ar' ? nameAr : nameEn;
}
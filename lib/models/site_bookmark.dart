class SiteBookmark {
  const SiteBookmark({
    required this.id,
    required this.title,
    required this.url,
    required this.iconName,
    required this.colorHex,
    this.isBuiltIn = false,
  });

  final String id;
  final String title;
  final String url;
  final String iconName;
  final int colorHex;
  final bool isBuiltIn;

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'url': url,
      'iconName': iconName,
      'colorHex': colorHex,
      'isBuiltIn': isBuiltIn,
    };
  }

  factory SiteBookmark.fromJson(Map<String, dynamic> json) {
    return SiteBookmark(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? 'Site',
      url: json['url']?.toString() ?? '',
      iconName: json['iconName']?.toString() ?? 'public',
      colorHex: (json['colorHex'] as num?)?.toInt() ?? 0xFFFF3B30,
      isBuiltIn: json['isBuiltIn'] == true,
    );
  }
}

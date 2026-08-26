/// Media-related data models (MediaItem).
library;

import 'app_enums.dart';

class MediaItem {
  final String id;
  final String title;
  final String category;
  final String type;
  final String? titleText;
  final String? subtitleText;
  final String? cssBackground;
  final String? imagePath;
  final String thumb;

  MediaItem({
    required this.id,
    required this.title,
    required this.category,
    required this.type,
    this.titleText,
    this.subtitleText,
    this.cssBackground,
    this.imagePath,
    this.thumb = 'amber',
  });

  MediaType get typeEnum => MediaType.fromString(type);

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'category': category,
    'type': type,
    'titleText': titleText,
    'subtitleText': subtitleText,
    'cssBackground': cssBackground,
    'imagePath': imagePath,
    'thumb': thumb,
  };

  factory MediaItem.fromJson(Map<String, dynamic> json) => MediaItem(
    id: json['id'] ?? '',
    title: json['title'] ?? '',
    category: json['category'] ?? 'Announcement',
    type: json['type'] ?? 'slide',
    titleText: json['titleText'],
    subtitleText: json['subtitleText'],
    cssBackground: json['cssBackground'],
    imagePath: json['imagePath'],
    thumb: json['thumb'] ?? 'amber',
  );
}

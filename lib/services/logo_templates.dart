import 'package:flutter/material.dart';

/// Logo template catalog — the visual styles available for the church logo
/// screen, mirroring the "templates" concept of EasyWorship / ProPresenter:
/// a set of branded layouts the operator picks once in Settings and can also
/// launch straight from the Media deck mid-service.
class LogoTemplate {
  final String id;
  final String label;
  final String description;
  final IconData icon;

  const LogoTemplate({
    required this.id,
    required this.label,
    required this.description,
    required this.icon,
  });
}

const List<LogoTemplate> kLogoTemplates = [
  LogoTemplate(
    id: 'emblem',
    label: 'Classic Emblem',
    description: 'Gold monogram tile with name & tagline',
    icon: Icons.church,
  ),
  LogoTemplate(
    id: 'photo',
    label: 'Church Photo',
    description: 'Your own photo with a branded name overlay',
    icon: Icons.photo_camera_back,
  ),
  LogoTemplate(
    id: 'minimal',
    label: 'Minimal Text',
    description: 'Clean centered name & tagline, no emblem',
    icon: Icons.text_fields,
  ),
  LogoTemplate(
    id: 'badge',
    label: 'Circle Badge',
    description: 'Circular gold-ring monogram medallion',
    icon: Icons.circle_outlined,
  ),
  LogoTemplate(
    id: 'banner',
    label: 'Gold Banner',
    description: 'Name on a wide gold ribbon bar',
    icon: Icons.flag,
  ),
  LogoTemplate(
    id: 'cross',
    label: 'Amber Cross',
    description: 'Cross emblem above the church name',
    icon: Icons.add,
  ),
];

LogoTemplate logoTemplateById(String id) => kLogoTemplates.firstWhere(
  (t) => t.id == id,
  orElse: () => kLogoTemplates.first,
);

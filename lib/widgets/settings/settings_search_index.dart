import 'package:flutter/material.dart';

/// Which pane of the settings modal a search hit belongs to.
enum SettingsSectionId {
  appearance,
  speech,
  general,
  projector,
  songs,
  extensions,
  giving,
  data,
}

/// The two halves of the speech pane. Microphone and AI correction belong
/// together because they work as one pipeline: the mic feeds Deepgram, and the
/// correction pass cleans the transcript Deepgram produces.
enum SettingsSpeechTab { microphone, correction }

/// The specific input the settings dialog should open on — the "you need a key
/// for X" jump.
///
/// Each entry owns BOTH halves of the jump: which pane holds the credential
/// and which field inside it. Naming the credential is therefore the whole of
/// what a caller has to know, so the pair cannot drift apart and a gate cannot
/// land the operator on the wrong pane. Every such gate used to open the dialog
/// on Appearance, with the key buried two panes away.
enum SettingsFocusTarget {
  /// Live-speech key — the mic gate in the operator console.
  deepgramKey(
    section: SettingsSectionId.speech,
    speechTab: SettingsSpeechTab.microphone,
  ),

  /// AI citation-correction provider key.
  correctionKey(
    section: SettingsSectionId.speech,
    speechTab: SettingsSpeechTab.correction,
  );

  const SettingsFocusTarget({required this.section, required this.speechTab});

  /// The pane that owns this credential.
  final SettingsSectionId section;

  /// Which tab of the speech pane must be open before focusing the input.
  final SettingsSpeechTab speechTab;
}

/// One indexed settings pane: how to find it, and what to call it in the
/// result list.
///
/// The settings modal is four separately-built panes with no registry, so the
/// searchable surface used to be "whatever the operator could see". This file
/// is that registry: add a pane here when one is added to the modal, and the
/// search picks it up.
class SettingsSectionInfo {
  final SettingsSectionId id;
  final String title;
  final String subtitle;
  final IconData icon;

  /// Which tab to open when this entry is a search-only view of a larger
  /// pane. Null for entries that open a pane directly.
  final SettingsSpeechTab? speechTab;

  /// Words an operator would plausibly type to reach this pane — including
  /// the vendor names, both spellings of "colour", and the synonyms that do
  /// not appear in the UI ("mic", "night", "verse").
  final List<String> keywords;

  const SettingsSectionInfo({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.keywords,
    this.speechTab,
  });

  SettingsSectionInfo copyWith({SettingsSpeechTab? speechTab}) =>
      SettingsSectionInfo(
        id: id,
        title: title,
        subtitle: subtitle,
        icon: icon,
        keywords: keywords,
        speechTab: speechTab ?? this.speechTab,
      );

  /// Every word of the query must land somewhere in the title or keywords, so
  /// "groq key" does not match a pane that only says Groq.
  bool matches(String query) {
    final words = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty);
    if (words.isEmpty) return true;
    final haystack = '$title $subtitle ${keywords.join(' ')}'.toLowerCase();
    return words.every(haystack.contains);
  }
}

const List<SettingsSectionInfo> kSettingsSections = [
  SettingsSectionInfo(
    id: SettingsSectionId.appearance,
    title: 'Appearance & Theme',
    subtitle: 'Theme mode, accent colour',
    icon: Icons.palette_outlined,
    keywords: [
      'theme',
      'appearance',
      'dark',
      'light',
      'night',
      'system',
      'accent',
      'colour',
      'color',
      'gold',
      'look',
      'style',
    ],
  ),
  SettingsSectionInfo(
    id: SettingsSectionId.speech,
    title: 'Speech & AI Correction',
    subtitle: 'Microphone, Deepgram, transcript correction',
    icon: Icons.mic_none_rounded,
    keywords: [
      'deepgram',
      'api key',
      'microphone',
      'mic',
      'speech',
      'audio',
      'listen',
      'confidence',
      'threshold',
      'auto-detect',
      'autopush',
      'auto push',
      'nova',
      'transcribe',
      'transcript',
      'correction',
      'correct',
      'polish',
      'grammar',
      'provider',
      'model',
      'endpoint',
      'base url',
      'groq',
      'gemini',
      'deepseek',
      'openrouter',
      'openai',
      'llm',
      'ai',
    ],
  ),
  SettingsSectionInfo(
    id: SettingsSectionId.general,
    title: 'Bible & Search Index',
    subtitle: 'Default translation, search index',
    icon: Icons.menu_book_outlined,
    keywords: [
      'bible',
      'verse',
      'scripture',
      'translation',
      'default',
      'search index',
      'index',
      'kjv',
      'niv',
      'nkjv',
      'nlt',
      'esv',
      'amp',
      'msg',
      'bsb',
      'asv',
      'web',
      'offline',
      'online',
      'language',
    ],
  ),
  SettingsSectionInfo(
    id: SettingsSectionId.projector,
    title: 'Projector & Screens',
    subtitle: 'Lines per slide, idle return',
    icon: Icons.tv_outlined,
    keywords: [
      'projector',
      'screen',
      'display',
      'monitor',
      'output',
      'idle',
      'timeout',
      'sleep',
      'splash',
      'protect',
      'auto',
      'lines',
      'lines per slide',
      'slide lines',
      'lyrics',
      'lyric lines',
      'pagination',
      'text size',
    ],
  ),
  SettingsSectionInfo(
    id: SettingsSectionId.songs,
    title: 'Songs & Lyrics',
    subtitle: 'Library totals, duplicate review',
    icon: Icons.library_music_outlined,
    keywords: [
      'song',
      'songs',
      'lyric',
      'lyrics',
      'duplicate',
      'duplicates',
      'merge',
      'library',
      'hymn',
      'worship',
      'cleanup',
      'review',
    ],
  ),
  SettingsSectionInfo(
    id: SettingsSectionId.extensions,
    title: 'Extensions',
    subtitle: 'Install packages, registries, priorities',
    icon: Icons.extension_outlined,
    keywords: [
      'extension',
      'extensions',
      'plugin',
      'registry',
      'install',
      'link',
      'url',
      'file',
      'chancelext',
      'download',
    ],
  ),
  SettingsSectionInfo(
    id: SettingsSectionId.giving,
    title: 'Church Giving',
    subtitle: 'Bank transfer, QR code, crypto',
    icon: Icons.qr_code_2_rounded,
    keywords: [
      'church',
      'church giving',
      'give',
      'giving',
      'giving link',
      'tithes',
      'tithe',
      'offering',
      'offerings',
      'online giving',
      'bank',
      'bank transfer',
      'account',
      'account number',
      'nuban',
      'iban',
      'swift',
      'bic',
      'routing',
      'routing number',
      'ach',
      'usd',
      'international',
      'crypto',
      'cryptocurrency',
      'wallet',
      'wallet address',
      'usdt',
      'btc',
      'bitcoin',
      'ethereum',
      'trc20',
      'erc20',
      'bep20',
      'qr',
      'qr code',
      'flutterwave',
      'paystack',
      'stripe',
      'tithe.ly',
      'contribution',
    ],
  ),
  SettingsSectionInfo(
    id: SettingsSectionId.data,
    title: 'Data & Backup',
    subtitle: 'Backups, restore, plan transfer',
    icon: Icons.inventory_2_outlined,
    keywords: [
      'backup',
      'backups',
      'restore',
      'export',
      'import',
      'plan',
      'plans',
      'service plan',
      'data',
      'archive',
      'zip',
      'migrate',
      'transfer',
      'copy',
      'safety',
      'library',
      'file',
      'chancelbackup',
      'chancelplan',
    ],
  ),
];

/// Words that point at the transcript-correction half of the speech pane.
/// Search stays one row per pane, but the row opens the tab that matches what
/// the operator typed instead of always landing on the microphone tab.
const Set<String> _correctionSearchWords = {
  'correction',
  'correct',
  'corrected',
  'polish',
  'provider',
  'model',
  'endpoint',
  'base url',
  'groq',
  'gemini',
  'deepseek',
  'openrouter',
  'openai',
  'llm',
  'ai',
  'transcript',
  'grammar',
};

/// Panes matching [query], in the order they are indexed above.
List<SettingsSectionInfo> matchSettingsSections(String query) {
  final normalized = query.toLowerCase().trim();
  final wantsCorrection = _correctionSearchWords.any(
    (word) => normalized.contains(word),
  );
  return kSettingsSections.where((s) => s.matches(query)).map((section) {
    if (wantsCorrection && section.id == SettingsSectionId.speech) {
      return SettingsSectionInfo(
        id: SettingsSectionId.speech,
        speechTab: SettingsSpeechTab.correction,
        title: 'AI Correction',
        subtitle: 'Provider, model, endpoint, key',
        icon: Icons.auto_fix_high_outlined,
        keywords: section.keywords,
      );
    }
    return section;
  }).toList();
}

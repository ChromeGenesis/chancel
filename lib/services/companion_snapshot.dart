import 'bible_engine.dart';
import 'display_theme_renderer.dart';

/// Builds the compact, projector-truth state that the companion page renders.
///
/// Kept pure so the stage/remote contract can be tested without a server or a
/// running Flutter binding. [song] and [songSlides] are supplied by the caller
/// when the live item is a song; they let the stage panel show the key and the
/// next slide without the snapshot reaching into the engines itself.
Map<String, dynamic> buildCompanionSnapshot(
  DisplayState state, {
  SongItem? song,
  List<LiveSongSlidePayload>? songSlides,
  DateTime? now,
}) {
  final time = now ?? DateTime.now();
  var title = '';
  var subtitle = '';
  var section = '';
  var key = '';
  var lines = <Map<String, dynamic>>[];
  var nextLines = <Map<String, dynamic>>[];
  var nextSection = '';
  var slideSummaries = <Map<String, dynamic>>[];
  var slideIndex = 0;
  var totalSlides = 1;
  var partIndex = 0;
  var partCount = 1;
  var book = '';
  var chapter = 0;
  var verseNumber = 0;
  int? countdownRemainingSeconds;
  int? countdownTargetEpochMs;
  var countdownCountUp = false;
  var countdownEndMessage = '';

  switch (state.contentType) {
    case ContentType.song:
      final slide = state.activeSongSlide;
      if (slide != null) {
        title = slide.songTitle;
        subtitle = slide.songArtist;
        section = slide.displaySectionName;
        key = song?.key ?? '';
        lines = _lyricRows(slide.lines);
        slideIndex = slide.slideIndex;
        totalSlides = slide.totalSlides;
        partIndex = slide.partIndex;
        partCount = slide.partCount;

        final slides = songSlides;
        if (slides != null) {
          slideSummaries = slides
              .map(
                (item) => {
                  'index': item.slideIndex,
                  'section': item.displaySectionName,
                  'partIndex': item.partIndex,
                  'partCount': item.partCount,
                  'text': _previewLine(item.lines),
                },
              )
              .toList();
          final index = slides.indexWhere(
            (item) => item.slideIndex == slide.slideIndex,
          );
          if (index >= 0 && index + 1 < slides.length) {
            final nextSlide = slides[index + 1];
            nextLines = _lyricRows(nextSlide.lines);
            nextSection = nextSlide.displaySectionName;
          }
        }
      }
    case ContentType.scripture:
      final verse = state.activeScripture;
      if (verse != null) {
        title = verse.reference;
        subtitle = BibleEngine.displayTranslationCode(verse.translation);
        section = 'SCRIPTURE';
        book = verse.book;
        chapter = verse.chapter;
        verseNumber = verse.verse;
        lines = [_plainRow(verse.text)];
      }
    case ContentType.media:
      final media = state.activeMedia;
      title = media?.title ?? 'Media';
      subtitle = media?.category ?? '';
      section = 'MEDIA';
      if (media != null) {
        final mediaTitle = media.titleText?.trim() ?? '';
        final mediaSubtitle = media.subtitleText?.trim() ?? '';
        if (mediaTitle.isNotEmpty) lines.add(_plainRow(mediaTitle));
        if (mediaSubtitle.isNotEmpty) lines.add(_plainRow(mediaSubtitle));
      }
    case ContentType.photo:
      title = 'Photo';
      section = 'MEDIA';
    case ContentType.video:
      title = 'Video';
      section = 'MEDIA';
    case ContentType.splash:
      title = state.churchSplash.name;
      subtitle = state.churchSplash.tagline;
      section = 'WELCOME';
    case ContentType.countdown:
      final countdown = state.activeCountdown;
      if (countdown != null) {
        title = countdown.title;
        subtitle = countdown.subtitle;
        section = 'COUNTDOWN';
        countdownRemainingSeconds = countdown.calculateRemainingSeconds(
          nowMs: time.millisecondsSinceEpoch,
        );
        countdownTargetEpochMs = countdown.targetEpochMs;
        countdownCountUp = countdown.countUpWhenFinished;
        countdownEndMessage = countdown.endMessage;
      }
  }

  return {
    'contentType': state.contentType.name,
    'isLive': state.isLive,
    'isBlack': state.isBlack,
    'isClear': state.isClear,
    'title': title,
    'subtitle': subtitle,
    'section': section,
    'key': key,
    'lines': lines,
    'nextLines': nextLines,
    'nextSection': nextSection,
    'songId': state.activeSongSlide?.songId ?? '',
    'songSlides': slideSummaries,
    'book': book,
    'chapter': chapter,
    'verse': verseNumber,
    'slideIndex': slideIndex,
    'totalSlides': totalSlides,
    'partIndex': partIndex,
    'partCount': partCount,
    'countdownRemainingSeconds': countdownRemainingSeconds,
    'countdownTargetEpochMs': countdownTargetEpochMs,
    'countdownCountUp': countdownCountUp,
    'countdownEndMessage': countdownEndMessage,
  };
}

/// The same collapse + parse the projector uses, so a stage phone shows the
/// primary lyric and its translation exactly as the congregation sees them.
List<Map<String, dynamic>> _lyricRows(List<String> lines) {
  return DisplayThemeRenderer.collapseAndParseLyrics(lines).map((run) {
    final parsed = run.parsed;
    return {
      'text': parsed.hasTranslation ? parsed.primary : run.line,
      'translation': parsed.translation ?? '',
      'repeat': run.count,
    };
  }).toList();
}

Map<String, dynamic> _plainRow(String text) => {
  'text': text,
  'translation': '',
  'repeat': 1,
};

/// The primary text of the first line, without `//` translation syntax.
String _previewLine(List<String> lines) {
  if (lines.isEmpty) return '';
  final run = DisplayThemeRenderer.collapseAndParseLyrics(lines).first;
  return run.parsed.hasTranslation ? run.parsed.primary : run.line;
}

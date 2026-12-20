import 'dart:async';
import 'dart:convert';
import 'dart:io' hide ContentType;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../widgets/shared/media_grid_query.dart' show mediaFileName;
import 'alert_templates.dart';
import 'bible_engine.dart';
import 'companion_snapshot.dart';
import 'countdown_templates.dart';
import 'display_sync.dart';
import 'recent_song_searches.dart';
import 'display_theme_renderer.dart';
import 'logger.dart';
import 'media_engine.dart';
import 'service_order_service.dart';
import 'settings_service.dart';
import 'song_arrangement_service.dart';
import 'song_engine.dart';
import 'song_library_sorter.dart';
import 'splash_templates.dart';
import 'video_thumbnail_manager.dart';

/// The local-network companion: a small HTTP + WebSocket server that turns a
/// phone or tablet into a wireless stage display or handheld remote.
///
/// Everything stays on the church's LAN. A paired device can browse the
/// library it needs for a service (songs, deck presets, media and scripture)
/// and drive the projector; unpaired sockets only see the pairing handshake.
/// File paths never leave the machine: media is addressed by an opaque id and
/// served only after a session token check.
class CompanionService extends ChangeNotifier {
  static final CompanionService instance = CompanionService._();
  CompanionService._();

  static const _enabledKey = 'chancel_companion_enabled';
  static const _pinKey = 'chancel_companion_pin';
  static const _addressKey = 'chancel_companion_address';
  static const _portKey = 'chancel_companion_port';
  static const _preferredPort = 8787;
  static const _sessionLifetime = Duration(hours: 12);
  static const _pairWindow = Duration(minutes: 1);
  static const _maxPairAttempts = 5;

  bool _loaded = false;
  bool _enabled = false;
  bool _running = false;
  bool _busy = false;
  String? _error;
  String _pin = '';
  String _selectedAddress = '';
  int _port = _preferredPort;
  List<String> _addresses = const [];
  HttpServer? _server;
  StreamSubscription<HttpRequest>? _requestSubscription;
  Timer? _sessionTimer;
  final List<_CompanionClient> _clients = [];
  final Map<String, DateTime> _sessions = {};
  final Map<String, ({int count, DateTime first})> _pairAttempts = {};
  Future<void> Function()? _onNext;
  Future<void> Function()? _onPrev;
  String _stageMessage = '';
  String? _lastSnapshot;
  bool _displayListenerAttached = false;
  Future<void>? _initFuture;

  bool get isLoaded => _loaded;
  bool get isEnabled => _enabled;
  bool get isRunning => _running;
  bool get isBusy => _busy;
  String? get error => _error;
  String get pin => _pin;
  int get port => _port;
  List<String> get addresses => List.unmodifiable(_addresses);
  String get selectedAddress => _selectedAddress;
  int get connectedCount => _clients.where((client) => client.paired).length;

  int get stageCount => _clients
      .where((client) => client.paired && client.mode == 'stage')
      .length;

  int get remoteCount => _clients
      .where((client) => client.paired && client.mode == 'remote')
      .length;

  /// The address a phone should open. Empty until a LAN address is found.
  String get baseUrl =>
      _selectedAddress.isEmpty ? '' : 'http://$_selectedAddress:$_port';

  Future<void> init() {
    final pending = _initFuture;
    if (pending != null) return pending;
    final future = _doInit();
    _initFuture = future;
    return future.whenComplete(() => _initFuture = null);
  }

  Future<void> _doInit() async {
    if (_loaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _enabled = prefs.getBool(_enabledKey) ?? false;
      _pin = prefs.getString(_pinKey) ?? '';
      _selectedAddress = prefs.getString(_addressKey) ?? '';
      _port = prefs.getInt(_portKey) ?? _preferredPort;
      if (_pin.isEmpty) {
        _pin = _newPin();
        await prefs.setString(_pinKey, _pin);
      }
      _addresses = await _findAddresses();
      if (_selectedAddress.isEmpty || !_addresses.contains(_selectedAddress)) {
        _selectedAddress = _addresses.isNotEmpty ? _addresses.first : '';
      }
      _loaded = true;
      notifyListeners();
      if (_enabled) await _start();
    } catch (e) {
      Logger.error('Companion init failed: $e');
      _loaded = true;
      _error = 'Could not load companion settings.';
      notifyListeners();
    }
  }

  Future<void> setEnabled(bool value) async {
    if (_busy || _enabled == value) return;
    _enabled = value;
    _error = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledKey, value);
    } catch (e) {
      Logger.warning('Companion preference save failed: $e');
    }
    notifyListeners();
    if (value) {
      await _start();
    } else {
      await _stop();
    }
  }

  Future<void> regeneratePin() async {
    _pin = _newPin();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_pinKey, _pin);
    } catch (e) {
      Logger.warning('Companion PIN save failed: $e');
    }
    _sessions.clear();
    for (final client in List.of(_clients)) {
      client
        ..paired = false
        ..token = null;
      client.send(jsonEncode({'type': 'pairRequired'}));
    }
    notifyListeners();
  }

  Future<void> setAddress(String address) async {
    if (!_addresses.contains(address) || _selectedAddress == address) return;
    _selectedAddress = address;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_addressKey, address);
    } catch (e) {
      Logger.warning('Companion address save failed: $e');
    }
    notifyListeners();
  }

  Future<void> refreshAddresses() async {
    _addresses = await _findAddresses();
    if (_selectedAddress.isEmpty || !_addresses.contains(_selectedAddress)) {
      _selectedAddress = _addresses.isNotEmpty ? _addresses.first : '';
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_addressKey, _selectedAddress);
      } catch (_) {}
    }
    notifyListeners();
  }

  /// The operator screen binds its scripture steppers here. Songs advance
  /// through [DisplaySyncService] directly; scripture needs the workspace's
  /// chapter-aware navigation.
  void bindNavigation({
    required Future<void> Function() onNext,
    required Future<void> Function() onPrev,
  }) {
    _onNext = onNext;
    _onPrev = onPrev;
  }

  void unbindNavigation() {
    _onNext = null;
    _onPrev = null;
  }

  Future<void> stop() => _stop();

  /// Retries a failed start without making the operator toggle the switch off
  /// and back on. Keeps the enabled preference as-is.
  Future<void> retry() async {
    if (_running || _busy) return;
    _enabled = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_enabledKey, true);
    } catch (_) {}
    await _start();
  }

  Future<void> _start() async {
    if (_running || _busy) return;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      _addresses = await _findAddresses();
      if (_selectedAddress.isEmpty || !_addresses.contains(_selectedAddress)) {
        _selectedAddress = _addresses.isNotEmpty ? _addresses.first : '';
      }

      final server = await _bindServer();
      _server = server;
      _port = server.port;
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_portKey, _port);
      } catch (_) {}

      _requestSubscription = server.listen(
        _handleRequest,
        onError: (Object error) {
          Logger.error('Companion server error: $error');
        },
      );
      _attachDisplayListener();
      _sessionTimer = Timer.periodic(
        const Duration(minutes: 10),
        (_) => _pruneSessions(),
      );
      _running = true;
      _error = null;
    } catch (e) {
      Logger.error('Companion start failed: $e');
      await _requestSubscription?.cancel();
      _requestSubscription = null;
      try {
        await _server?.close(force: true);
      } catch (_) {}
      _server = null;
      _sessionTimer?.cancel();
      _sessionTimer = null;
      _detachDisplayListener();
      _running = false;
      _error =
          'Could not start the companion server. Check your network and try again.';
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<HttpServer> _bindServer() async {
    final candidates = <int>{_port, _preferredPort};
    for (var port = _preferredPort; port <= _preferredPort + 9; port++) {
      candidates.add(port);
    }
    candidates.add(0);
    for (final candidate in candidates) {
      try {
        return await HttpServer.bind(
          InternetAddress.anyIPv4,
          candidate,
          shared: false,
        );
      } on SocketException {
        continue;
      }
    }
    throw const SocketException('No free companion port');
  }

  Future<void> _stop() async {
    if (_busy) return;
    _busy = true;
    notifyListeners();
    try {
      await _requestSubscription?.cancel();
      _requestSubscription = null;
      for (final client in List.of(_clients)) {
        try {
          await client.socket.close(
            WebSocketStatus.goingAway,
            'Companion stopped',
          );
        } catch (_) {}
      }
      _clients.clear();
      _sessions.clear();
      _pairAttempts.clear();
      await _server?.close(force: true);
      _server = null;
      _sessionTimer?.cancel();
      _sessionTimer = null;
      _detachDisplayListener();
      _lastSnapshot = null;
      _running = false;
      _error = null;
    } catch (e) {
      Logger.error('Companion stop failed: $e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  void _attachDisplayListener() {
    if (_displayListenerAttached) return;
    DisplaySyncService.instance.addListener(_onDisplayChanged);
    RecentSongSearches.instance.addListener(_onDisplayChanged);
    _displayListenerAttached = true;
  }

  void _detachDisplayListener() {
    if (!_displayListenerAttached) return;
    DisplaySyncService.instance.removeListener(_onDisplayChanged);
    RecentSongSearches.instance.removeListener(_onDisplayChanged);
    _displayListenerAttached = false;
  }

  void _onDisplayChanged() {
    if (!_running) return;
    _broadcastState();
  }

  void _broadcastState() {
    final paired = _clients.where((client) => client.paired).toList();
    if (paired.isEmpty) return;
    final message = _buildStateMessage();
    if (message == _lastSnapshot) return;
    _lastSnapshot = message;
    for (final client in paired) {
      client.send(message);
    }
  }

  String _buildStateMessage() {
    final state = DisplaySyncService.instance.liveState;
    SongItem? song;
    List<LiveSongSlidePayload>? slides;
    if (state.contentType == ContentType.song) {
      final songId = state.activeSongSlide?.songId;
      if (songId != null) {
        song = SongEngine.instance.getSongById(songId);
        if (song != null) {
          slides = SongArrangementService.instance.slides(
            song,
            maxLinesPerSlide: state.theme.slideLines,
          );
        }
      }
    }
    final payload = buildCompanionSnapshot(
      state,
      song: song,
      songSlides: slides,
    );

    final plan = ServiceOrderService.instance.activePlan;
    final activeCue = ServiceOrderService.instance.currentCue;
    final activeIndex = ServiceOrderService.instance.activeCueIndex;
    String nextCueTitle = '';
    if (plan != null &&
        activeIndex >= 0 &&
        activeIndex + 1 < plan.items.length) {
      nextCueTitle = plan.items[activeIndex + 1].title;
    }
    payload['planTitle'] = plan?.title ?? '';
    payload['activeCueId'] = activeCue?.id ?? '';
    payload['activeCueIndex'] = activeIndex;
    payload['nextCueTitle'] = nextCueTitle;
    payload['planRemainingMinutes'] = plan?.remainingDurationMinutes ?? 0;
    payload['stageMessage'] = _stageMessage;
    payload['activeCueTitle'] = activeCue?.title ?? '';

    final alert = state.activeAlert;
    payload['activeAlert'] = alert == null
        ? null
        : {
            'id': alert.id,
            'text': alert.text,
            'style': alert.style,
            'isLive': alert.isLive,
          };
    payload['countdownId'] = state.activeCountdown?.id ?? '';
    payload['countdownTotalSeconds'] = state.activeCountdown?.totalSeconds ?? 0;
    payload['splashId'] = state.churchSplash.id;
    payload['countdownRunning'] =
        state.contentType == ContentType.countdown &&
        (state.activeCountdown?.isRunning ?? false);
    payload['videoPlaying'] = state.isVideoPlaying;
    payload['photoId'] = state.activePhotoPath.isEmpty
        ? ''
        : _mediaId(state.activePhotoPath);
    payload['videoId'] = state.activeVideoPath.isEmpty
        ? ''
        : _mediaId(state.activeVideoPath);
    payload['mediaLabel'] = switch (state.contentType) {
      ContentType.photo => mediaFileName(state.activePhotoPath),
      ContentType.video => mediaFileName(state.activeVideoPath),
      _ => '',
    };
    payload['canUndoAir'] = DisplaySyncService.instance.canUndoAir;
    payload['undoAirLabel'] = DisplaySyncService.instance.undoAirLabel;
    payload['recentSongSearches'] = RecentSongSearches.instance.queries;
    payload['recentAir'] = DisplaySyncService.instance.recentAirEntries
        .map(
          (entry) => {
            'steps': entry.stepsBack,
            'label': entry.label,
            'detail': entry.detail,
          },
        )
        .toList();

    return jsonEncode({'type': 'state', 'state': payload});
  }

  void _sendState(_CompanionClient client) {
    final message = _buildStateMessage();
    _lastSnapshot = message;
    client.send(message);
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final path = request.uri.path;
      if (path == '/ws') {
        if (!WebSocketTransformer.isUpgradeRequest(request)) {
          request.response.statusCode = HttpStatus.badRequest;
          await request.response.close();
          return;
        }
        // Only the companion page served by this server may open a socket.
        // Browsers always send Origin; non-browser clients may omit it.
        final origin = request.headers.value('origin');
        if (origin != null) {
          final originUri = Uri.tryParse(origin);
          final host = request.headers.value('host');
          if (originUri == null ||
              host == null ||
              originUri.authority != host) {
            request.response.statusCode = HttpStatus.forbidden;
            await request.response.close();
            return;
          }
        }
        final remoteAddress =
            request.connectionInfo?.remoteAddress.address ?? 'unknown';
        final socket = await WebSocketTransformer.upgrade(request);
        _acceptClient(socket, remoteAddress);
        return;
      }

      switch (path) {
        case '/':
        case '/index.html':
          await _serveAsset(
            request,
            'assets/companion/index.html',
            'text/html; charset=utf-8',
          );
        case '/companion.css':
          await _serveAsset(
            request,
            'assets/companion/companion.css',
            'text/css; charset=utf-8',
          );
        case '/companion.js':
          await _serveAsset(
            request,
            'assets/companion/companion.js',
            'application/javascript; charset=utf-8',
          );
        case '/manifest.webmanifest':
          await _serveAsset(
            request,
            'assets/companion/manifest.webmanifest',
            'application/manifest+json; charset=utf-8',
          );
        case '/icon-192.png':
        case '/icon-512.png':
        case '/icon-maskable-512.png':
        case '/apple-touch-icon.png':
        case '/favicon.png':
          await _serveBinaryAsset(
            request,
            'assets/companion$path',
            'image/png',
          );
        case '/health':
          request.response.headers.set(
            HttpHeaders.contentTypeHeader,
            'text/plain; charset=utf-8',
          );
          request.response.write('ok');
          await request.response.close();
        case '/media/photo':
        case '/media/thumb':
          await _serveMedia(request, isThumb: path == '/media/thumb');
        default:
          request.response.statusCode = HttpStatus.notFound;
          request.response.write('Not found');
          await request.response.close();
      }
    } catch (e) {
      Logger.error('Companion request failed: $e');
      try {
        request.response.statusCode = HttpStatus.internalServerError;
        await request.response.close();
      } catch (_) {}
    }
  }

  /// Serves one photo or cached video thumbnail to a paired session.
  ///
  /// The browser loads these from `<img>` tags, which cannot send headers, so
  /// the session token travels in the query string. Wrong or expired tokens
  /// get the same 404 as an unknown id: the endpoint never confirms which
  /// media exists to an unpaired caller.
  Future<void> _serveMedia(HttpRequest request, {required bool isThumb}) async {
    final token = request.uri.queryParameters['t'] ?? '';
    final expires = _sessions[token];
    if (expires == null || expires.isBefore(DateTime.now())) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    final path = _mediaPathFor(request.uri.queryParameters['id']);
    if (path == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    String? filePath = path;
    if (isThumb) {
      filePath = VideoThumbnailManager.instance.getCachedThumbnail(path);
      if (filePath == null || filePath.isEmpty) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
    } else if (!MediaEngine.instance.photoList.contains(path)) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }

    final file = File(filePath);
    if (!await file.exists()) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    request.response.headers.set(
      HttpHeaders.contentTypeHeader,
      _mediaContentType(filePath),
    );
    request.response.headers.set('Cache-Control', 'private, max-age=3600');
    request.response.headers.set('X-Content-Type-Options', 'nosniff');
    await file.openRead().pipe(request.response);
  }

  String _mediaContentType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) {
      return 'image/jpeg';
    }
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.bmp')) return 'image/bmp';
    return 'application/octet-stream';
  }

  Future<void> _serveAsset(
    HttpRequest request,
    String asset,
    String contentType,
  ) async {
    // Assets can change between builds (and on a running dev bundle), so
    // never let the bundle's string cache pin an old companion page.
    final data = await rootBundle.loadString(asset, cache: false);
    request.response.headers.set(HttpHeaders.contentTypeHeader, contentType);
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.headers.set('X-Content-Type-Options', 'nosniff');
    request.response.headers.set(
      'Content-Security-Policy',
      "default-src 'self'; connect-src 'self' ws:; img-src 'self' data:; "
          "style-src 'self'; script-src 'self'; base-uri 'none'; "
          "form-action 'self'",
    );
    request.response.write(data);
    await request.response.close();
  }

  Future<void> _serveBinaryAsset(
    HttpRequest request,
    String asset,
    String contentType,
  ) async {
    final data = await rootBundle.load(asset);
    request.response.headers.set(HttpHeaders.contentTypeHeader, contentType);
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.headers.set('X-Content-Type-Options', 'nosniff');
    request.response.add(data.buffer.asUint8List());
    await request.response.close();
  }

  void _acceptClient(WebSocket socket, String remoteAddress) {
    socket.pingInterval = const Duration(seconds: 20);
    final client = _CompanionClient(socket: socket, ip: remoteAddress);
    _clients.add(client);
    client.send(jsonEncode({'type': 'hello', 'requiresPin': true}));
    socket.listen(
      (data) => _handleMessage(client, data),
      onDone: () => _removeClient(client),
      onError: (Object error) {
        Logger.warning('Companion socket error: $error');
        _removeClient(client);
      },
      cancelOnError: true,
    );
    notifyListeners();
  }

  void _removeClient(_CompanionClient client) {
    _clients.remove(client);
    notifyListeners();
  }

  void _handleMessage(_CompanionClient client, dynamic raw) {
    if (raw is! String) return;
    Map<String, dynamic> message;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      message = decoded;
    } catch (_) {
      return;
    }

    switch (message['type']) {
      case 'pair':
        _handlePair(client, message);
      case 'resume':
        _handleResume(client, message);
      case 'mode':
        _handleMode(client, message);
      case 'command':
        unawaited(_handleCommand(client, message));
      case 'rememberSongSearch':
        if (client.paired && client.allowRequest()) {
          RecentSongSearches.instance.remember(
            message['query']?.toString() ?? '',
          );
        }
      case 'searchSongs':
        unawaited(_handleSearchSongs(client, message));
      case 'getSong':
        unawaited(_handleGetSong(client, message));
      case 'searchBible':
        unawaited(_handleSearchBible(client, message));
      case 'getChapter':
        unawaited(_handleGetChapter(client, message));
      case 'getPlan':
        _handleGetPlan(client, message);
      case 'getLibrary':
        unawaited(_handleGetLibrary(client, message));
      case 'getDeck':
        unawaited(_handleGetDeck(client, message));
      case 'getMedia':
        unawaited(_handleGetMedia(client, message));
      case 'getScriptureMeta':
        unawaited(_handleGetScriptureMeta(client, message));
      case 'ping':
        client.send(jsonEncode({'type': 'pong'}));
    }
  }

  void _handlePair(_CompanionClient client, Map<String, dynamic> message) {
    if (client.paired) {
      _sendPaired(client);
      return;
    }
    if (_isPairBlocked(client.ip)) {
      client.send(
        jsonEncode({
          'type': 'error',
          'message': 'Too many attempts. Wait a minute and try again.',
        }),
      );
      return;
    }

    final pin = (message['pin'] ?? '').toString().trim();
    if (pin != _pin) {
      _recordFailedPair(client.ip);
      client.send(
        jsonEncode({
          'type': 'error',
          'message': 'That code did not match. Try again.',
        }),
      );
      return;
    }

    _pairAttempts.remove(client.ip);
    final token = _newToken();
    _sessions[token] = DateTime.now().add(_sessionLifetime);
    client
      ..paired = true
      ..token = token
      ..mode = _validMode(message['mode']) ?? 'stage';
    _sendPaired(client);
    notifyListeners();
  }

  void _handleResume(_CompanionClient client, Map<String, dynamic> message) {
    final token = (message['token'] ?? '').toString();
    final expires = _sessions[token];
    if (token.isEmpty || expires == null || expires.isBefore(DateTime.now())) {
      _sessions.remove(token);
      client.send(jsonEncode({'type': 'pairRequired'}));
      return;
    }
    client
      ..paired = true
      ..token = token
      ..mode = _validMode(message['mode']) ?? 'stage';
    _sendPaired(client);
    notifyListeners();
  }

  void _handleMode(_CompanionClient client, Map<String, dynamic> message) {
    if (!client.paired) return;
    final mode = _validMode(message['mode']);
    if (mode == null || client.mode == mode) return;
    client.mode = mode;
    notifyListeners();
  }

  Future<void> _handleCommand(
    _CompanionClient client,
    Map<String, dynamic> message,
  ) async {
    if (!client.paired) return;
    final action = (message['action'] ?? '').toString();
    if (!_allowedActions.contains(action) || !client.allowCommand()) return;

    switch (action) {
      case 'next':
        await _next();
      case 'prev':
        await _prev();
      case 'black':
        DisplaySyncService.instance.toggleBlack();
      case 'clear':
        DisplaySyncService.instance.toggleClear();
      case 'live':
        DisplaySyncService.instance.toggleLive();
      case 'splash':
        DisplaySyncService.instance.toggleSplash();
      case 'selectSong':
        await _selectSong(message);
      case 'jumpSongSlide':
        await _jumpSongSlide(message);
      case 'selectVerse':
        await _selectVerse(
          message['reference']?.toString(),
          message['translation']?.toString(),
        );
      case 'fireCue':
        await _fireCue(message['cueId']?.toString());
      case 'nextCue':
        await ServiceOrderService.instance.advanceCue();
      case 'prevCue':
        await ServiceOrderService.instance.previousCue();
      case 'toggleCueDone':
        await _toggleCueDone(message['cueId']?.toString());
      case 'stageMessage':
        _setStageMessage(message['text']?.toString() ?? '');
      case 'fireSplash':
        _fireSplash(message['id']?.toString());
      case 'fireCountdown':
        _fireCountdown(message['id']?.toString());
      case 'toggleCountdownPlay':
        DisplaySyncService.instance.toggleCountdownPlay();
      case 'resetCountdown':
        DisplaySyncService.instance.resetCountdown();
      case 'adjustCountdown':
        final raw = message['seconds'];
        final seconds = raw is num
            ? raw.toInt()
            : int.tryParse(raw?.toString() ?? '');
        if (seconds != null) {
          DisplaySyncService.instance.adjustCountdownSeconds(
            seconds.clamp(-300, 300),
          );
        }
      case 'fireAlert':
        _fireAlert(message['id']?.toString());
      case 'quickAlert':
        _fireQuickAlert(message);
      case 'dismissAlert':
        DisplaySyncService.instance.dismissAlert();
      case 'selectPhoto':
        _selectPhoto(message['id']?.toString());
      case 'selectVideo':
        _selectVideo(message['id']?.toString());
      case 'videoPlay':
        DisplaySyncService.instance.playVideo();
      case 'videoPause':
        DisplaySyncService.instance.pauseVideo();
      case 'videoRestart':
        DisplaySyncService.instance.restartVideo();
      case 'undoAir':
        DisplaySyncService.instance.undoAir();
      case 'restoreAir':
        final raw = message['steps'];
        final steps = raw is num
            ? raw.toInt()
            : int.tryParse(raw?.toString() ?? '');
        if (steps != null) {
          DisplaySyncService.instance.restoreAir(steps.clamp(1, 6));
        }
    }
  }

  Future<void> _next() async {
    final state = DisplaySyncService.instance.liveState;
    switch (state.contentType) {
      case ContentType.song:
        DisplaySyncService.instance.nextSongSlide();
      case ContentType.scripture:
        await _onNext?.call();
      default:
        break;
    }
  }

  Future<void> _prev() async {
    final state = DisplaySyncService.instance.liveState;
    switch (state.contentType) {
      case ContentType.song:
        DisplaySyncService.instance.prevSongSlide();
      case ContentType.scripture:
        await _onPrev?.call();
      default:
        break;
    }
  }

  Future<SongItem?> _resolveSong(
    String? songId, {
    String? title,
    String? artist,
    String? key,
  }) async {
    if (songId == null || songId.isEmpty) return null;
    var base = SongEngine.instance.getSongById(songId);
    if (base == null && (title ?? '').trim().isNotEmpty) {
      final cleanKey = (key ?? 'C').trim();
      base = SongItem(
        id: songId,
        title: title!.trim(),
        artist: artist?.trim() ?? '',
        key: cleanKey.isEmpty ? 'C' : cleanKey,
        sections: const [],
      );
    }
    if (base == null) return null;
    return SongEngine.instance.resolveForDisplay(base);
  }

  Future<void> _selectSong(Map<String, dynamic> message) async {
    final song = await _resolveSong(
      message['songId']?.toString(),
      title: message['title']?.toString(),
      artist: message['artist']?.toString(),
      key: message['key']?.toString(),
    );
    if (song == null) return;
    final slides = SongArrangementService.instance.slides(
      song,
      maxLinesPerSlide: DisplaySyncService.instance.state.theme.slideLines,
    );
    if (slides.isNotEmpty) {
      DisplaySyncService.instance.setLiveSongSlide(slides.first);
    }
  }

  Future<void> _jumpSongSlide(Map<String, dynamic> message) async {
    final song = await _resolveSong(
      message['songId']?.toString(),
      title: message['title']?.toString(),
      artist: message['artist']?.toString(),
      key: message['key']?.toString(),
    );
    if (song == null) return;
    final slideIndex = (message['slideIndex'] as num?)?.toInt();
    if (slideIndex == null) return;
    final slides = SongArrangementService.instance.slides(
      song,
      maxLinesPerSlide: DisplaySyncService.instance.state.theme.slideLines,
    );
    for (final slide in slides) {
      if (slide.slideIndex == slideIndex) {
        DisplaySyncService.instance.setLiveSongSlide(slide);
        return;
      }
    }
  }

  Future<void> _selectVerse(String? reference, String? translation) async {
    final ref = reference?.trim() ?? '';
    if (ref.isEmpty) return;
    final verse = await BibleEngine.resolveVerse(
      ref,
      translation: _baseTranslation(translation),
    );
    if (verse != null) DisplaySyncService.instance.setLiveVerse(verse);
  }

  Future<void> _fireCue(String? cueId) async {
    if (cueId == null || cueId.isEmpty) return;
    final plan = ServiceOrderService.instance.activePlan;
    if (plan == null) return;
    for (final cue in plan.items) {
      if (cue.id == cueId) {
        await ServiceOrderService.instance.fireCue(cue);
        return;
      }
    }
  }

  Future<void> _toggleCueDone(String? cueId) async {
    if (cueId == null || cueId.isEmpty) return;
    await ServiceOrderService.instance.toggleCueCompleted(cueId);
  }

  void _setStageMessage(String text) {
    final clean = text.trim();
    _stageMessage = clean.length > 160 ? clean.substring(0, 160) : clean;
    _broadcastState();
    notifyListeners();
  }

  void _fireSplash(String? id) {
    if (id == null || id.isEmpty) return;
    final template = SplashTemplateStore.instance.byId(id);
    if (template == null) return;
    DisplaySyncService.instance.updateChurchSplash(template);
    DisplaySyncService.instance.showSplash();
  }

  void _fireCountdown(String? id) {
    if (id == null || id.isEmpty) return;
    final template = CountdownTemplateStore.instance.byId(id);
    if (template == null) return;
    final ready = template.copyWith(
      remainingSeconds: template.totalSeconds,
      isRunning: true,
      targetEpochMs: countdownTargetEpochMs(
        remainingSeconds: template.totalSeconds,
      ),
    );
    DisplaySyncService.instance.setLiveCountdown(ready);
  }

  void _fireAlert(String? id) {
    if (id == null || id.isEmpty) return;
    final template = AlertTemplateStore.instance.byId(id);
    if (template == null) return;
    DisplaySyncService.instance.setLiveAlert(template);
  }

  /// The phone's own alert composer. Keeps the same palette choices as the
  /// studio editor instead of accepting arbitrary strings, so a remote can
  /// never put an unreadable ticker on the screen.
  void _fireQuickAlert(Map<String, dynamic> message) {
    final text = (message['text'] ?? '').toString().trim();
    if (text.isEmpty) return;
    final style = (message['style'] ?? 'amber').toString().toLowerCase();
    final safeStyle =
        const {'amber', 'crimson', 'blue', 'green'}.contains(style)
        ? style
        : 'amber';
    DisplaySyncService.instance.setLiveAlert(
      AlertItem(
        id: 'remote-${DateTime.now().millisecondsSinceEpoch}',
        text: text.length > 120 ? text.substring(0, 120) : text,
        category: 'Notice',
        style: safeStyle,
      ),
    );
  }

  void _selectPhoto(String? id) {
    final path = _mediaPathFor(id);
    if (path == null) return;
    DisplaySyncService.instance.setLivePhoto(path);
  }

  void _selectVideo(String? id) {
    final path = _mediaPathFor(id);
    if (path == null) return;
    DisplaySyncService.instance.setLiveVideo(path);
  }

  /// Resolves an opaque media id back to a library path. Only files that are
  /// already in the media library can ever be selected, so a remote cannot ask
  /// the server to open an arbitrary path.
  String? _mediaPathFor(String? id) {
    if (id == null || id.isEmpty) return null;
    for (final path in MediaEngine.instance.allPaths) {
      if (_mediaId(path) == id) return path;
    }
    return null;
  }

  static String _mediaId(String path) {
    var hash = 0xcbf29ce484222325;
    for (final unit in path.codeUnits) {
      hash ^= unit;
      hash *= 0x100000001b3;
    }
    return hash.toUnsigned(64).toRadixString(16).padLeft(16, '0');
  }

  Future<void> _handleSearchSongs(
    _CompanionClient client,
    Map<String, dynamic> message,
  ) async {
    if (!client.paired || !client.allowRequest()) return;
    final requestId = message['requestId'];
    final query = (message['query'] ?? '').toString().trim();
    if (query.length < 2) {
      client.send(
        jsonEncode({
          'type': 'searchSongsResult',
          'requestId': requestId,
          'results': const [],
        }),
      );
      return;
    }
    try {
      final reply = await SongEngine.instance.searchSongsAsync(query);
      final sharedTitleIds = SongLibrarySorter.sharedTitleSongIds(
        SongEngine.instance.songs,
      );
      final payload = reply.songs.take(20).map((song) {
        return {
          'id': song.id,
          'title': song.title,
          'artist': song.artist,
          'key': song.key,
          'sharedTitle': sharedTitleIds.contains(song.id),
        };
      }).toList();
      client.send(
        jsonEncode({
          'type': 'searchSongsResult',
          'requestId': requestId,
          'fuzzy': reply.fuzzy,
          'results': payload,
        }),
      );
    } catch (e) {
      Logger.warning('Companion song search failed: $e');
      client.send(
        jsonEncode({
          'type': 'searchSongsResult',
          'requestId': requestId,
          'results': const [],
        }),
      );
    }
  }

  Future<void> _handleGetSong(
    _CompanionClient client,
    Map<String, dynamic> message,
  ) async {
    if (!client.paired || !client.allowRequest()) return;
    final requestId = message['requestId'];
    final songId = (message['songId'] ?? '').toString();
    final song = await _resolveSong(
      songId,
      title: message['title']?.toString(),
      artist: message['artist']?.toString(),
      key: message['key']?.toString(),
    );
    if (song == null) {
      client.send(
        jsonEncode({
          'type': 'songResult',
          'requestId': requestId,
          'song': null,
        }),
      );
      return;
    }
    final slides = SongArrangementService.instance.slides(
      song,
      maxLinesPerSlide: DisplaySyncService.instance.state.theme.slideLines,
    );
    final payload = {
      'id': song.id,
      'title': song.title,
      'artist': song.artist,
      'key': song.key,
      'slides': slides
          .map(
            (slide) => {
              'index': slide.slideIndex,
              'section': slide.displaySectionName,
              'partIndex': slide.partIndex,
              'partCount': slide.partCount,
              'text': _songPreview(slide.lines),
            },
          )
          .toList(),
    };
    client.send(
      jsonEncode({
        'type': 'songResult',
        'requestId': requestId,
        'song': payload,
      }),
    );
  }

  Future<void> _handleSearchBible(
    _CompanionClient client,
    Map<String, dynamic> message,
  ) async {
    if (!client.paired || !client.allowRequest()) return;
    final requestId = message['requestId'];
    final query = (message['query'] ?? '').toString().trim();
    final translation = _baseTranslation(message['translation']?.toString());
    if (query.length < 2) {
      client.send(
        jsonEncode({
          'type': 'bibleSearchResult',
          'requestId': requestId,
          'translation': translation,
          'results': const [],
        }),
      );
      return;
    }

    try {
      final results = <Map<String, dynamic>>[];
      final seen = <String>{};
      void add(VerseItem verse) {
        if (seen.add(verse.reference)) {
          results.add({
            'reference': verse.reference,
            'text': verse.text,
            'translation': BibleEngine.displayTranslationCode(
              verse.translation,
            ),
          });
        }
      }

      if (BibleEngine.parseReferenceString(query) != null) {
        final verse = await BibleEngine.resolveVerse(
          query,
          translation: translation,
        );
        if (verse != null) add(verse);
      }
      if (results.length < 20) {
        final verses = await BibleEngine.searchBible(
          query,
          translation: translation,
          limit: 20,
        );
        for (final verse in verses) {
          if (results.length >= 20) break;
          add(verse);
        }
      }

      client.send(
        jsonEncode({
          'type': 'bibleSearchResult',
          'requestId': requestId,
          'translation': translation,
          'results': results,
        }),
      );
    } catch (e) {
      Logger.warning('Companion Bible search failed: $e');
      client.send(
        jsonEncode({
          'type': 'bibleSearchResult',
          'requestId': requestId,
          'translation': translation,
          'results': const [],
        }),
      );
    }
  }

  Future<void> _handleGetChapter(
    _CompanionClient client,
    Map<String, dynamic> message,
  ) async {
    if (!client.paired || !client.allowRequest()) return;
    final requestId = message['requestId'];
    final book = (message['book'] ?? '').toString();
    final chapter = (message['chapter'] as num?)?.toInt() ?? 0;
    final translation = _baseTranslation(message['translation']?.toString());
    if (book.isEmpty || chapter <= 0) {
      client.send(
        jsonEncode({
          'type': 'chapterResult',
          'requestId': requestId,
          'book': book,
          'chapter': chapter,
          'translation': translation,
          'verses': const [],
        }),
      );
      return;
    }

    try {
      final verses = await BibleEngine.getChapterVerses(
        book,
        chapter,
        translation: translation,
      );
      client.send(
        jsonEncode({
          'type': 'chapterResult',
          'requestId': requestId,
          'book': book,
          'chapter': chapter,
          'translation': translation,
          'verses': verses
              .map(
                (verse) => {
                  'reference': verse.reference,
                  'verse': verse.verse,
                  'text': verse.text,
                },
              )
              .toList(),
        }),
      );
    } catch (e) {
      Logger.warning('Companion chapter load failed: $e');
      client.send(
        jsonEncode({
          'type': 'chapterResult',
          'requestId': requestId,
          'book': book,
          'chapter': chapter,
          'translation': translation,
          'verses': const [],
        }),
      );
    }
  }

  void _handleGetPlan(_CompanionClient client, Map<String, dynamic> message) {
    if (!client.paired) return;
    final requestId = message['requestId'];
    final plan = ServiceOrderService.instance.activePlan;
    final state = DisplaySyncService.instance.liveState;
    final items =
        plan?.items
            .map(
              (cue) => {
                'id': cue.id,
                'type': cue.type.name,
                'title': cue.title,
                'subtitle': cue.subtitle,
                'durationMinutes': cue.durationMinutes,
                'isCompleted': cue.isCompleted,
                'isLive': ServiceOrderService.instance.isCueLive(cue, state),
              },
            )
            .toList() ??
        const <Map<String, dynamic>>[];

    client.send(
      jsonEncode({
        'type': 'planResult',
        'requestId': requestId,
        'plan': {
          'id': plan?.id ?? '',
          'title': plan?.title ?? '',
          'theme': plan?.theme ?? '',
          'leader': plan?.leader ?? '',
          'date': plan?.date ?? '',
          'remainingMinutes': plan?.remainingDurationMinutes ?? 0,
          'activeCueId': ServiceOrderService.instance.currentCue?.id ?? '',
          'items': items,
        },
      }),
    );
  }

  /// Paged song browse for the remote, so a phone can open the library and
  /// scroll instead of having to type a query first.
  Future<void> _handleGetLibrary(
    _CompanionClient client,
    Map<String, dynamic> message,
  ) async {
    if (!client.paired || !client.allowRequest()) return;
    final requestId = message['requestId'];
    final filter = (message['filter'] ?? 'all').toString();
    final offset = (message['offset'] as num?)?.toInt() ?? 0;
    final limit = ((message['limit'] as num?)?.toInt() ?? 40).clamp(1, 80);

    final engine = SongEngine.instance;
    List<SongItem> songs;
    switch (filter) {
      case 'custom':
        songs = SongLibrarySorter.sort(
          songs: engine.customSongs,
          order: SongSortOrder.title,
          usageCount: engine.usageCountFor,
          lastUsedAt: engine.lastUsedAtFor,
        );
      case 'mostUsed':
        songs = SongLibrarySorter.sort(
          songs: engine.songs,
          order: SongSortOrder.mostUsed,
          usageCount: engine.usageCountFor,
          lastUsedAt: engine.lastUsedAtFor,
        );
      case 'recent':
        final used = engine.songs
            .where((song) => engine.lastUsedAtFor(song.id) > 0)
            .toList();
        songs = SongLibrarySorter.sort(
          songs: used,
          order: SongSortOrder.lastSung,
          usageCount: engine.usageCountFor,
          lastUsedAt: engine.lastUsedAtFor,
        );
      default:
        songs = SongLibrarySorter.sort(
          songs: engine.songs,
          order: SongSortOrder.title,
          usageCount: engine.usageCountFor,
          lastUsedAt: engine.lastUsedAtFor,
        );
    }

    final start = offset.clamp(0, songs.length);
    final end = (start + limit).clamp(start, songs.length);
    final sharedTitleIds = SongLibrarySorter.sharedTitleSongIds(
      SongEngine.instance.songs,
    );
    final items = songs.sublist(start, end).map((song) {
      final count = engine.usageCountFor(song.id);
      return {
        'id': song.id,
        'title': song.title,
        'artist': song.artist,
        'key': song.key,
        'sections': song.sections.length,
        'uses': count,
        'lastUsedAt': engine.lastUsedAtFor(song.id),
        'sharedTitle': sharedTitleIds.contains(song.id),
      };
    }).toList();

    client.send(
      jsonEncode({
        'type': 'libraryResult',
        'requestId': requestId,
        'filter': filter,
        'offset': start,
        'total': songs.length,
        'items': items,
      }),
    );
  }

  /// The Service Deck presets the phone can fire: splash templates, countdown
  /// presets and alert tickers, each with its live flag.
  Future<void> _handleGetDeck(
    _CompanionClient client,
    Map<String, dynamic> message,
  ) async {
    if (!client.paired || !client.allowRequest()) return;
    final requestId = message['requestId'];
    try {
      await CountdownTemplateStore.instance.init();
      await AlertTemplateStore.instance.init();
      // The splash store loads itself on first touch; the phone usually gets
      // here first, so wait for that pass instead of answering with an empty
      // deck on the very first open.
      for (var i = 0; i < 20 && !SplashTemplateStore.instance.isLoaded; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    } catch (e) {
      Logger.warning('Companion deck preset load failed: $e');
    }

    final state = DisplaySyncService.instance.liveState;
    final liveSplash = state.churchSplash.id;
    final liveCountdown = state.contentType == ContentType.countdown
        ? state.activeCountdown?.id
        : null;
    final liveAlert = state.activeAlert?.id;
    final countdown = state.activeCountdown;

    client.send(
      jsonEncode({
        'type': 'deckResult',
        'requestId': requestId,
        'splash': SplashTemplateStore.instance.templates
            .map(
              (t) => {
                'id': t.id,
                'name': t.name,
                'tagline': t.tagline,
                'templateLabel': splashTemplateById(t.template).label,
                'isLive':
                    state.contentType == ContentType.splash &&
                    t.id == liveSplash,
              },
            )
            .toList(),
        'countdowns': CountdownTemplateStore.instance.templates
            .map(
              (t) => {
                'id': t.id,
                'title': t.title,
                'subtitle': t.subtitle,
                'totalSeconds': t.totalSeconds,
                'isLive': t.id == liveCountdown,
              },
            )
            .toList(),
        'alerts': AlertTemplateStore.instance.templates
            .map(
              (t) => {
                'id': t.id,
                'text': t.text,
                'category': t.category,
                'style': t.style,
                'isLive': t.id == liveAlert,
              },
            )
            .toList(),
        'liveCountdown': countdown == null || countdown.id != liveCountdown
            ? null
            : {
                'id': countdown.id,
                'isRunning': countdown.isRunning,
                'totalSeconds': countdown.totalSeconds,
              },
      }),
    );
  }

  /// Paged photo / video library for the remote grid. Only opaque ids and
  /// display names cross the wire; the bytes are served separately to a
  /// session that can prove its token.
  Future<void> _handleGetMedia(
    _CompanionClient client,
    Map<String, dynamic> message,
  ) async {
    if (!client.paired || !client.allowRequest()) return;
    final requestId = message['requestId'];
    final type = (message['mediaType'] ?? 'photo').toString() == 'video'
        ? 'video'
        : 'photo';
    final offset = (message['offset'] as num?)?.toInt() ?? 0;
    final limit = ((message['limit'] as num?)?.toInt() ?? 30).clamp(1, 60);
    final paths = type == 'video'
        ? MediaEngine.instance.videoList
        : MediaEngine.instance.photoList;
    final start = offset.clamp(0, paths.length);
    final end = (start + limit).clamp(start, paths.length);
    final items = <Map<String, dynamic>>[];
    for (final path in paths.sublist(start, end)) {
      items.add({
        'id': _mediaId(path),
        'label': mediaFileName(path),
        'thumb': type == 'video'
            ? VideoThumbnailManager.instance.getCachedThumbnail(path) != null
            : true,
      });
    }
    client.send(
      jsonEncode({
        'type': 'mediaResult',
        'requestId': requestId,
        'mediaType': type,
        'offset': start,
        'total': paths.length,
        'items': items,
      }),
    );
  }

  /// Translation list and canonical book table for the remote's scripture
  /// browser. Small and static, so one request covers the whole pane.
  Future<void> _handleGetScriptureMeta(
    _CompanionClient client,
    Map<String, dynamic> message,
  ) async {
    if (!client.paired || !client.allowRequest()) return;
    final requestId = message['requestId'];
    List<String> codes;
    try {
      codes = await BibleEngine.availableTranslations();
    } catch (_) {
      codes = List.of(BibleEngine.offlineTranslations);
    }
    final state = DisplaySyncService.instance.liveState;
    final current = BibleEngine.displayTranslationCode(
      state.activeScripture?.translation ??
          SettingsService.instance.defaultTranslation,
    );
    client.send(
      jsonEncode({
        'type': 'scriptureMetaResult',
        'requestId': requestId,
        'current': current,
        'translations': codes.map((code) {
          final displayCode = BibleEngine.displayTranslationCode(code);
          return {
            'code': displayCode,
            'label': BibleEngine.translationLabel(displayCode),
            'kind': BibleEngine.translationKind(displayCode),
          };
        }).toList(),
        'books': BibleEngine.books
            .map(
              (book) => {
                'name': book.name,
                'chapters': book.chapters,
                'testament': book.isOldTestament ? 'OT' : 'NT',
              },
            )
            .toList(),
      }),
    );
  }

  String _baseTranslation(String? value) {
    var code = (value ?? '').trim().toUpperCase();
    if (code.isEmpty) {
      code =
          DisplaySyncService.instance.liveState.activeScripture?.translation ??
          SettingsService.instance.defaultTranslation;
    }
    if (code.endsWith(' S')) {
      code = code.substring(0, code.length - 2).trim();
    }
    return BibleEngine.displayTranslationCode(code.isEmpty ? 'KJV' : code);
  }

  String _songPreview(List<String> lines) {
    if (lines.isEmpty) return '';
    final run = DisplayThemeRenderer.collapseAndParseLyrics(lines).first;
    return run.parsed.hasTranslation ? run.parsed.primary : run.line;
  }

  void _sendPaired(_CompanionClient client) {
    client.send(
      jsonEncode({
        'type': 'paired',
        'token': client.token,
        'mode': client.mode,
      }),
    );
    _sendState(client);
  }

  bool _isPairBlocked(String ip) {
    final attempt = _pairAttempts[ip];
    if (attempt == null) return false;
    if (DateTime.now().difference(attempt.first) > _pairWindow) {
      _pairAttempts.remove(ip);
      return false;
    }
    return attempt.count >= _maxPairAttempts;
  }

  void _recordFailedPair(String ip) {
    final now = DateTime.now();
    final attempt = _pairAttempts[ip];
    if (attempt == null || now.difference(attempt.first) > _pairWindow) {
      _pairAttempts[ip] = (count: 1, first: now);
    } else {
      _pairAttempts[ip] = (count: attempt.count + 1, first: attempt.first);
    }
  }

  void _pruneSessions() {
    final now = DateTime.now();
    _sessions.removeWhere((_, expires) => expires.isBefore(now));
    _pairAttempts.removeWhere(
      (_, attempt) => now.difference(attempt.first) > _pairWindow,
    );
  }

  String _newPin() => (1000 + Random.secure().nextInt(9000)).toString();

  String _newToken() {
    final random = Random.secure();
    return base64UrlEncode(List<int>.generate(32, (_) => random.nextInt(256)));
  }

  String? _validMode(dynamic value) {
    final mode = value?.toString();
    return mode == 'stage' || mode == 'remote' ? mode : null;
  }

  Future<List<String>> _findAddresses() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
        includeLinkLocal: false,
      );
      final addresses = <({String name, String address})>[];
      for (final interface in interfaces) {
        final name = interface.name.toLowerCase();
        for (final address in interface.addresses) {
          if (address.type == InternetAddressType.IPv4 &&
              !address.isLoopback &&
              !addresses.any((item) => item.address == address.address)) {
            addresses.add((name: name, address: address.address));
          }
        }
      }
      addresses.sort((a, b) {
        final score = _addressScore(
          a.name,
          a.address,
        ).compareTo(_addressScore(b.name, b.address));
        if (score != 0) return score;
        return a.address.compareTo(b.address);
      });
      return addresses.map((item) => item.address).toList();
    } catch (e) {
      Logger.warning('Companion address lookup failed: $e');
      return const [];
    }
  }

  /// Ranks the addresses the operator is most likely to want first.
  ///
  /// A real Wi-Fi/Ethernet address beats a virtual adapter, and Docker's
  /// default 172.17 bridge must never outrank the church network just because
  /// it is private and sorts first. VPN and container interfaces stay in the
  /// list so a church that runs Chancel over one can still pick it.
  int _addressScore(String interfaceName, String address) {
    var score = 0;
    if (interfaceName.contains('docker') ||
        interfaceName.contains('veth') ||
        interfaceName.startsWith('br-') ||
        interfaceName.contains('virbr') ||
        interfaceName.contains('vmnet') ||
        interfaceName.contains('utun') ||
        interfaceName.contains('tailscale') ||
        interfaceName.contains('zt')) {
      score += 10;
    } else if (interfaceName.startsWith('wl') ||
        interfaceName.contains('wlan') ||
        interfaceName.contains('wi-fi') ||
        interfaceName.startsWith('en') ||
        interfaceName.startsWith('eth')) {
      score -= 2;
    }
    if (_isPrivate(address)) score -= 1;
    if (address.startsWith('172.17.')) score += 5;
    return score;
  }

  bool _isPrivate(String address) {
    final parts = address.split('.').map(int.tryParse).toList();
    if (parts.length != 4 || parts.any((part) => part == null)) return false;
    final first = parts[0]!;
    final second = parts[1]!;
    return first == 10 ||
        (first == 192 && second == 168) ||
        (first == 172 && second >= 16 && second <= 31);
  }
}

class _CompanionClient {
  final WebSocket socket;
  final String ip;
  bool paired = false;
  String? token;
  String mode = 'stage';
  DateTime _commandWindow = DateTime.fromMillisecondsSinceEpoch(0);
  int _commandCount = 0;
  DateTime _requestWindow = DateTime.fromMillisecondsSinceEpoch(0);
  int _requestCount = 0;

  _CompanionClient({required this.socket, required this.ip});

  void send(String message) {
    try {
      socket.add(message);
    } catch (_) {}
  }

  /// A burst guard, not a security boundary: a stuck phone should not be able
  /// to flood the projector with slide commands.
  bool allowCommand() {
    final now = DateTime.now();
    if (now.difference(_commandWindow) > const Duration(seconds: 2)) {
      _commandWindow = now;
      _commandCount = 0;
    }
    _commandCount++;
    return _commandCount <= 20;
  }

  /// Search and chapter lookups are heavier than transport commands. Keep a
  /// separate, tighter window so a looping client cannot hammer SQLite.
  bool allowRequest() {
    final now = DateTime.now();
    if (now.difference(_requestWindow) > const Duration(seconds: 2)) {
      _requestWindow = now;
      _requestCount = 0;
    }
    _requestCount++;
    return _requestCount <= 12;
  }
}

const Set<String> _allowedActions = {
  'next',
  'prev',
  'black',
  'clear',
  'live',
  'splash',
  'selectSong',
  'jumpSongSlide',
  'selectVerse',
  'fireCue',
  'nextCue',
  'prevCue',
  'toggleCueDone',
  'stageMessage',
  'fireSplash',
  'fireCountdown',
  'toggleCountdownPlay',
  'resetCountdown',
  'adjustCountdown',
  'fireAlert',
  'quickAlert',
  'dismissAlert',
  'selectPhoto',
  'selectVideo',
  'videoPlay',
  'videoPause',
  'videoRestart',
  'undoAir',
  'restoreAir',
};

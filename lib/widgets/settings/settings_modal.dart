import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../../services/bible_engine.dart';
import '../../services/deepgram_live_service.dart';
import '../../services/display_sync.dart';
import '../../services/extension_service.dart';
import '../../services/idle_return_service.dart';
import '../../services/settings_service.dart';
import '../../services/theme_service.dart';
import '../glass_widgets.dart';
import 'settings_arrow_nav_scope.dart';
import 'settings_search_index.dart';
import 'settings_appearance_section.dart';
import 'settings_correction_section.dart';
import 'settings_data_section.dart';
import 'settings_extensions_section.dart';
import 'settings_general_section.dart';
import 'settings_giving_section.dart';
import 'settings_projector_section.dart';
import 'settings_songs_section.dart';
import 'settings_speech_section.dart';

class SettingsModal extends StatefulWidget {
  final ValueChanged<List<String>>? onSaved;

  /// Opens the dialog on the pane holding this credential and puts the caret
  /// in the field itself, for the "you need a key for X" gates. Null (the
  /// header cog, Ctrl+S) opens on Appearance.
  final SettingsFocusTarget? initialFocus;

  /// Notified after the song library is merged from the Songs pane, so a
  /// caller with a live song view behind the dialog can refresh it.
  final VoidCallback? onLibraryChanged;

  const SettingsModal({
    super.key,
    this.onSaved,
    this.initialFocus,
    this.onLibraryChanged,
  });

  static Future<void> show(
    BuildContext context, {
    ValueChanged<List<String>>? onSaved,
    SettingsFocusTarget? initialFocus,
    VoidCallback? onLibraryChanged,
  }) {
    return showDialog(
      context: context,
      barrierColor: ChancelColors.modalBarrier,
      builder: (ctx) => SettingsModal(
        onSaved: onSaved,
        initialFocus: initialFocus,
        onLibraryChanged: onLibraryChanged,
      ),
    );
  }

  @override
  State<SettingsModal> createState() => _SettingsModalState();
}

class _SettingsModalState extends State<SettingsModal> {
  /// One search field, in the modal header. Panes never own their own search.
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _searchQuery = '';

  /// The single scroll region for the content side. Keeping this at the modal
  /// level is what makes mouse wheel, trackpad and keyboard paging behave the
  /// same on every pane.
  final ScrollController _paneController = ScrollController();

  /// Which pane the right-hand side is showing, and which tab of the speech
  /// pane is open. The two are separate so a search hit or a key gate can land
  /// directly on AI Correction without duplicating the pane in the rail.
  late SettingsSectionId _selectedSection;
  late SettingsSpeechTab _speechTab;

  /// Caret targets for the two API key inputs. Owned here so the dialog can
  /// drive focus without a GlobalKey.
  final FocusNode _deepgramKeyFocusNode = FocusNode();
  final FocusNode _correctionKeyFocusNode = FocusNode();

  late final TextEditingController _keyController;
  late final TextEditingController _correctionKeyController;
  late final TextEditingController _correctionBaseUrlController;
  late final TextEditingController _correctionModelController;
  late final TextEditingController _givingBankNameController;
  late final TextEditingController _givingAccountNameController;
  late final TextEditingController _givingAccountNumberController;
  late final TextEditingController _givingRoutingNumberController;
  late final TextEditingController _givingIbanController;
  late final TextEditingController _givingSwiftController;
  late final TextEditingController _givingUrlController;
  late final TextEditingController _givingCryptoAddressController;
  late GivingMethod _givingMethod;
  late BankRegion _givingBankRegion;
  late String _givingCryptoAsset;
  late String _givingCryptoNetwork;
  late bool _correctionEnabled;
  late bool _idleReturnEnabled;
  late int _idleMinutes;
  late double _hypothesisThreshold;
  late int _slideLines;
  late String _micDeviceId;
  late String _micDeviceLabel;
  late double _micGain;
  List<InputDevice> _micDevices = const [];

  /// Capture settings persist on tap (a mic choice is not something to lose
  /// because the dialog was dismissed), so their changes are tracked here
  /// solely to report them in the save toast.
  final List<String> _immediateChanges = [];

  late String _defaultTranslation;
  late String _searchTranslation;
  late String _correctionProvider;
  late ThemeMode _selectedThemeMode;
  late AccentPreset _selectedAccent;

  // Values applied immediately by their panes; restored if the operator
  // presses Cancel instead of Save.
  ThemeMode? _originalThemeMode;
  AccentPreset? _originalAccent;
  int? _originalSlideLines;
  bool? _originalIdleReturn;
  double? _originalMicGain;
  List<String> _translations = const [];

  @override
  void initState() {
    super.initState();
    // Ctrl+F must work even after focus has been dropped by clicking a
    // non-focusable row. A route-level key handler does not depend on where
    // focus happens to sit.
    HardwareKeyboard.instance.addHandler(_handleShortcutKey);
    final settings = SettingsService.instance;
    _selectedSection =
        widget.initialFocus?.section ?? SettingsSectionId.appearance;
    _speechTab = widget.initialFocus?.speechTab ?? SettingsSpeechTab.microphone;
    _keyController = TextEditingController(text: settings.deepgramApiKey);
    final giving = settings.giving;
    _givingMethod = giving.method;
    _givingBankRegion = giving.bankRegion;
    _givingCryptoAsset = giving.cryptoAsset;
    _givingCryptoNetwork = giving.cryptoNetwork;
    _givingBankNameController = TextEditingController(text: giving.bankName);
    _givingAccountNameController = TextEditingController(
      text: giving.accountName,
    );
    _givingAccountNumberController = TextEditingController(
      text: giving.accountNumber,
    );
    _givingRoutingNumberController = TextEditingController(
      text: giving.routingNumber,
    );
    _givingIbanController = TextEditingController(text: giving.iban);
    _givingSwiftController = TextEditingController(text: giving.swiftCode);
    _givingUrlController = TextEditingController(text: giving.link);
    _givingCryptoAddressController = TextEditingController(
      text: giving.cryptoAddress,
    );
    _defaultTranslation = BibleEngine.displayTranslationCode(
      settings.defaultTranslation,
    );
    _searchTranslation = settings.searchTranslation;
    _originalThemeMode = AppThemeService.instance.themeMode;
    _originalAccent = AppThemeService.instance.accent;
    _selectedThemeMode = _originalThemeMode!;
    _selectedAccent = _originalAccent!;
    _correctionKeyController = TextEditingController(
      text: settings.correctionApiKey,
    );
    _correctionBaseUrlController = TextEditingController(
      text: settings.correctionBaseUrl,
    );
    _correctionModelController = TextEditingController(
      text: settings.correctionModel,
    );
    _correctionEnabled = settings.correctionEnabled;
    _originalIdleReturn = IdleReturnService.instance.isEnabled;
    _idleReturnEnabled = _originalIdleReturn!;
    _idleMinutes = IdleReturnService.instance.minutes;
    _hypothesisThreshold = settings.hypothesisThreshold;
    _originalSlideLines = DisplaySyncService.instance.state.theme.slideLines;
    _slideLines = _originalSlideLines!;
    _micDeviceId = settings.micDeviceId;
    _micDeviceLabel = settings.micDeviceLabel;
    _originalMicGain = settings.micGain;
    _micGain = _originalMicGain!;
    unawaited(_scanMicrophones());
    ExtensionService.instance.addListener(_reloadTranslations);
    unawaited(_reloadTranslations());

    final match = kCorrectionProviderPresets.entries.where(
      (e) =>
          e.value.baseUrl == settings.correctionBaseUrl &&
          e.value.model == settings.correctionModel,
    );
    _correctionProvider = match.isNotEmpty ? match.first.key : 'Custom';

    // Put the caret in the field the operator came for. Deferred a frame
    // because the pane has to exist first, and the correction key input is
    // disabled while its toggle is off — that request is a harmless no-op
    // there, and the pane itself still explains the toggle.
    final focusTarget = widget.initialFocus;
    if (focusTarget != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _focusNodeFor(focusTarget).requestFocus();
      });
    }
  }

  /// The input a [SettingsFocusTarget] refers to. Exhaustive switch, so adding
  /// a credential without wiring its field is a compile error rather than a
  /// silently unfocusable dialog.
  FocusNode _focusNodeFor(SettingsFocusTarget target) => switch (target) {
    SettingsFocusTarget.deepgramKey => _deepgramKeyFocusNode,
    SettingsFocusTarget.correctionKey => _correctionKeyFocusNode,
  };

  /// Enumerates input devices for the picker. Failures are non-fatal: the
  /// picker keeps working with the system-default row.
  Future<void> _scanMicrophones() async {
    final devices = await DeepgramLiveService.listMicrophones();
    if (!mounted) return;
    setState(() => _micDevices = devices);
  }

  void _onMicDeviceChanged(InputDevice? device) {
    final id = device?.id ?? '';
    final label = device?.label ?? '';
    if (id == _micDeviceId) return;
    _micDeviceId = id;
    _micDeviceLabel = label;
    SettingsService.instance.setMicDevice(id: id, label: label);
    if (!_immediateChanges.contains('Microphone')) {
      _immediateChanges.add('Microphone');
    }
    setState(() {});
  }

  void _onMicGainChanged(double value) {
    final clamped = SettingsService.normalizeMicGain(value);
    if (clamped == _micGain) return;
    _micGain = clamped;
    SettingsService.instance.micGain = clamped;
    if (!_immediateChanges.contains('Input Gain')) {
      _immediateChanges.add('Input Gain');
    }
    setState(() {});
  }

  void _onProviderChanged(String? provider) {
    if (provider == null || provider == 'Custom') {
      setState(() => _correctionProvider = 'Custom');
      return;
    }
    final preset = kCorrectionProviderPresets[provider]!;
    setState(() {
      _correctionProvider = provider;
      _correctionBaseUrlController.text = preset.baseUrl;
      _correctionModelController.text = preset.model;
      _correctionKeyController.clear();
    });
  }

  bool _handleShortcutKey(KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    final isFind =
        event.logicalKey == LogicalKeyboardKey.keyF &&
        (keyboard.isControlPressed || keyboard.isMetaPressed);
    if (!isFind) return false;
    _searchFocusNode.requestFocus();
    return true;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleShortcutKey);
    _paneController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    _keyController.dispose();
    _correctionKeyController.dispose();
    _correctionBaseUrlController.dispose();
    _correctionModelController.dispose();
    _givingBankNameController.dispose();
    _givingAccountNameController.dispose();
    _givingAccountNumberController.dispose();
    _givingRoutingNumberController.dispose();
    _givingIbanController.dispose();
    _givingSwiftController.dispose();
    _givingUrlController.dispose();
    _givingCryptoAddressController.dispose();
    _deepgramKeyFocusNode.dispose();
    _correctionKeyFocusNode.dispose();
    ExtensionService.instance.removeListener(_reloadTranslations);
    super.dispose();
  }

  Future<void> _handleSave() async {
    final settings = SettingsService.instance;
    final themeService = AppThemeService.instance;

    final key = _keyController.text.trim();
    final correctionKey = _correctionKeyController.text.trim();
    final correctionBaseUrl = _correctionBaseUrlController.text.trim();
    final correctionModel = _correctionModelController.text.trim();
    final giving = GivingDetails(
      method: _givingMethod,
      bankRegion: _givingBankRegion,
      bankName: _givingBankNameController.text,
      accountName: _givingAccountNameController.text,
      accountNumber: _givingAccountNumberController.text,
      routingNumber: _givingRoutingNumberController.text,
      iban: _givingIbanController.text,
      swiftCode: _givingSwiftController.text,
      link: _givingUrlController.text,
      cryptoAsset: _givingCryptoAsset,
      cryptoNetwork: _givingCryptoNetwork,
      cryptoAddress: _givingCryptoAddressController.text,
    ).normalized();
    final givingError = giving.validationError;
    if (givingError != null) {
      // Keep the modal open on the field that needs attention instead of
      // saving giving details the slide would silently ignore.
      _openSection(SettingsSectionId.giving);
      GlassSnackbar.show(
        context,
        type: SnackType.error,
        title: 'Check the church giving details',
        message: givingError,
      );
      return;
    }

    final List<String> changes = [..._immediateChanges];

    if (settings.deepgramApiKey != key) {
      changes.add('Deepgram Key');
    }
    if (settings.defaultTranslation != _defaultTranslation) {
      changes.add('Default Translation ($_defaultTranslation)');
    }
    if (settings.searchTranslation != _searchTranslation) {
      changes.add('Search Index ($_searchTranslation)');
    }
    if (themeService.themeMode != _selectedThemeMode) {
      final modeName = switch (_selectedThemeMode) {
        ThemeMode.system => 'System Theme',
        ThemeMode.dark => 'Dark Theme',
        ThemeMode.light => 'Light Theme',
      };
      changes.add(modeName);
    }
    if (themeService.accent != _selectedAccent) {
      changes.add('${_selectedAccent.label} Accent');
    }
    if (settings.correctionEnabled != _correctionEnabled) {
      changes.add(
        _correctionEnabled ? 'AI Correction Enabled' : 'AI Correction Disabled',
      );
    }
    if (settings.correctionApiKey != correctionKey ||
        settings.correctionBaseUrl != correctionBaseUrl ||
        settings.correctionModel != correctionModel) {
      changes.add('AI Model & Key');
    }
    if (settings.giving != giving) {
      changes.add('Church Giving Details');
    }

    await settings.saveAll(
      deepgramKey: key,
      correctionKey: correctionKey,
      autoPush: settings.autoPush,
      translation: _defaultTranslation,
      searchTranslation: _searchTranslation,
      correctionBaseUrl: correctionBaseUrl,
      correctionModel: correctionModel,
      correctionEnabled: _correctionEnabled,
      hypothesisThreshold: _hypothesisThreshold,
    );

    await themeService.setThemeMode(_selectedThemeMode);
    await themeService.setAccent(_selectedAccent);

    settings.giving = giving;
    DisplaySyncService.instance.setGiving(giving);

    widget.onSaved?.call(changes);
    if (mounted) Navigator.of(context).pop();
  }

  /// Builds one settings pane by id. The panes are stateless and read their
  /// state from this modal.
  Widget _sectionFor(SettingsSectionId id) {
    switch (id) {
      case SettingsSectionId.appearance:
        return SettingsAppearanceSection(
          selectedThemeMode: _selectedThemeMode,
          onThemeModeChanged: (mode) {
            setState(() => _selectedThemeMode = mode);
            AppThemeService.instance.setThemeMode(mode);
          },
          selectedAccent: _selectedAccent,
          onAccentChanged: (preset) {
            setState(() => _selectedAccent = preset);
            AppThemeService.instance.setAccent(preset);
          },
        );
      case SettingsSectionId.speech:
        if (_speechTab == SettingsSpeechTab.correction) {
          return CorrectionSettingsSection(
            correctionEnabled: _correctionEnabled,
            onCorrectionEnabledChanged: (v) =>
                setState(() => _correctionEnabled = v),
            keyController: _correctionKeyController,
            keyFocusNode: _correctionKeyFocusNode,
            provider: _correctionProvider,
            onProviderChanged: _onProviderChanged,
            modelController: _correctionModelController,
            baseUrlController: _correctionBaseUrlController,
          );
        }
        return SettingsSpeechSection(
          keyController: _keyController,
          keyFocusNode: _deepgramKeyFocusNode,
          hypothesisThreshold: _hypothesisThreshold,
          onThresholdChanged: (v) => setState(() => _hypothesisThreshold = v),
          micDevices: _micDevices,
          micDeviceId: _micDeviceId,
          micDeviceLabel: _micDeviceLabel,
          micGain: _micGain,
          onMicDeviceChanged: _onMicDeviceChanged,
          onMicGainChanged: _onMicGainChanged,
          onRefreshMics: _scanMicrophones,
        );
      case SettingsSectionId.general:
        return SettingsGeneralSection(
          defaultTranslation: _defaultTranslation,
          searchTranslation: _searchTranslation,
          translations: _translations,
          onTranslationChanged: (v) {
            if (v != null) setState(() => _defaultTranslation = v);
          },
          onSearchTranslationChanged: (v) {
            if (v != null) setState(() => _searchTranslation = v);
          },
        );
      case SettingsSectionId.projector:
        return SettingsProjectorSection(
          slideLines: _slideLines,
          // Committed immediately, like the mic rows: "how many lines fit on
          // a slide" is judged against the projector, and an operator who has
          // to Save to see it cannot judge it at all.
          onSlideLinesChanged: (v) {
            setState(() => _slideLines = v);
            final sync = DisplaySyncService.instance;
            sync.updateTheme(sync.state.theme.copyWith(slideLines: v));
            if (!_immediateChanges.contains('Lines Per Slide')) {
              _immediateChanges.add('Lines Per Slide');
            }
          },
          idleReturnEnabled: _idleReturnEnabled,
          idleMinutes: _idleMinutes,
          onIdleReturnChanged: (v) {
            setState(() => _idleReturnEnabled = v);
            IdleReturnService.instance.setEnabled(v);
          },
          onIdleMinutesChanged: (v) {
            setState(() => _idleMinutes = v);
            IdleReturnService.instance.setMinutes(v);
          },
        );
      case SettingsSectionId.songs:
        return SettingsSongsSection(onLibraryChanged: widget.onLibraryChanged);
      case SettingsSectionId.extensions:
        return const SettingsExtensionsSection();
      case SettingsSectionId.giving:
        return SettingsGivingSection(
          method: _givingMethod,
          bankRegion: _givingBankRegion,
          bankNameController: _givingBankNameController,
          accountNameController: _givingAccountNameController,
          accountNumberController: _givingAccountNumberController,
          routingNumberController: _givingRoutingNumberController,
          ibanController: _givingIbanController,
          swiftController: _givingSwiftController,
          urlController: _givingUrlController,
          cryptoAddressController: _givingCryptoAddressController,
          cryptoAsset: _givingCryptoAsset,
          cryptoNetwork: _givingCryptoNetwork,
          onMethodChanged: (value) => setState(() => _givingMethod = value),
          onBankRegionChanged: (value) =>
              setState(() => _givingBankRegion = value),
          onCryptoAssetChanged: (value) => setState(() {
            _givingCryptoAsset = value;
            _givingCryptoNetwork = GivingDetails.defaultCryptoNetwork(value);
          }),
          onCryptoNetworkChanged: (value) =>
              setState(() => _givingCryptoNetwork = value),
        );
      case SettingsSectionId.data:
        return const SettingsDataSection();
    }
  }

  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value);
    if (_paneController.hasClients) _paneController.jumpTo(0);
  }

  void _openSection(SettingsSectionId id, {SettingsSpeechTab? speechTab}) {
    setState(() {
      _selectedSection = id;
      // A rail click on the speech pane keeps the open tab; search hits and
      // key gates pass the tab they need explicitly.
      _speechTab =
          speechTab ??
          (id == SettingsSectionId.speech
              ? _speechTab
              : SettingsSpeechTab.microphone);
      _searchQuery = '';
      _searchController.clear();
    });
    if (_paneController.hasClients) _paneController.jumpTo(0);
  }

  void _openFirstMatch() {
    final matches = matchSettingsSections(_searchQuery);
    if (matches.isNotEmpty) {
      _openSection(matches.first.id, speechTab: matches.first.speechTab);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final screen = MediaQuery.sizeOf(context);
    // A workspace, not a confirmation box: close to the old height, but the
    // width is deliberately narrower so rows stop reading as stretched bands.
    final width = (screen.width - 96).clamp(920.0, 1150.0);
    final height = (screen.height - 64).clamp(600.0, 900.0);
    final current = kSettingsSections.firstWhere(
      (s) => s.id == _selectedSection,
    );

    return SettingsArrowNavScope(
      onChanged: () => setState(() {}),
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: width,
            height: height,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: colors.borderGlass),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(140),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: Column(
              children: [
                _buildTopBar(colors),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(width: 252, child: _buildSectionRail(colors)),
                      Container(width: 1, color: colors.divider),
                      Expanded(child: _buildPane(colors, current)),
                    ],
                  ),
                ),
                _buildFooter(colors),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Title and the one settings search, together at the top of the window.
  Widget _buildTopBar(ChancelColors colors) {
    return Container(
      height: 84,
      padding: const EdgeInsets.symmetric(horizontal: 26),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.divider)),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colors.primary.withAlpha(30),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.primary.withAlpha(70)),
            ),
            child: Icon(Icons.tune, color: colors.primary, size: 19),
          ),
          const SizedBox(width: 13),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'Chancel Settings',
                style: OutfitStyle.get(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                'Sound, scripture and screen',
                style: OutfitStyle.get(
                  fontSize: 13,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(width: 28),
          // Search sits beside the title, where the eye already is, rather
          // than pinned to the far corner. The keycap inside the field makes
          // the Ctrl+F path visible before anyone hovers for a tooltip.
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: SizedBox(
                  height: 42,
                  child: Tooltip(
                    message:
                        'Search settings  ·  '
                        '${Theme.of(context).platform == TargetPlatform.macOS ? '⌘' : 'Ctrl+'}F',
                    waitDuration: const Duration(milliseconds: 450),
                    child: GlassSearchField(
                      controller: _searchController,
                      focusNode: _searchFocusNode,
                      hintText: 'Search settings or a section',
                      fontSize: 13.5,
                      onChanged: _onSearchChanged,
                      onSubmitted: _openFirstMatch,
                      suffixHint: _searchShortcutHint(colors),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          GlassIconButton(
            icon: Icons.close,
            tooltip: 'Close settings',
            size: 38,
            iconSize: 18,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _searchShortcutHint(ChancelColors colors) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: colors.surfaceVariant,
          border: Border.all(color: colors.borderSubtle),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          '${Theme.of(context).platform == TargetPlatform.macOS ? '⌘' : 'Ctrl'} F',
          style: OutfitStyle.get(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.3,
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }

  /// Left rail: one row per pane, no labels competing with the pane title.
  Widget _buildSectionRail(ChancelColors colors) {
    return Container(
      color: colors.surfaceVariant.withAlpha(context.isDark ? 50 : 80),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          for (final section in kSettingsSections) _railRow(colors, section),
        ],
      ),
    );
  }

  Widget _railRow(ChancelColors colors, SettingsSectionInfo section) {
    final isSelected = section.id == _selectedSection;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _openSection(section.id, speechTab: section.speechTab),
          borderRadius: BorderRadius.circular(10),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: isSelected
                  ? colors.primary.withAlpha(context.isDark ? 30 : 18)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected
                    ? colors.primary.withAlpha(90)
                    : Colors.transparent,
              ),
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 140),
                  width: 3,
                  height: 18,
                  decoration: BoxDecoration(
                    color: isSelected ? colors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  section.icon,
                  size: 17,
                  color: isSelected ? colors.primary : colors.textSecondary,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    section.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: OutfitStyle.get(
                      fontSize: 13.5,
                      fontWeight: isSelected
                          ? FontWeight.w800
                          : FontWeight.w600,
                      color: isSelected
                          ? colors.textPrimary
                          : colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _reloadTranslations() async {
    final codes = await BibleEngine.availableTranslations();
    if (mounted) setState(() => _translations = codes);
  }

  void _cancel() {
    // Some panes apply changes immediately for live preview. Undo those on
    // Cancel so the dialog behaves like a normal modal.
    unawaited(() async {
      if (_originalThemeMode != null) {
        await AppThemeService.instance.setThemeMode(_originalThemeMode!);
      }
      if (_originalAccent != null) {
        await AppThemeService.instance.setAccent(_originalAccent!);
      }
    }());
    if (_originalSlideLines != null) {
      final sync = DisplaySyncService.instance;
      sync.updateTheme(
        sync.state.theme.copyWith(slideLines: _originalSlideLines!),
      );
    }
    if (_originalIdleReturn != null) {
      IdleReturnService.instance.setEnabled(_originalIdleReturn!);
    }
    if (_originalMicGain != null) {
      SettingsService.instance.micGain = _originalMicGain!;
    }
    Navigator.of(context).pop();
  }

  Widget _buildPane(ChancelColors colors, SettingsSectionInfo current) {
    final searching = _searchQuery.trim().isNotEmpty;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 22, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (searching)
            _buildSearchHeader(colors)
          else if (_selectedSection != SettingsSectionId.speech)
            _buildPaneHeader(colors, current),
          if (!searching && _selectedSection == SettingsSectionId.speech) ...[
            _buildSpeechTabs(colors),
            const SizedBox(height: 20),
          ] else
            const SizedBox(height: 18),
          Expanded(
            child: _scrollablePane(
              searching
                  ? _buildSearchResults(colors)
                  : _sectionFor(_selectedSection),
            ),
          ),
        ],
      ),
    );
  }

  /// Two tabs inside the speech pane. They are the first thing in the pane —
  /// no title above them — because the mic and the correction pass are one
  /// pipeline, and this control is the pane's identity. Each half carries a
  /// one-line description so the operator knows what lives behind it before
  /// clicking.
  Widget _buildSpeechTabs(ChancelColors colors) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceVariant.withAlpha(context.isDark ? 60 : 90),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.borderSubtle),
      ),
      child: Row(
        children: [
          Expanded(
            child: _speechTabTile(
              colors,
              tab: SettingsSpeechTab.microphone,
              icon: Icons.mic_none_rounded,
              label: 'Microphone & Speech',
              caption: 'Deepgram key · mic · detection',
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _speechTabTile(
              colors,
              tab: SettingsSpeechTab.correction,
              icon: Icons.auto_fix_high_outlined,
              label: 'AI Correction',
              caption: 'Provider · model · clean transcript',
            ),
          ),
        ],
      ),
    );
  }

  Widget _speechTabTile(
    ChancelColors colors, {
    required SettingsSpeechTab tab,
    required IconData icon,
    required String label,
    required String caption,
  }) {
    final selected = _speechTab == tab;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          if (_speechTab == tab) return;
          setState(() => _speechTab = tab);
          if (_paneController.hasClients) _paneController.jumpTo(0);
        },
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 13),
          decoration: BoxDecoration(
            gradient: selected
                ? LinearGradient(
                    colors: [
                      colors.goldPrimary.withAlpha(context.isDark ? 32 : 20),
                      colors.goldPrimary.withAlpha(context.isDark ? 10 : 6),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? colors.goldPrimary.withAlpha(120)
                  : Colors.transparent,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: colors.goldPrimary.withAlpha(22),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: selected
                      ? colors.goldPrimary.withAlpha(context.isDark ? 36 : 24)
                      : colors.surfaceGlass.withAlpha(context.isDark ? 28 : 60),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(
                    color: selected
                        ? colors.goldPrimary.withAlpha(100)
                        : colors.borderSubtle,
                  ),
                ),
                child: Icon(
                  icon,
                  size: 17,
                  color: selected ? colors.goldPrimary : colors.textSecondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OutfitStyle.get(
                        fontSize: 13.5,
                        fontWeight: selected
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: selected
                            ? colors.textPrimary
                            : colors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: OutfitStyle.get(
                        fontSize: 11.5,
                        color: selected
                            ? colors.textSecondary
                            : colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPaneHeader(ChancelColors colors, SettingsSectionInfo current) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: colors.primary.withAlpha(context.isDark ? 28 : 16),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(current.icon, size: 18, color: colors.primary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                current.title,
                style: OutfitStyle.get(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                current.subtitle,
                style: OutfitStyle.get(
                  fontSize: 13.5,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSearchHeader(ChancelColors colors) {
    final count = matchSettingsSections(_searchQuery).length;
    return Row(
      children: [
        Icon(Icons.search, size: 20, color: colors.primary),
        const SizedBox(width: 10),
        Text(
          'Search results',
          style: OutfitStyle.get(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            count == 1 ? '1 section' : '$count sections',
            style: OutfitStyle.get(fontSize: 13, color: colors.textSecondary),
          ),
        ),
      ],
    );
  }

  /// Search returns sections, not a dump of every pane. Clicking a result
  /// opens that pane with the query cleared.
  Widget _buildSearchResults(ChancelColors colors) {
    final matches = matchSettingsSections(_searchQuery);
    if (matches.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 48),
        child: MediaEmptyState(
          icon: Icons.search_off_rounded,
          title: 'No Settings Match',
          subtitle: 'Try "theme", "mic", "translation", or "correction"',
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '${matches.length} of ${kSettingsSections.length} sections match '
          '"${_searchQuery.trim()}"',
          style: OutfitStyle.get(fontSize: 12.5, color: colors.textSecondary),
        ),
        const SizedBox(height: 14),
        for (final section in matches) _searchResultRow(colors, section),
      ],
    );
  }

  Widget _searchResultRow(ChancelColors colors, SettingsSectionInfo section) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openSection(section.id, speechTab: section.speechTab),
        hoverColor: colors.primary.withAlpha(context.isDark ? 18 : 10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: colors.divider)),
          ),
          child: Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.primary.withAlpha(context.isDark ? 26 : 16),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(section.icon, size: 17, color: colors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      section.title,
                      style: OutfitStyle.get(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      section.subtitle,
                      style: OutfitStyle.get(
                        fontSize: 13,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                Icons.arrow_forward_rounded,
                size: 16,
                color: colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One scroll region for every pane. The ScrollConfiguration turns off
  /// Flutter's automatic desktop scrollbar so the visible Scrollbar below is
  /// the only one, driven by the same controller.
  Widget _scrollablePane(Widget child) {
    return Scrollbar(
      controller: _paneController,
      thumbVisibility: true,
      thickness: 7,
      radius: const Radius.circular(4),
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: SingleChildScrollView(
          controller: _paneController,
          padding: const EdgeInsets.only(right: 14, bottom: 28),
          child: child,
        ),
      ),
    );
  }

  Widget _buildFooter(ChancelColors colors) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 26),
      decoration: BoxDecoration(
        color: colors.surfaceVariant.withAlpha(context.isDark ? 80 : 130),
        border: Border(top: BorderSide(color: colors.divider)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 15, color: colors.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Theme, mic and projector changes apply instantly. Others save '
              'with Save Settings.',
              style: OutfitStyle.get(
                fontSize: 12.5,
                color: colors.textSecondary,
              ),
            ),
          ),
          SizedBox(
            height: 38,
            child: GlassButton(
              label: 'Cancel',
              fontSize: 13,
              onPressed: _cancel,
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            height: 38,
            child: GlassButton(
              label: 'Save Settings',
              isPrimary: true,
              fontSize: 13,
              icon: const Icon(Icons.check, size: 15),
              onPressed: _handleSave,
            ),
          ),
        ],
      ),
    );
  }
}

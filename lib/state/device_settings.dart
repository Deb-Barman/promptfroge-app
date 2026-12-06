import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const double kDefaultUiZoom = 0.9;
const double kMinUiZoom = 0.5;
const double kMaxUiZoom = 1.3;

/// Per-device preferences (theme, scale, editor look). Stored in SharedPreferences,
/// not in the vault, because they belong to the device rather than the notes.
class DeviceSettings {
  final ThemeMode themeMode;
  /// Text size multiplier (0.7 .. 1.5). Only text.
  final double uiScale;

  /// Interface size, like browser zoom: scales layout, icons and spacing together (0.5 .. 1.3).
  /// 0.9 matches the compact look of the web app.
  final double uiZoom;
  final double editorFontSize;
  final String editorFont;
  final int autosaveMs;
  final bool lineNumbers;
  final bool wordWrap;
  final bool highlight;

  /// Spaces inserted per Tab key / indent action in the editor.
  final int tabWidth;

  /// compact | relaxed
  final String lineHeight;

  /// Show a warning bar when a prompt grows past this many words (0 = off).
  final int wordCountWarning;

  /// Show type-ahead suggestions (snippets, variables, phrases learned from your prompts) while typing.
  final bool suggestionsEnabled;

  /// Also offer next-word / phrase suggestions right after a space (like the web editor), not only while a word is half typed.
  final bool suggestAfterSpace;

  /// Pressing Enter while the suggestion list is open inserts the best match instead of a new line.
  final bool enterAccepts;

  /// When the last full backup was created (ms since epoch, 0 = never). Drives the backup reminder.
  final int lastBackupAt;

  /// Re-run the analyzer live while typing (off: only when you open the Analyze tab).
  final bool analyzerLive;

  /// First-run welcome has been shown.
  final bool onboardingSeen;

  /// Days a deleted item stays in the Trash before it is removed for good (0 = keep forever).
  final int trashDays;

  const DeviceSettings({
    this.themeMode = ThemeMode.dark,
    this.uiScale = 1.0,
    this.uiZoom = kDefaultUiZoom,
    this.editorFontSize = 14,
    this.editorFont = 'jetbrains',
    this.autosaveMs = 900,
    this.lineNumbers = true,
    this.wordWrap = true,
    this.highlight = true,
    this.tabWidth = 2,
    this.lineHeight = 'relaxed',
    this.wordCountWarning = 0,
    this.suggestionsEnabled = true,
    this.suggestAfterSpace = true,
    this.enterAccepts = true,
    this.lastBackupAt = 0,
    this.analyzerLive = true,
    this.onboardingSeen = false,
    this.trashDays = 30,
  });

  DeviceSettings copyWith({
    ThemeMode? themeMode,
    double? uiScale,
    double? uiZoom,
    double? editorFontSize,
    String? editorFont,
    int? autosaveMs,
    bool? lineNumbers,
    bool? wordWrap,
    bool? highlight,
    int? tabWidth,
    String? lineHeight,
    int? wordCountWarning,
    bool? suggestionsEnabled,
    bool? suggestAfterSpace,
    bool? enterAccepts,
    int? lastBackupAt,
    bool? analyzerLive,
    bool? onboardingSeen,
    int? trashDays,
  }) =>
      DeviceSettings(
        themeMode: themeMode ?? this.themeMode,
        uiScale: uiScale ?? this.uiScale,
        uiZoom: uiZoom ?? this.uiZoom,
        editorFontSize: editorFontSize ?? this.editorFontSize,
        editorFont: editorFont ?? this.editorFont,
        autosaveMs: autosaveMs ?? this.autosaveMs,
        lineNumbers: lineNumbers ?? this.lineNumbers,
        wordWrap: wordWrap ?? this.wordWrap,
        highlight: highlight ?? this.highlight,
        tabWidth: tabWidth ?? this.tabWidth,
        lineHeight: lineHeight ?? this.lineHeight,
        wordCountWarning: wordCountWarning ?? this.wordCountWarning,
        suggestionsEnabled: suggestionsEnabled ?? this.suggestionsEnabled,
        suggestAfterSpace: suggestAfterSpace ?? this.suggestAfterSpace,
        enterAccepts: enterAccepts ?? this.enterAccepts,
        lastBackupAt: lastBackupAt ?? this.lastBackupAt,
        analyzerLive: analyzerLive ?? this.analyzerLive,
        onboardingSeen: onboardingSeen ?? this.onboardingSeen,
        trashDays: trashDays ?? this.trashDays,
      );
}

final sharedPrefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('sharedPrefsProvider must be overridden in main()'));

class DeviceSettingsNotifier extends Notifier<DeviceSettings> {
  late SharedPreferences _prefs;

  @override
  DeviceSettings build() {
    _prefs = ref.read(sharedPrefsProvider);
    final theme = _prefs.getString('theme') ?? 'dark';
    return DeviceSettings(
      themeMode: theme == 'light' ? ThemeMode.light : (theme == 'system' ? ThemeMode.system : ThemeMode.dark),
      uiScale: (_prefs.getDouble('uiScale') ?? 1.0).clamp(0.7, 1.5).toDouble(),
      uiZoom: (_prefs.getDouble('uiZoom') ?? kDefaultUiZoom).clamp(kMinUiZoom, kMaxUiZoom).toDouble(),
      editorFontSize: _prefs.getDouble('editorFontSize') ?? 14,
      editorFont: _prefs.getString('editorFont') ?? 'jetbrains',
      autosaveMs: _prefs.getInt('autosaveMs') ?? 900,
      lineNumbers: _prefs.getBool('lineNumbers') ?? true,
      wordWrap: _prefs.getBool('wordWrap') ?? true,
      highlight: _prefs.getBool('highlight') ?? true,
      tabWidth: _prefs.getInt('tabWidth') ?? 2,
      lineHeight: _prefs.getString('lineHeight') ?? 'relaxed',
      wordCountWarning: _prefs.getInt('wordCountWarning') ?? 0,
      suggestionsEnabled: _prefs.getBool('suggestionsEnabled') ?? true,
      suggestAfterSpace: _prefs.getBool('suggestAfterSpace') ?? true,
      enterAccepts: _prefs.getBool('enterAccepts') ?? true,
      lastBackupAt: _prefs.getInt('lastBackupAt') ?? 0,
      analyzerLive: _prefs.getBool('analyzerLive') ?? true,
      onboardingSeen: _prefs.getBool('onboardingSeen') ?? false,
      trashDays: (_prefs.getInt('trashDays') ?? 30).clamp(0, 3650).toInt(),
    );
  }

  void update(DeviceSettings s) {
    state = s;
    _prefs.setString('theme', s.themeMode == ThemeMode.light ? 'light' : (s.themeMode == ThemeMode.system ? 'system' : 'dark'));
    _prefs.setDouble('uiScale', s.uiScale);
    _prefs.setDouble('uiZoom', s.uiZoom);
    _prefs.setDouble('editorFontSize', s.editorFontSize);
    _prefs.setString('editorFont', s.editorFont);
    _prefs.setInt('autosaveMs', s.autosaveMs);
    _prefs.setBool('lineNumbers', s.lineNumbers);
    _prefs.setBool('wordWrap', s.wordWrap);
    _prefs.setBool('highlight', s.highlight);
    _prefs.setInt('tabWidth', s.tabWidth);
    _prefs.setString('lineHeight', s.lineHeight);
    _prefs.setInt('wordCountWarning', s.wordCountWarning);
    _prefs.setBool('suggestionsEnabled', s.suggestionsEnabled);
    _prefs.setBool('suggestAfterSpace', s.suggestAfterSpace);
    _prefs.setBool('enterAccepts', s.enterAccepts);
    _prefs.setInt('lastBackupAt', s.lastBackupAt);
    _prefs.setBool('analyzerLive', s.analyzerLive);
    _prefs.setBool('onboardingSeen', s.onboardingSeen);
    _prefs.setInt('trashDays', s.trashDays);
  }
}

final deviceSettingsProvider = NotifierProvider<DeviceSettingsNotifier, DeviceSettings>(DeviceSettingsNotifier.new);

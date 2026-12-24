import 'dart:convert';
import 'package:flutter/foundation.dart';

/// The three home tabs, in their original order.
const List<String> kHomeTabs = ['stream', 'kids', 'orphanage', 'multiverse'];

const List<String> kRowSpacingLabels = ['Compact', 'Normal', 'Roomy'];

/// How the home screen is arranged. Rows are listed by id; rows the layout
/// has never seen (a new library, say) follow at the end, so nothing the
/// server adds can go missing.
@immutable
class HomeLayout {
  final String name;
  final List<String> tabs;
  final Set<String> hiddenTabs;
  final List<String> rows;
  final Set<String> hiddenRows;
  final double posterScale;
  final int rowSpacing;
  final bool showTitles;

  const HomeLayout({
    this.name = '',
    this.tabs = kHomeTabs,
    this.hiddenTabs = const {},
    this.rows = const [],
    this.hiddenRows = const {},
    this.posterScale = 1,
    this.rowSpacing = 1,
    this.showTitles = true,
  });

  static const double minScale = 0.7, maxScale = 1.6;

  /// Tabs to show. Stream always stays, so the app cannot be emptied.
  List<String> get visibleTabs => [
        for (final t in tabs)
          if (t == 'stream' || !hiddenTabs.contains(t)) t,
      ];

  /// [available] row ids in this layout's order.
  List<String> arrange(Iterable<String> available) {
    final all = available.toSet();
    return [
      for (final r in rows)
        if (all.remove(r)) r,
      ...all,
    ];
  }

  HomeLayout copyWith({
    String? name,
    List<String>? tabs,
    Set<String>? hiddenTabs,
    List<String>? rows,
    Set<String>? hiddenRows,
    double? posterScale,
    int? rowSpacing,
    bool? showTitles,
  }) =>
      HomeLayout(
        name: name ?? this.name,
        tabs: tabs ?? this.tabs,
        hiddenTabs: hiddenTabs ?? this.hiddenTabs,
        rows: rows ?? this.rows,
        hiddenRows: hiddenRows ?? this.hiddenRows,
        posterScale: posterScale ?? this.posterScale,
        rowSpacing: rowSpacing ?? this.rowSpacing,
        showTitles: showTitles ?? this.showTitles,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'tabs': tabs,
        'hiddenTabs': hiddenTabs.toList(),
        'rows': rows,
        'hiddenRows': hiddenRows.toList(),
        'posterScale': posterScale,
        'rowSpacing': rowSpacing,
        'showTitles': showTitles,
      };

  factory HomeLayout.fromJson(Map<String, dynamic> j) {
    List<String> list(String key) =>
        [for (final x in (j[key] as List? ?? const [])) '$x'];
    final tabs = [
      for (final t in list('tabs'))
        if (kHomeTabs.contains(t)) t,
    ];
    return HomeLayout(
      name: '${j['name'] ?? ''}',
      tabs: [...tabs.toSet(), ...kHomeTabs.where((t) => !tabs.contains(t))],
      hiddenTabs: list('hiddenTabs').toSet(),
      rows: list('rows'),
      hiddenRows: list('hiddenRows').toSet(),
      posterScale: ((j['posterScale'] as num?)?.toDouble() ?? 1)
          .clamp(minScale, maxScale)
          .toDouble(),
      rowSpacing: ((j['rowSpacing'] as num?)?.toInt() ?? 1)
          .clamp(0, kRowSpacingLabels.length - 1)
          .toInt(),
      showTitles: j['showTitles'] != false,
    );
  }

  String encode() => jsonEncode(toJson());

  /// Damaged or missing data gives the default layout.
  static HomeLayout decode(String raw) {
    try {
      return HomeLayout.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const HomeLayout();
    }
  }

  static String encodeList(List<HomeLayout> all) =>
      jsonEncode([for (final l in all) l.toJson()]);

  static List<HomeLayout> decodeList(String raw) {
    try {
      return [
        for (final j in jsonDecode(raw) as List)
          HomeLayout.fromJson(j as Map<String, dynamic>),
      ];
    } catch (_) {
      return const [];
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HomeLayout &&
          name == other.name &&
          listEquals(tabs, other.tabs) &&
          setEquals(hiddenTabs, other.hiddenTabs) &&
          listEquals(rows, other.rows) &&
          setEquals(hiddenRows, other.hiddenRows) &&
          posterScale == other.posterScale &&
          rowSpacing == other.rowSpacing &&
          showTitles == other.showTitles;

  @override
  int get hashCode => Object.hash(
        name,
        Object.hashAll(tabs),
        Object.hashAllUnordered(hiddenTabs),
        Object.hashAll(rows),
        Object.hashAllUnordered(hiddenRows),
        posterScale,
        rowSpacing,
        showTitles,
      );
}

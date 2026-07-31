import 'package:flutter/widgets.dart';

/// The Nocturne token sheet, transcribed from the PDFlow design system spec.
///
/// Dark only. Nocturne does not define a light ramp, which is why the Settings
/// screen shows Light and System without a working state — see
/// `SettingsScreen`.
///
/// The one rule that shapes everything: the accent is an outline and a glow,
/// never a flood. Elevation is an edge plus ambient darkness, never a lighter
/// fill per level — card, sheet and dialog all sit on the same [surfaceRaised].
abstract final class Nocturne {
  // -- Color ---------------------------------------------------------------

  /// App background / ground.
  static const bg = Color(0xff161826);

  /// Cards, sheets, dialogs, inputs. Every elevation level shares this fill.
  static const surfaceRaised = Color(0xff232532);

  /// Headings, primary copy.
  static const textPrimary = Color(0xffe9e9ed);

  /// Supporting copy, labels.
  static const textSecondary = Color(0xb3e9e9ed); // 70%

  /// Disabled controls.
  static const textDisabled = Color(0x73e9e9ed); // 45%

  /// Hairlines, card and input borders.
  static const divider = Color(0x29e9e9ed); // 16%

  /// Outlined primary actions, active states, links.
  static const accent = Color(0xff9184d9);

  /// Accent tag fill, and the only place the accent is allowed to be a fill.
  static const accentTagBg = Color(0xff423a6a);
  static const accentTagText = Color(0xfff5f4ff);

  /// Neutral tag / secondary chip fill. Doubles as the snackbar surface.
  static const neutralTagBg = Color(0xff3f424d);

  // Extension tokens — not in Nocturne's core sheet. A mono system has no
  // semantics for success/warn/error, so these were added for PDFlow's file
  // states. Kept low-chroma and used only as text, thin outlines or small
  // tags — never a fill, per the system's own rule.
  static const success = Color(0xff7fbf9e);
  static const warning = Color(0xffd9b26a);
  static const error = Color(0xffd98080);

  /// Hairline that rides on the `md` elevation shadow.
  static const edgeMd = Color(0xff595d6c);

  /// Brighter hairline for the `lg` top layer.
  static const edgeLg = Color(0xff9397ab);

  /// Accent at 14% — the active-state wash on toolbar and tool buttons.
  static const accentWash = Color(0x249184d9);

  /// The annotation ink palette from the tray spec.
  static const inkPalette = <Color>[
    Color(0xfff5d76e),
    Color(0xfff5a3c7),
    Color(0xff9be8a8),
    Color(0xff8ec9f5),
    Color(0xffc9a8f5),
    Color(0xffe9e9ed),
  ];

  // -- Spacing -------------------------------------------------------------

  // 0.70x density, baked into the scale rather than applied as a multiplier at
  // call sites.
  static const space1 = 2.8;
  static const space2 = 5.6;
  static const space3 = 8.4;
  static const space4 = 11.2;
  static const space6 = 16.8;
  static const space8 = 22.4;

  // -- Radius --------------------------------------------------------------

  /// Chips, tags, small tiles.
  static const radiusSm = Radius.circular(4);

  /// Buttons, inputs, cards, toolbars.
  static const radiusMd = Radius.circular(8);

  /// Bottom sheets, dialogs.
  static const radiusLg = Radius.circular(14);

  static const borderSm = BorderRadius.all(radiusSm);
  static const borderMd = BorderRadius.all(radiusMd);
  static const borderLg = BorderRadius.all(radiusLg);

  /// Pill — FAB, contextual toolbar, circular tool buttons.
  static const borderPill = BorderRadius.all(Radius.circular(999));

  // -- Elevation -----------------------------------------------------------

  /// Hairline edge only — resting cards, list rows.
  ///
  /// Returned as a border rather than a shadow because at this level there is
  /// no shadow at all.
  static Border get edgeOnly => Border.fromBorderSide(
    BorderSide(color: divider, width: 1),
  );

  /// Hairline + soft shadow — floating toolbars, snackbars, FAB.
  ///
  /// The spec's hairline is `0 0 0 1px #595d6c`, a CSS spread ring that sits
  /// *outside* the box. A Flutter `Border` is drawn inside the bounds and would
  /// shrink the content, so the ring is modelled as a zero-blur spread shadow —
  /// same pixels, no layout effect.
  static const shadowMd = <BoxShadow>[
    BoxShadow(color: edgeMd, blurRadius: 0, spreadRadius: 1),
    BoxShadow(
      color: Color(0x8c000000), // 55%
      offset: Offset(0, 6),
      blurRadius: 18,
    ),
  ];

  /// Stronger hairline + deep shadow — sheets, dialogs, top layer.
  static const shadowLg = <BoxShadow>[
    BoxShadow(color: edgeLg, blurRadius: 0, spreadRadius: 1),
    BoxShadow(
      color: Color(0xa6000000), // 65%
      offset: Offset(0, 16),
      blurRadius: 40,
    ),
  ];

  /// Upward variant for a bottom sheet, whose shadow falls the other way.
  static const shadowLgUp = <BoxShadow>[
    BoxShadow(color: edgeLg, blurRadius: 0, spreadRadius: 1),
    BoxShadow(
      color: Color(0x80000000),
      offset: Offset(0, -16),
      blurRadius: 40,
    ),
  ];

  /// Upward `md` — the page organizer's bottom action bar.
  static const shadowMdUp = <BoxShadow>[
    BoxShadow(color: edgeMd, blurRadius: 0, spreadRadius: 1),
    BoxShadow(
      color: Color(0x66000000),
      offset: Offset(0, -6),
      blurRadius: 18,
    ),
  ];

  // -- Motion --------------------------------------------------------------

  /// The loading skeleton's shimmer: opacity .35 -> .7 -> .35.
  static const shimmerPeriod = Duration(milliseconds: 1600);
  static const shimmerMin = 0.35;
  static const shimmerMax = 0.7;

  /// Sheet and dialog transitions.
  static const durationFast = Duration(milliseconds: 140);
  static const durationBase = Duration(milliseconds: 220);
}

/// A convenience surface decoration at each elevation step, so no call site has
/// to re-derive "edge plus darkness".
abstract final class NocturneSurface {
  /// Resting card or list row: raised fill, hairline, no shadow.
  static BoxDecoration sm({
    BorderRadius radius = Nocturne.borderMd,
    Color? fill,
    Color? edge,
  }) => BoxDecoration(
    color: fill ?? Nocturne.surfaceRaised,
    borderRadius: radius,
    border: Border.all(color: edge ?? Nocturne.divider),
  );

  /// Floating toolbar, snackbar, FAB. The hairline rides in the shadow list.
  static BoxDecoration md({
    BorderRadius radius = Nocturne.borderMd,
    Color? fill,
    Border? border,
  }) => BoxDecoration(
    color: fill ?? Nocturne.surfaceRaised,
    borderRadius: radius,
    border: border,
    boxShadow: Nocturne.shadowMd,
  );

  /// Sheet, dialog, top layer.
  static BoxDecoration lg({
    BorderRadius radius = Nocturne.borderLg,
    Color? fill,
    List<BoxShadow> shadow = Nocturne.shadowLg,
  }) => BoxDecoration(
    color: fill ?? Nocturne.surfaceRaised,
    borderRadius: radius,
    boxShadow: shadow,
  );

  /// A card with no edge at all — the spec's home tiles and card sample sit on
  /// the raised fill with nothing around them.
  static BoxDecoration flat({BorderRadius radius = Nocturne.borderMd}) =>
      BoxDecoration(color: Nocturne.surfaceRaised, borderRadius: radius);
}

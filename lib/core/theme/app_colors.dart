import 'package:flutter/painting.dart';

/// All colors come from Figma variables (DS – Foundations, node 20:3).
/// Figma `#RRGGBBAA` is written here as Flutter `0xAARRGGBB`.
/// Never use a raw Color anywhere else in the app.
abstract final class AppColors {
  // ---- Primitives ----
  static const white = Color(0xFFFFFFFF);
  static const black = Color(0xFF000000);

  static const green50 = Color(0xFFE8F5E9);
  static const green100 = Color(0x262E7D32);
  static const green200 = Color(0x4D2E7D32);
  static const green500 = Color(0xFF2E7D32);
  static const green600 = Color(0xE52E7D32);
  static const green700 = Color(0xCC2E7D32);

  static const sage50 = Color(0x26789262);
  static const sage100 = Color(0x40789262);
  static const sage200 = Color(0x66789262);
  static const sage500 = Color(0xFF789262);

  static const yellow50 = Color(0x33F2C94C);
  static const yellow100 = Color(0x66F2C94C);
  static const yellow500 = Color(0xFFF2C94C);
  static const yellow700 = Color(0xCCF2C94C);

  static const red50 = Color(0x1FC94C4C);
  static const red100 = Color(0x38C94C4C);
  static const red500 = Color(0xFFC94C4C);

  static const gray50 = Color(0x0A1F1F1F);
  static const gray100 = Color(0x121F1F1F);
  static const gray200 = Color(0x1F1F1F1F);
  static const gray300 = Color(0x591F1F1F);
  static const gray500 = Color(0xA61F1F1F);
  static const gray700 = Color(0xCC1F1F1F);
  static const gray900 = Color(0xFF1F1F1F);

  // ---- Semantic: backgrounds ----
  // Page background: light gray, so white cards and bars stand out.
  // (Owner's experiment, 2026-12-07; not in Figma. To undo: set to white.)
  static const bgPage = Color(0xFFF5F5F5);
  // Cards, bars, sheets, dialogs and inputs that sit on the page.
  static const bgCard = white;
  static const bgSurface = green50;
  static const bgSubtle = green50;
  static const bgMuted = gray100;
  static const bgBrand = green500;
  static const bgBrandHover = green600;
  static const bgBrandPressed = green700;
  static const bgDisabled = gray200;
  static const bgAccent = yellow500;
  static const bgSuccessSubtle = green50;
  static const bgWarningSubtle = yellow50;
  static const bgErrorSubtle = red50;
  static const bgInfoSubtle = sage50;
  static const bgError = red500;
  static const bgOverlay = gray900;

  // ---- Semantic: text ----
  static const textPrimary = gray900;
  static const textSecondary = gray500;
  static const textDisabled = gray300;
  static const textOnBrand = white;
  static const textBrand = green500;
  static const textSuccess = green500;
  static const textWarning = gray900;
  static const textError = red500;
  static const textInfo = gray900;

  // ---- Semantic: borders ----
  static const borderDefault = gray200;
  static const borderStrong = gray300;
  static const borderBrand = green500;
  static const borderError = red500;

  // ---- Semantic: icons ----
  static const iconPrimary = gray900;
  static const iconSecondary = sage500;
  static const iconBrand = green500;
  static const iconOnBrand = white;
  static const iconWarning = yellow500;
  static const iconError = red500;

  // ---- Splash (01) ----
  /// Splash Fade end colour (white, 0% alpha).
  static const whiteTransparent = Color(0x00FFFFFF);

  /// Version text shadow: rgba(0,0,0,0.35).
  static const splashTextShadow = Color(0x59000000);

  // ---- Shadow colors used by HF components (not in the variable set) ----
  /// Primary button drop shadow as used in screens (Button/Primary 315:14):
  /// rgba(46,125,50,0.32).
  static const shadowBrandButton = Color(0x522E7D32);

  /// List item drop shadow: rgba(31,51,31,0.08).
  static const shadowCard = Color(0x141F331F);

  /// Action tile drop shadow: rgba(46,125,51,0.10).
  static const shadowBrandTile = Color(0x1A2E7D33);

  /// Brand action tile shadow: rgba(46,125,51,0.30).
  static const shadowBrandTileStrong = Color(0x4D2E7D33);

  /// Outline button shadow: rgba(31,31,31,0.06).
  static const shadowOutline = Color(0x0F1F1F1F);

  /// Warning button shadow: rgba(242,201,76,0.50).
  static const shadowWarning = Color(0x80F2C94C);

  /// Destructive button shadow: rgba(201,76,76,0.30).
  static const shadowDestructive = Color(0x4DC94C4C);

  /// Confirm dialog shadow: rgba(0,0,0,0.20).
  static const shadowDialog = Color(0x33000000);

  /// HF/Modal shadow: rgba(0,0,0,0.18).
  static const shadowModal = Color(0x2E000000);

  /// Modal overlay: rgba(31,31,31,0.45).
  static const overlayScrim = Color(0x731F1F1F);

  /// Photo gallery counter "১/৪" (HF/Switch/Gallery): rgba(31,31,31,0.6).
  static const galleryBadge = Color(0x991F1F1F);

  /// Text and icons over a hero photo (53 app bar).
  static const textOnImage = white;

  /// Unread count on the home-header bell (not in Figma; Asif asked for
  /// it): red circle, white number, page-coloured ring.
  static const countBadge = red500;
  static const countBadgeText = white;
  static const countBadgeRing = bgCard;

  /// Voice message player (not in Figma; Messenger-like). On my green
  /// bubble: white parts; on the other person's grey bubble: brand parts.
  static const voiceMineButton = white;
  static const voiceMineIcon = green500;
  static const voiceMinePlayed = white;
  static const voiceMineRest = Color(0x73FFFFFF);
  static const voiceMineChip = Color(0x33FFFFFF);
  static const voiceTheirsButton = green500;
  static const voiceTheirsIcon = white;
  static const voiceTheirsPlayed = green500;
  static const voiceTheirsRest = gray300;
  static const voiceTheirsChip = white;

  /// Chat extras (not in Figma): "seen" ticks and "এখন সক্রিয়" in brand
  /// green, quote / pin bar accent, highlight when jumping to a message.
  static const chatSeen = green500;
  static const chatSent = gray500;
  static const chatActive = green500;
  static const chatQuoteBar = green500;
  static const chatQuoteMine = Color(0x26FFFFFF);
  static const chatQuoteTheirs = white;
  static const chatHighlight = Color(0x332E7D32);

  /// 217–220 Video Call (Figma 412:6167).
  static const callBg = gray900;
  /// Round button, off: rgba(255,255,255,0.22); on: white.
  static const callButton = Color(0x38FFFFFF);
  static const callButtonOn = white;
  static const callIcon = white;
  /// Speaker on: brand icon on white. Camera / mic off: red icon on white.
  static const callIconOn = green500;
  static const callIconOff = red500;
  static const callEnd = red500;
  static const callAccept = green500;
  /// Top shade rgba(31,31,31,0.65) → 0; bottom shade 0 → 0.75.
  static const callShadeTop = Color(0xA61F1F1F);
  static const callShadeBottom = Color(0xBF1F1F1F);
  static const callShadeClear = Color(0x001F1F1F);
  static const callSelfBorder = white;

  /// Hero photo top shade: rgba(0,0,0,0.5) → transparent, 120 high.
  static const heroShade = Color(0x80000000);
  static const heroShadeEnd = Color(0x00000000);

  /// Full-screen photo viewer backdrop (chat photos, papers).
  static const photoBackdrop = black;

  /// Verified badge, in the style known from X (owner's request,
  /// 2026-12-03; not in Figma). One token: change here to recolour.
  static const verifiedBadge = Color(0xFF1D9BF0);
  static const verifiedRing = white;
  static const verifiedCheck = white;

  /// "Adjust picture" screen (owner's reference, 2026-12-03; not in Figma):
  /// dark page, grey empty circle, dark rounded sheet.
  static const adjustBg = black;
  static const adjustSheet = gray900;
  static const adjustEmpty = Color(0xFF858585);
  static const adjustTitle = Color(0xB3FFFFFF);
  static const adjustHandle = Color(0x66FFFFFF);
  static const adjustIcon = white;
  static const adjustDisabled = Color(0x4DFFFFFF);

  /// Price / tip card border (#E0E0E0 in Figma cards).
  static const cardBorder = Color(0xFFE0E0E0);

  // Search bar (Figma 17 Farmer Search, 292:4107, owner's edit 2026-12-07):
  // white with a light border, light-grey hint and mic.
  static const searchBg = bgCard;
  static const searchBorder = Color(0xFFECECEC);
  static const searchHint = Color(0xFFC6C6C6);

  /// Tip card thumb background (#F3F3F3).
  static const tipThumbBg = Color(0xFFF3F3F3);
}

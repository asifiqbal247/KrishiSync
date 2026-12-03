import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/theme/app_assets.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_typography.dart';
import '../../l10n/app_localizations.dart';
import 'app_icon.dart';
import 'ks_toast.dart';

/// Profile picture: take or choose a photo, frame it inside the circle
/// (drag to move, pinch to zoom), confirm. Returns the framed square photo,
/// or null when cancelled.
Future<File?> pickProfilePhoto(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push<File>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const KsPhotoAdjustScreen(),
      ),
    );

/// Selfie for NID verification: the same screen, but only a live photo from
/// the front camera is accepted (no gallery).
Future<File?> takeSelfie(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push<File>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const KsPhotoAdjustScreen(cameraOnly: true),
      ),
    );

/// Full-screen "Adjust picture" (owner's reference, 2026-12-03; not in
/// Figma): dark page, ✕ / title / ✓ bar, round preview, bottom sheet with
/// "take photo" and "from gallery".
class KsPhotoAdjustScreen extends StatefulWidget {
  const KsPhotoAdjustScreen({super.key, this.cameraOnly = false});

  /// Selfie mode: front camera only, no gallery.
  final bool cameraOnly;

  @override
  State<KsPhotoAdjustScreen> createState() => _KsPhotoAdjustScreenState();
}

class _KsPhotoAdjustScreenState extends State<KsPhotoAdjustScreen> {
  /// Side of the saved square photo, in pixels.
  static const _outPx = 720.0;
  static const _maxZoom = 5.0;

  /// A photo opens a little zoomed in, so it can be moved left-right and
  /// up-down at once (at 1x a tall photo only moves up-down). Pinch out to
  /// see the whole short side.
  static const _startZoom = 1.3;
  static const _sideMargin = 48.0;
  static const _maxCircle = 360.0;
  static const _barH = 56.0;
  static const _barIcon = 26.0;
  static const _actionIcon = 28.0;
  static const _handleW = 44.0;
  static const _handleH = 4.0;
  static const _sheetRadius = 28.0;

  final _boundary = GlobalKey();
  final _zoom = TransformationController();
  File? _file;
  Size? _imageSize; // the photo's own pixel size
  double _circle = 0;
  bool _busy = false;

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  /// The photo drawn so that its short side fills the circle.
  Size _fitted(Size image, double circle) {
    final k = circle / image.shortestSide;
    return Size(image.width * k, image.height * k);
  }

  Future<void> _pick(ImageSource source) async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    if (source == ImageSource.camera) {
      final st = await Permission.camera.request();
      if (!st.isGranted) {
        if (!mounted) return;
        KsToast.show(context, l.cameraDenied);
        if (st.isPermanentlyDenied) await openAppSettings();
        return;
      }
    }
    setState(() => _busy = true);
    try {
      final x = await ImagePicker().pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 2000,
        maxHeight: 2000,
        preferredCameraDevice: widget.cameraOnly
            ? CameraDevice.front
            : CameraDevice.rear,
      );
      if (x == null) return;
      final file = File(x.path);
      final codec = await ui.instantiateImageCodec(await file.readAsBytes());
      final frame = await codec.getNextFrame();
      final size = Size(
        frame.image.width.toDouble(),
        frame.image.height.toDouble(),
      );
      frame.image.dispose();
      if (!mounted) return;
      setState(() {
        _file = file;
        _imageSize = size;
        // Start centred.
        final f = _fitted(size, _circle);
        _zoom.value = Matrix4.identity()
          ..setTranslationRaw(
            -(f.width * _startZoom - _circle) / 2,
            -(f.height * _startZoom - _circle) / 2,
            0,
          )
          ..setEntry(0, 0, _startZoom)
          ..setEntry(1, 1, _startZoom);
      });
    } catch (_) {
      if (mounted) KsToast.show(context, l.errorGeneric);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Saves exactly what the circle shows, as a square photo.
  Future<void> _confirm() async {
    if (_file == null || _busy) return;
    final l = AppLocalizations.of(context);
    setState(() => _busy = true);
    try {
      final box =
          _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await box.toImage(pixelRatio: _outPx / _circle);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final out = File(
        '${Directory.systemTemp.path}/photo_'
        '${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await out.writeAsBytes(data!.buffer.asUint8List(), flush: true);
      if (mounted) Navigator.pop(context, out);
    } catch (_) {
      if (mounted) {
        KsToast.show(context, l.errorGeneric);
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final ready = _file != null && !_busy;
    return Scaffold(
      backgroundColor: AppColors.adjustBg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            SizedBox(
              height: _barH,
              child: Row(
                children: [
                  _BarButton(
                    icon: AppIcons.close,
                    label: l.commonCancel,
                    onTap: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(
                      widget.cameraOnly ? l.selfieTitle : l.adjustPhotoTitle,
                      textAlign: TextAlign.center,
                      style: AppTypography.h3.normal
                          .withColor(AppColors.adjustTitle),
                    ),
                  ),
                  _BarButton(
                    icon: AppIcons.check,
                    label: l.commonSave,
                    onTap: ready ? _confirm : null,
                  ),
                ],
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) {
                  final side = (c.maxWidth - _sideMargin * 2)
                      .clamp(0.0, _maxCircle)
                      .clamp(0.0, c.maxHeight - AppSpacing.s2xl * 2);
                  _circle = side.toDouble();
                  return Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ClipOval(
                        child: SizedBox.square(
                          dimension: _circle,
                          child: _preview(),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      // Keeps its height so the circle does not jump.
                      Opacity(
                        opacity: _file == null ? 0 : 1,
                        child: Text(
                          l.adjustHint,
                          textAlign: TextAlign.center,
                          style: AppTypography.bodySmall.normal
                              .withColor(AppColors.adjustTitle),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            _sheet(l),
          ],
        ),
      ),
    );
  }

  Widget _preview() {
    final file = _file, size = _imageSize;
    if (file == null || size == null) {
      return const ColoredBox(color: AppColors.adjustEmpty);
    }
    final f = _fitted(size, _circle);
    return RepaintBoundary(
      key: _boundary,
      child: ColoredBox(
        color: AppColors.adjustBg,
        child: InteractiveViewer(
          transformationController: _zoom,
          constrained: false,
          minScale: 1,
          maxScale: _maxZoom,
          child: SizedBox(
            width: f.width,
            height: f.height,
            child: Image.file(file, fit: BoxFit.cover, gaplessPlayback: true),
          ),
        ),
      ),
    );
  }

  Widget _sheet(AppLocalizations l) => Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: AppColors.adjustSheet,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(_sheetRadius),
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screen,
              AppSpacing.md,
              AppSpacing.screen,
              AppSpacing.s2xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: _handleW,
                  height: _handleH,
                  decoration: BoxDecoration(
                    color: AppColors.adjustHandle,
                    borderRadius: BorderRadius.circular(AppRadius.full),
                  ),
                ),
                const SizedBox(height: AppSpacing.s2xl),
                Row(
                  children: [
                    Expanded(
                      child: _SheetAction(
                        icon: AppIcons.camera,
                        label: l.photoCamera,
                        iconSize: _actionIcon,
                        onTap: () => _pick(ImageSource.camera),
                      ),
                    ),
                    if (!widget.cameraOnly)
                      Expanded(
                        child: _SheetAction(
                          icon: AppIcons.upload,
                          label: l.photoGallery,
                          iconSize: _actionIcon,
                          onTap: () => _pick(ImageSource.gallery),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      );
}

class _BarButton extends StatelessWidget {
  const _BarButton({required this.icon, required this.label, this.onTap});
  final String icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: InkResponse(
          onTap: onTap,
          radius: _KsPhotoAdjustScreenState._barH / 2,
          child: SizedBox.square(
            dimension: _KsPhotoAdjustScreenState._barH,
            child: Center(
              child: AppIcon(
                icon,
                size: _KsPhotoAdjustScreenState._barIcon,
                color: onTap == null
                    ? AppColors.adjustDisabled
                    : AppColors.adjustIcon,
              ),
            ),
          ),
        ),
      );
}

class _SheetAction extends StatelessWidget {
  const _SheetAction({
    required this.icon,
    required this.label,
    required this.iconSize,
    required this.onTap,
  });
  final String icon;
  final String label;
  final double iconSize;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(icon, size: iconSize, color: AppColors.adjustIcon),
              const SizedBox(height: AppSpacing.sm),
              Text(
                label,
                textAlign: TextAlign.center,
                style: AppTypography.labelMedium15.normal
                    .withColor(AppColors.adjustIcon),
              ),
            ],
          ),
        ),
      );
}

/// Round picture with a camera badge: the "add / change photo" control on
/// Edit Profile and the selfie box on NID verification.
class KsRoundPhotoField extends StatelessWidget {
  const KsRoundPhotoField({
    super.key,
    required this.label,
    required this.onTap,
    this.file,
    this.networkImage,
    this.size = 104,
  });

  final String label;
  final VoidCallback onTap;

  /// A photo just picked on this phone (shown first).
  final File? file;

  /// The saved photo, or a placeholder, when [file] is null.
  final Widget? networkImage;
  final double size;

  static const _badge = 30.0;
  static const _badgeIcon = 16.0;
  static const _ring = 2.0;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: label,
            child: GestureDetector(
              onTap: onTap,
              child: SizedBox.square(
                dimension: size,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipOval(
                      child: file != null
                          ? Image.file(file!, fit: BoxFit.cover)
                          : networkImage ??
                              Image.asset(AppUi.avatarNone, fit: BoxFit.cover),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: _badge,
                        height: _badge,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: AppColors.bgBrand,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.bgPage,
                            width: _ring,
                          ),
                        ),
                        child: const AppIcon(
                          AppIcons.camera,
                          size: _badgeIcon,
                          color: AppColors.textOnBrand,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.bodySmallEmphasis.normal
                .withColor(AppColors.textBrand),
          ),
        ],
      );
}

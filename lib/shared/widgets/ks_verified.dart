import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../l10n/app_localizations.dart';

/// "Verified" badge in the style people know from X (Twitter): a scalloped
/// disc with a white check. Shown once a moderator has verified the user's
/// NID / business papers (users/{uid}.verification == verified).
///
/// - Profile screens: after the name ([nameSize]).
/// - Lists and cards, where only the picture identifies the person: on the
///   picture's corner with a white ring ([KsVerifiedPhoto]).
/// (No Figma for this; asked for by the owner, 2026-12-03.)
class KsVerifiedTick extends StatelessWidget {
  const KsVerifiedTick({super.key, this.size = nameSize, this.ring = false});

  /// After a 15px name (HF/List Item title).
  static const nameSize = 18.0;

  /// On a 40–48px picture.
  static const photoSize = 18.0;

  final double size;

  /// White outline so the badge stays clear on top of a photo.
  final bool ring;

  @override
  Widget build(BuildContext context) => Semantics(
        label: AppLocalizations.of(context).verifiedBadge,
        child: CustomPaint(
          size: Size.square(size),
          painter: _BadgePainter(ring: ring),
        ),
      );
}

class _BadgePainter extends CustomPainter {
  const _BadgePainter({required this.ring});
  final bool ring;

  static const _lobes = 8;

  /// Scalloped disc: a centre circle plus [_lobes] round bumps.
  Path _shape(Offset c, double r) {
    final p = Path()..addOval(Rect.fromCircle(center: c, radius: r * 0.80));
    for (var i = 0; i < _lobes; i++) {
      final a = 2 * math.pi * i / _lobes;
      p.addOval(
        Rect.fromCircle(
          center: c + Offset(math.cos(a), math.sin(a)) * (r * 0.66),
          radius: r * 0.34,
        ),
      );
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final inner = ring ? r * 0.86 : r;
    if (ring) {
      canvas.drawPath(_shape(c, r), Paint()..color = AppColors.verifiedRing);
    }
    canvas.drawPath(_shape(c, inner), Paint()..color = AppColors.verifiedBadge);

    // Check mark, drawn inside the badge box (unit coordinates).
    final box = Rect.fromCircle(center: c, radius: inner);
    Offset at(double x, double y) =>
        Offset(box.left + box.width * x, box.top + box.height * y);
    canvas.drawPath(
      Path()
        ..moveTo(at(0.30, 0.52).dx, at(0.30, 0.52).dy)
        ..lineTo(at(0.44, 0.66).dx, at(0.44, 0.66).dy)
        ..lineTo(at(0.71, 0.36).dx, at(0.71, 0.36).dy),
      Paint()
        ..color = AppColors.verifiedCheck
        ..style = PaintingStyle.stroke
        ..strokeWidth = box.width * 0.115
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_BadgePainter old) => old.ring != ring;
}

/// A person's picture with the verified badge on its bottom-right corner.
/// With [verified] false it is just [child].
class KsVerifiedPhoto extends StatelessWidget {
  const KsVerifiedPhoto({
    super.key,
    required this.verified,
    required this.child,
  });

  final bool verified;
  final Widget child;

  static const _inset = 1.0;

  @override
  Widget build(BuildContext context) {
    if (!verified) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        const Positioned(
          right: _inset,
          bottom: _inset,
          child: KsVerifiedTick(size: KsVerifiedTick.photoSize, ring: true),
        ),
      ],
    );
  }
}

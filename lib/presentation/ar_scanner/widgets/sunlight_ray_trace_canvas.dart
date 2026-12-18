import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/services/solar_ephemeris_service.dart';
import '../../../core/services/sunlight_ray_tracer.dart';
import '../../../data/models/floorplan_model.dart';
import '../../../data/models/plane_reconstruction_model.dart';
import '../../../data/models/staged_furniture_model.dart';
import '../../../data/models/sunlight_simulation_model.dart';

/// High-frequency CustomPainter + Ticker overlay performing 60 FPS sunlight ray tracing
/// and shadow projection onto scanned AR enclosures or property blueprints.
class SunlightRayTraceViewport extends StatefulWidget {
  final List<Offset> roomPolygon;
  final RoomEnclosureModel? enclosure;
  final List<StagedFurnitureModel> stagedFurniture;
  final double latitudeDeg;
  final double longitudeDeg;
  final SolarSeason season;
  final double hourOfDay;
  final double buildingRotationDeg;
  final bool isPlaying;
  final ValueChanged<double> onHourChanged;
  final VoidCallback onTogglePlay;
  final ValueChanged<SolarSeason> onSeasonChanged;
  final ValueChanged<double> onRotationChanged;

  const SunlightRayTraceViewport({
    super.key,
    required this.roomPolygon,
    this.enclosure,
    this.stagedFurniture = const [],
    required this.latitudeDeg,
    required this.longitudeDeg,
    required this.season,
    required this.hourOfDay,
    required this.buildingRotationDeg,
    required this.isPlaying,
    required this.onHourChanged,
    required this.onTogglePlay,
    required this.onSeasonChanged,
    required this.onRotationChanged,
  });

  @override
  State<SunlightRayTraceViewport> createState() =>
      _SunlightRayTraceViewportState();
}

class _SunlightRayTraceViewportState extends State<SunlightRayTraceViewport>
    with SingleTickerProviderStateMixin {
  late final AnimationController _sunCycleController;
  final SolarEphemerisService _ephemeris = SolarEphemerisService();
  final SunlightRayTracer _rayTracer = SunlightRayTracer();

  @override
  void initState() {
    super.initState();
    _sunCycleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 12),
    )..addListener(_onAnimationTick);

    if (widget.isPlaying) {
      _sunCycleController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant SunlightRayTraceViewport oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        final normalized = ((widget.hourOfDay - 5.5) / 14.5).clamp(0.0, 1.0);
        _sunCycleController.value = normalized;
        _sunCycleController.repeat();
      } else {
        _sunCycleController.stop();
      }
    }
  }

  void _onAnimationTick() {
    if (!widget.isPlaying) return;
    final animatedHour = 5.5 + (_sunCycleController.value * 14.5);
    widget.onHourChanged(animatedHour);
  }

  @override
  void dispose() {
    _sunCycleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    final solarPos = _ephemeris.calculateSolarPosition(
      latitudeDeg: widget.latitudeDeg,
      longitudeDeg: widget.longitudeDeg,
      dayOfYear: widget.season.dayOfYear,
      hourOfDay: widget.hourOfDay,
    );

    return RepaintBoundary(
      child: Stack(
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final canvasSize = Size(
                constraints.maxWidth,
                constraints.maxHeight,
              );
              final (windows, blockers) = _rayTracer.buildEnclosureGeometry(
                roomPolygon: widget.roomPolygon,
                enclosure: widget.enclosure,
                canvasSize: canvasSize,
              );
              final frame = _rayTracer.traceFloorplan(
                solarPosition: solarPos,
                canvasSize: canvasSize,
                windows: windows,
                blockers: blockers,
                hotspots: const [],
                stagedObstacles: widget.stagedFurniture,
                buildingRotationDeg: widget.buildingRotationDeg,
              );

              return CustomPaint(
                size: canvasSize,
                painter: SunlightOverlayPainter(
                  frame: frame,
                  colors: colors,
                  showEnclosurePerimeter: true,
                  perimeterPolygon: widget.roomPolygon,
                  blockers: blockers,
                ),
              );
            },
          ),

          // Compact Astronomical Telemetry Badge Top Bar
          Positioned(
            top: 8,
            left: 10,
            right: 10,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: isLandscape ? 5 : 8,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceContainer.withOpacity(0.92),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(
                    solarPos.isDaylight
                        ? Icons.wb_sunny_outlined
                        : Icons.nights_stay_outlined,
                    size: 16,
                    color: colors.secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${solarPos.formattedClockTime} | Elev ${solarPos.elevationDeg.toStringAsFixed(1)}° | Az ${solarPos.azimuthDeg.toStringAsFixed(1)}°',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                        Text(
                          '${solarPos.directNormalIrradianceWm2.toStringAsFixed(0)} W/m2 | ${solarPos.exposureLabel.replaceAll('_', ' ')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 9,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(
                      widget.isPlaying
                          ? Icons.pause_circle_filled
                          : Icons.play_circle_filled,
                      color: colors.primary,
                      size: 24,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    tooltip: widget.isPlaying
                        ? 'Pause 60 FPS Sun Path'
                        : 'Play 60 FPS Sun Path',
                    onPressed: widget.onTogglePlay,
                  ),
                ],
              ),
            ),
          ),

          // Bottom Compact Time-of-Day Scrubber positioned cleanly above viewport selector
          Positioned(
            bottom: 52,
            left: 10,
            right: 10,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: 10,
                vertical: isLandscape ? 2 : 4,
              ),
              decoration: BoxDecoration(
                color: colors.surfaceContainer.withOpacity(0.92),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.schedule_outlined,
                    size: 14,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    solarPos.formattedClockTime,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: colors.onSurface,
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3,
                        thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 7,
                        ),
                        overlayShape: const RoundSliderOverlayShape(
                          overlayRadius: 12,
                        ),
                      ),
                      child: Slider(
                        value: widget.hourOfDay.clamp(5.0, 21.0),
                        min: 5.0,
                        max: 21.0,
                        onChanged: (val) {
                          if (widget.isPlaying) {
                            widget.onTogglePlay();
                          }
                          widget.onHourChanged(val);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shared high-performance CustomPainter rendering ray-traced sunbeams,
/// cast shadows from architectural blockers & furniture, compass orb, and hotspot irradiance halos.
class SunlightOverlayPainter extends CustomPainter {
  final SunlightFrameResult frame;
  final ColorScheme colors;
  final bool showEnclosurePerimeter;
  final List<Offset> perimeterPolygon;
  final List<WallBlockerSegment> blockers;
  final List<RoomHotspot> hotspots;

  const SunlightOverlayPainter({
    required this.frame,
    required this.colors,
    this.showEnclosurePerimeter = false,
    this.perimeterPolygon = const [],
    this.blockers = const [],
    this.hotspots = const [],
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (showEnclosurePerimeter) {
      _paintEnclosureBackground(canvas, size);
    }

    // 1. Paint Architectural Cast Shadows first (multiply/ambient darkening on floor)
    final shadowPaint = Paint()..style = PaintingStyle.fill;
    for (final shadow in frame.shadows) {
      if (shadow.castPolygon.length < 3) continue;
      final path = Path()
        ..moveTo(shadow.castPolygon.first.dx, shadow.castPolygon.first.dy);
      for (int i = 1; i < shadow.castPolygon.length; i++) {
        path.lineTo(shadow.castPolygon[i].dx, shadow.castPolygon[i].dy);
      }
      path.close();

      shadowPaint.color = colors.onSurface.withOpacity(shadow.opacity);
      canvas.drawPath(path, shadowPaint);

      // Obstacle solid footprint if furniture/obstacle has >= 3 vertices
      if (shadow.footprint.length >= 3) {
        final fpPath = Path()
          ..moveTo(shadow.footprint.first.dx, shadow.footprint.first.dy);
        for (int i = 1; i < shadow.footprint.length; i++) {
          fpPath.lineTo(shadow.footprint[i].dx, shadow.footprint[i].dy);
        }
        fpPath.close();
        canvas.drawPath(
          fpPath,
          Paint()
            ..color = colors.surfaceContainerHighest.withOpacity(0.85)
            ..style = PaintingStyle.fill,
        );
        canvas.drawPath(
          fpPath,
          Paint()
            ..color = colors.outline
            ..strokeWidth = 1.2
            ..style = PaintingStyle.stroke,
        );
      }
    }

    // 2. Paint Directional Sunbeam Ingress Frustums from Active Windows
    for (final beam in frame.sunbeams) {
      if (beam.points.length < 3) continue;
      final path = Path()..moveTo(beam.points.first.dx, beam.points.first.dy);
      for (int i = 1; i < beam.points.length; i++) {
        path.lineTo(beam.points[i].dx, beam.points[i].dy);
      }
      path.close();

      final alphaStart = (0.42 * beam.intensity).clamp(0.12, 0.48);
      final alphaEnd = (0.06 * beam.intensity).clamp(0.02, 0.14);

      final origin = Offset(
        (beam.points[0].dx + beam.points[1].dx) / 2.0,
        (beam.points[0].dy + beam.points[1].dy) / 2.0,
      );
      final tip = beam.points.length >= 4 ? beam.points[3] : beam.points[2];

      final beamPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.secondary.withOpacity(alphaStart),
            colors.primary.withOpacity(alphaEnd),
          ],
        ).createShader(Rect.fromPoints(origin, tip))
        ..style = PaintingStyle.fill;

      canvas.drawPath(path, beamPaint);

      // Subtle ray vector guide line
      final rayEdgePaint = Paint()
        ..color = colors.secondary.withOpacity(0.35 * beam.intensity)
        ..strokeWidth = 1.1
        ..style = PaintingStyle.stroke;
      canvas.drawLine(beam.points[0], beam.points.last, rayEdgePaint);
      canvas.drawLine(beam.points[1], beam.points[2], rayEdgePaint);
    }

    // 3. Paint Window Aperture Glazing Bars
    final windowGlowPaint = Paint()
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final win in frame.windows) {
      final activeBeam = frame.sunbeams.any((b) => b.windowId == win.id);
      windowGlowPaint.color = activeBeam
          ? colors.secondary
          : colors.outlineVariant.withOpacity(0.75);
      canvas.drawLine(win.start, win.end, windowGlowPaint);
    }

    // 4. Paint Illuminated Hotspot Halos for Blueprint Hotspots
    for (final metric in frame.hotspotMetrics) {
      if (metric.inDirectSunbeam) {
        final haloPaint = Paint()
          ..color = colors.secondary.withOpacity(0.28)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(metric.position, 28.0, haloPaint);

        final ringPaint = Paint()
          ..color = colors.secondary.withOpacity(0.75)
          ..strokeWidth = 1.5
          ..style = PaintingStyle.stroke;
        canvas.drawCircle(metric.position, 28.0, ringPaint);
      }
    }

    // 5. Draw Perimeter Solar Vector Arrow showing live incoming Sun Ray Vector
    _paintSolarVectorOrb(canvas, size);
  }

  void _paintEnclosureBackground(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = colors.surfaceContainerLowest;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    final gridPaint = Paint()
      ..color = colors.outlineVariant.withOpacity(0.22)
      ..strokeWidth = 0.8;
    const step = 28.0;
    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Draw room polygon boundary if defined
    final effectivePoly = perimeterPolygon.length >= 3
        ? perimeterPolygon
        : [
            Offset(size.width * 0.16, size.height * 0.18),
            Offset(size.width * 0.84, size.height * 0.18),
            Offset(size.width * 0.84, size.height * 0.82),
            Offset(size.width * 0.16, size.height * 0.82),
          ];

    final path = Path()..moveTo(effectivePoly.first.dx, effectivePoly.first.dy);
    for (int i = 1; i < effectivePoly.length; i++) {
      path.lineTo(effectivePoly[i].dx, effectivePoly[i].dy);
    }
    path.close();

    canvas.drawPath(
      path,
      Paint()
        ..color = colors.primary.withOpacity(0.05)
        ..style = PaintingStyle.fill,
    );

    final wallPaint = Paint()
      ..color = colors.onSurface.withOpacity(0.75)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    for (final seg in blockers) {
      canvas.drawLine(seg.start, seg.end, wallPaint);
    }
  }

  void _paintSolarVectorOrb(Canvas canvas, Size size) {
    final center = Offset(size.width / 2.0, size.height / 2.0);
    final radius = min(size.width, size.height) * 0.42;
    final orbPos = center + (frame.vectorTowardSun * radius);

    if (!frame.solarPosition.isDaylight) {
      return;
    }

    // Sunbeam direction dashed trajectory vector from Orb toward floorplan center
    final rayLinePaint = Paint()
      ..color = colors.secondary.withOpacity(0.55)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final targetPos = orbPos + (frame.sunRayDirection * 32.0);
    canvas.drawLine(orbPos, targetPos, rayLinePaint);

    // Outer Corona
    canvas.drawCircle(
      orbPos,
      14.0,
      Paint()
        ..color = colors.secondary.withOpacity(0.24)
        ..style = PaintingStyle.fill,
    );

    // Core Solar Disc
    canvas.drawCircle(
      orbPos,
      7.5,
      Paint()
        ..color = colors.secondary
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      orbPos,
      7.5,
      Paint()
        ..color = colors.onSecondary
        ..strokeWidth = 1.4
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant SunlightOverlayPainter oldDelegate) {
    return oldDelegate.frame.solarPosition.hourOfDay !=
            frame.solarPosition.hourOfDay ||
        oldDelegate.frame.solarPosition.dayOfYear !=
            frame.solarPosition.dayOfYear ||
        oldDelegate.frame.buildingRotationDeg != frame.buildingRotationDeg ||
        oldDelegate.frame.sunbeams.length != frame.sunbeams.length ||
        oldDelegate.colors != colors;
  }
}

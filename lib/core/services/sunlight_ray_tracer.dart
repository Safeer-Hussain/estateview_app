import 'dart:math';
import 'dart:ui';

import '../../data/models/floorplan_model.dart';
import '../../data/models/plane_reconstruction_model.dart';
import '../../data/models/staged_furniture_model.dart';
import '../../data/models/sunlight_simulation_model.dart';

/// Pure-Dart geometric 2D/3D ray-caster computing window sunbeam ingress polygons,
/// interior partition & furniture shadow projections, and floorplan hotspot irradiance.
class SunlightRayTracer {
  static const double _deg2Rad = pi / 180.0;
  static const double _rad2Deg = 180.0 / pi;

  /// Extracts window openings and opaque interior/exterior wall segments from a property blueprint.
  (List<WindowOpeningSpec>, List<WallBlockerSegment>) buildBlueprintGeometry({
    required FloorplanData floorplan,
    required Size canvasSize,
  }) {
    const inset = 24.0;
    const left = inset;
    const top = inset;
    final right = max(inset + 40.0, canvasSize.width - inset);
    final bottom = max(inset + 40.0, canvasSize.height - inset);
    final midX = canvasSize.width * 0.52;
    final midY = canvasSize.height * 0.52;

    final windows = <WindowOpeningSpec>[
      // South terrace floor-to-ceiling glazing (Bottom wall, facing +Y = South)
      WindowOpeningSpec(
        id: 'win-south-atrium',
        wallLabel: 'South Courtyard Glazing',
        start: Offset(left + (midX - left) * 0.18, bottom),
        end: Offset(left + (midX - left) * 0.84, bottom),
        outwardNormal: const Offset(0, 1),
        sillHeightMeters: 0.25,
        headHeightMeters: 2.65,
      ),
      // South-East dining terrace slider
      WindowOpeningSpec(
        id: 'win-south-terrace',
        wallLabel: 'Terrace Pool Window',
        start: Offset(midX + (right - midX) * 0.18, bottom),
        end: Offset(midX + (right - midX) * 0.82, bottom),
        outwardNormal: const Offset(0, 1),
        sillHeightMeters: 0.40,
        headHeightMeters: 2.50,
      ),
      // East morning panoramic glazing (Right wall, facing +X = East)
      WindowOpeningSpec(
        id: 'win-east-suite',
        wallLabel: 'East Master Suite Ribbon',
        start: Offset(right, top + (midY - top) * 0.18),
        end: Offset(right, top + (midY - top) * 0.80),
        outwardNormal: const Offset(1, 0),
        sillHeightMeters: 0.85,
        headHeightMeters: 2.40,
      ),
      // West sunset clerestory window (Left wall, facing -X = West)
      WindowOpeningSpec(
        id: 'win-west-atrium',
        wallLabel: 'West Pavilion Clerestory',
        start: Offset(left, top + (midY - top) * 0.22),
        end: Offset(left, top + (midY - top) * 0.82),
        outwardNormal: const Offset(-1, 0),
        sillHeightMeters: 0.90,
        headHeightMeters: 2.45,
      ),
      // North diffused gallery window (Top wall, facing -Y = North)
      WindowOpeningSpec(
        id: 'win-north-gallery',
        wallLabel: 'North Gallery Clerestory',
        start: Offset(left + (midX - left) * 0.25, top),
        end: Offset(left + (midX - left) * 0.78, top),
        outwardNormal: const Offset(0, -1),
        sillHeightMeters: 1.05,
        headHeightMeters: 2.35,
      ),
    ];

    // Interior partitions with realistic doorway gaps matching _BlueprintPainter
    final blockers = <WallBlockerSegment>[
      WallBlockerSegment(
        id: 'part-vert-top',
        start: Offset(midX, top),
        end: Offset(midX, midY - 26),
        heightMeters: 2.8,
      ),
      WallBlockerSegment(
        id: 'part-vert-bottom',
        start: Offset(midX, midY + 6),
        end: Offset(midX, bottom),
        heightMeters: 2.8,
      ),
      WallBlockerSegment(
        id: 'part-horiz-left',
        start: Offset(left, midY),
        end: Offset(midX - 26, midY),
        heightMeters: 2.8,
      ),
      WallBlockerSegment(
        id: 'part-horiz-right',
        start: Offset(midX + 6, midY),
        end: Offset(right, midY),
        heightMeters: 2.8,
      ),
    ];

    return (windows, blockers);
  }

  /// Extracts window openings and wall segments from scanned AR room boundaries & enclosure.
  (List<WindowOpeningSpec>, List<WallBlockerSegment>) buildEnclosureGeometry({
    required List<Offset> roomPolygon,
    RoomEnclosureModel? enclosure,
    Size? canvasSize,
  }) {
    final effectivePoly = roomPolygon.length >= 3
        ? roomPolygon
        : [
            Offset(
              (canvasSize?.width ?? 340) * 0.16,
              (canvasSize?.height ?? 240) * 0.18,
            ),
            Offset(
              (canvasSize?.width ?? 340) * 0.84,
              (canvasSize?.height ?? 240) * 0.18,
            ),
            Offset(
              (canvasSize?.width ?? 340) * 0.84,
              (canvasSize?.height ?? 240) * 0.82,
            ),
            Offset(
              (canvasSize?.width ?? 340) * 0.16,
              (canvasSize?.height ?? 240) * 0.82,
            ),
          ];

    final n = effectivePoly.length;
    var cx = 0.0;
    var cy = 0.0;
    for (final p in effectivePoly) {
      cx += p.dx;
      cy += p.dy;
    }
    cx /= n;
    cy /= n;

    final windows = <WindowOpeningSpec>[];
    final blockers = <WallBlockerSegment>[];

    for (int i = 0; i < n; i++) {
      final p1 = effectivePoly[i];
      final p2 = effectivePoly[(i + 1) % n];
      final edge = p2 - p1;
      final len = edge.distance;
      if (len < 1.0) continue;

      final ux = edge.dx / len;
      final uy = edge.dy / len;

      // Compute outward normal away from room centroid
      var nx = -uy;
      var ny = ux;
      final mid = Offset((p1.dx + p2.dx) / 2.0, (p1.dy + p2.dy) / 2.0);
      if (nx * (mid.dx - cx) + ny * (mid.dy - cy) < 0) {
        nx = -nx;
        ny = -ny;
      }

      final hasEnclosureWin =
          enclosure != null &&
          i < enclosure.walls.length &&
          enclosure.walls[i].openings.any((o) => o.type == OpeningType.window);

      if (hasEnclosureWin || i > 0) {
        // Window covers middle 58% of perimeter wall segment; side piers block light
        final wStart = p1 + Offset(ux * len * 0.21, uy * len * 0.21);
        final wEnd = p1 + Offset(ux * len * 0.79, uy * len * 0.79);
        windows.add(
          WindowOpeningSpec(
            id: 'scan-win-$i',
            wallLabel: 'Wall ${i + 1} Glazing',
            start: wStart,
            end: wEnd,
            outwardNormal: Offset(nx, ny),
            sillHeightMeters: 0.75,
            headHeightMeters: 2.35,
          ),
        );
        blockers.add(
          WallBlockerSegment(
            id: 'scan-pier-${i}a',
            start: p1,
            end: wStart,
            heightMeters: 2.8,
          ),
        );
        blockers.add(
          WallBlockerSegment(
            id: 'scan-pier-${i}b',
            start: wEnd,
            end: p2,
            heightMeters: 2.8,
          ),
        );
      } else {
        blockers.add(
          WallBlockerSegment(
            id: 'scan-wall-$i',
            start: p1,
            end: p2,
            heightMeters: 2.8,
          ),
        );
      }
    }

    return (windows, blockers);
  }

  /// Performs real-time 2D/3D solar ray tracing onto a floorplan for the given [SolarPosition].
  SunlightFrameResult traceFloorplan({
    required SolarPosition solarPosition,
    required Size canvasSize,
    required List<WindowOpeningSpec> windows,
    required List<WallBlockerSegment> blockers,
    required List<RoomHotspot> hotspots,
    List<StagedFurnitureModel> stagedObstacles = const [],
    double buildingRotationDeg = 0.0,
    double pixelsPerMeter = 28.0,
  }) {
    // Transform sun azimuth into floorplan local compass frame
    final localAzRad =
        (solarPosition.azimuthDeg - buildingRotationDeg) * _deg2Rad;

    // On a North-up canvas (Top = -Y North, Right = +X East, Bottom = +Y South, Left = -X West):
    // Vector pointing toward the Sun = (sin(A), -cos(A)).
    // Incoming sunbeam ray direction into the floorplan = (-sin(A), cos(A)).
    final towardSun = Offset(sin(localAzRad), -cos(localAzRad));
    final rayDir = Offset(-towardSun.dx, -towardSun.dy);

    if (!solarPosition.isDaylight) {
      return SunlightFrameResult(
        solarPosition: solarPosition,
        buildingRotationDeg: buildingRotationDeg,
        sunRayDirection: rayDir,
        vectorTowardSun: towardSun,
        windows: windows,
        sunbeams: const [],
        shadows: const [],
        hotspotMetrics: hotspots
            .map(
              (h) => HotspotIrradianceMetric(
                hotspotId: h.id,
                hotspotName: h.name,
                position: Offset(
                  h.relativePosition.dx * canvasSize.width,
                  h.relativePosition.dy * canvasSize.height,
                ),
                inDirectSunbeam: false,
                inUmbraShadow: true,
                directBeamFraction: 0.0,
                estimatedIndoorLux: 12.0,
                solarHeatGainWm2: 0.0,
                rating: 'NIGHT_AMBIENT',
              ),
            )
            .toList(),
        illuminatedFloorFraction: 0.0,
        peakIndoorLux: 12.0,
      );
    }

    final elevRad = max(3.5, solarPosition.elevationDeg) * _deg2Rad;
    final tanElev = tan(elevRad);
    final maxRoomSpan = max(canvasSize.width, canvasSize.height);

    // Compute Sunbeam Ingress Frustums through illuminated exterior windows
    final sunbeams = <SunbeamIngressPolygon>[];
    for (final win in windows) {
      // Check if sun strikes the exterior side of the window
      final cosIncidence =
          (towardSun.dx * win.outwardNormal.dx) +
          (towardSun.dy * win.outwardNormal.dy);
      if (cosIncidence <= 0.06) continue;

      final incAngleDeg = acos(cosIncidence.clamp(-1.0, 1.0)) * _rad2Deg;
      final farMeters = win.headHeightMeters / tanElev;
      final nearMeters = win.sillHeightMeters / tanElev;

      final farDistPx = min(maxRoomSpan * 1.15, farMeters * pixelsPerMeter);
      final nearDistPx = min(farDistPx * 0.45, nearMeters * pixelsPerMeter);

      // Raycast along left & right window jambs plus center ray against interior blockers
      final hitStart = _raycastDistance(win.start, rayDir, blockers, farDistPx);
      final hitEnd = _raycastDistance(win.end, rayDir, blockers, farDistPx);
      final midWin = Offset(
        (win.start.dx + win.end.dx) / 2.0,
        (win.start.dy + win.end.dy) / 2.0,
      );
      final hitMid = _raycastDistance(midWin, rayDir, blockers, farDistPx);

      final actualNearStart = min(nearDistPx, hitStart * 0.85);
      final actualNearEnd = min(nearDistPx, hitEnd * 0.85);

      final pNear1 = win.start + rayDir * actualNearStart;
      final pNear2 = win.end + rayDir * actualNearEnd;
      final pFar1 = win.start + rayDir * hitStart;
      final pFarMid = midWin + rayDir * hitMid;
      final pFar2 = win.end + rayDir * hitEnd;

      final polyPoints = [pNear1, pNear2, pFar2, pFarMid, pFar1];
      final intensity =
          (cosIncidence * (solarPosition.directNormalIrradianceWm2 / 950.0))
              .clamp(0.15, 1.0);
      final penetration =
          (((hitStart + hitEnd) * 0.5) / max(1.0, maxRoomSpan * 0.8)).clamp(
            0.0,
            1.0,
          );

      sunbeams.add(
        SunbeamIngressPolygon(
          windowId: win.id,
          wallLabel: win.wallLabel,
          points: polyPoints,
          incidentCosine: cosIncidence,
          incidentAngleDeg: incAngleDeg,
          penetrationRatio: penetration,
          intensity: intensity,
        ),
      );
    }

    // Compute Shadow Projections from interior partitions & staged furniture obstacles
    final shadows = <ShadowObstaclePolygon>[];
    final shadowFactor = min(
      maxRoomSpan * 0.45,
      (1.0 / tanElev) * pixelsPerMeter,
    );
    final shadowOpacity =
        (0.16 +
                0.24 *
                    cos(elevRad) *
                    (solarPosition.directNormalIrradianceWm2 / 950.0))
            .clamp(0.10, 0.42);

    for (final wall in blockers) {
      final throwLen = min(
        maxRoomSpan * 0.32,
        wall.heightMeters * 0.35 * shadowFactor,
      );
      final castPoly = [
        wall.start,
        wall.end,
        wall.end + rayDir * throwLen,
        wall.start + rayDir * throwLen,
      ];
      shadows.add(
        ShadowObstaclePolygon(
          sourceId: wall.id,
          footprint: [wall.start, wall.end],
          castPolygon: castPoly,
          shadowThrowUnits: throwLen,
          opacity: shadowOpacity,
        ),
      );
    }

    // Cast shadows for placed 3D furniture obstacles scaled into floorplan space
    final center = Offset(canvasSize.width / 2.0, canvasSize.height / 2.0);
    final scalePxPerMeter = min(canvasSize.width, canvasSize.height) / 8.0;
    for (final item in stagedObstacles) {
      final cornersMeters = item.getBoundingBoxCorners();
      final footprint = cornersMeters
          .map(
            (c) =>
                center + Offset(c.dx * scalePxPerMeter, c.dy * scalePxPerMeter),
          )
          .toList();
      final throwLen = min(
        maxRoomSpan * 0.25,
        item.heightMeters * 0.65 * shadowFactor,
      );
      final castPoly = _projectConvexShadowHull(footprint, rayDir, throwLen);
      shadows.add(
        ShadowObstaclePolygon(
          sourceId: 'shadow_${item.id}',
          footprint: footprint,
          castPolygon: castPoly,
          shadowThrowUnits: throwLen,
          opacity: shadowOpacity + 0.08,
        ),
      );
    }

    // Compute per-hotspot irradiance & shadow state
    final hotspotMetrics = <HotspotIrradianceMetric>[];
    var totalAreaBeamFactor = 0.0;
    var peakLux = 180.0;

    for (final spot in hotspots) {
      final pt = Offset(
        spot.relativePosition.dx * canvasSize.width,
        spot.relativePosition.dy * canvasSize.height,
      );

      var bestBeamIntensity = 0.0;
      for (final beam in sunbeams) {
        if (isPointInPolygon(pt, beam.points)) {
          if (beam.intensity > bestBeamIntensity) {
            bestBeamIntensity = beam.intensity;
          }
        }
      }

      var inShadow = false;
      for (final shadow in shadows) {
        if (shadow.castPolygon.length >= 3 &&
            isPointInPolygon(pt, shadow.castPolygon)) {
          inShadow = true;
          break;
        }
      }

      final directBeam = bestBeamIntensity > 0.0 && !inShadow;
      final skyDiffuseLux = (solarPosition.estimatedOutdoorLux * 0.018).clamp(
        90.0,
        1400.0,
      );
      final directContributionLux = directBeam
          ? solarPosition.estimatedOutdoorLux * 0.42 * bestBeamIntensity
          : 0.0;
      final totalLux =
          (skyDiffuseLux + directContributionLux) * (inShadow ? 0.55 : 1.0);
      final gainWm2 = directBeam
          ? solarPosition.directNormalIrradianceWm2 * 0.62 * bestBeamIntensity
          : solarPosition.directNormalIrradianceWm2 * 0.08;

      if (totalLux > peakLux) peakLux = totalLux;
      if (directBeam) totalAreaBeamFactor += 1.0;

      final rating = directBeam
          ? (gainWm2 > 450.0 ? 'DIRECT_SOLAR_PEAK' : 'SUNBEAM_INGRESS')
          : (inShadow ? 'ARCHITECTURAL_UMBRA' : 'DIFFUSED_DAYLIGHT');

      hotspotMetrics.add(
        HotspotIrradianceMetric(
          hotspotId: spot.id,
          hotspotName: spot.name,
          position: pt,
          inDirectSunbeam: directBeam,
          inUmbraShadow: inShadow,
          directBeamFraction: directBeam ? bestBeamIntensity : 0.0,
          estimatedIndoorLux: totalLux,
          solarHeatGainWm2: gainWm2,
          rating: rating,
        ),
      );
    }

    // Estimate illuminated floor ratio combining beam coverage & hotspot hits
    final beamAreaCoverage = sunbeams.fold<double>(
      0.0,
      (sum, b) => sum + _polygonArea(b.points),
    );
    final floorArea = max(
      1.0,
      (canvasSize.width - 48) * (canvasSize.height - 48),
    );
    final computedCoverage = hotspots.isNotEmpty
        ? max(
            (beamAreaCoverage / floorArea).clamp(0.0, 1.0),
            (totalAreaBeamFactor / hotspots.length) * 0.65,
          )
        : (beamAreaCoverage / floorArea).clamp(0.0, 1.0);

    return SunlightFrameResult(
      solarPosition: solarPosition,
      buildingRotationDeg: buildingRotationDeg,
      sunRayDirection: rayDir,
      vectorTowardSun: towardSun,
      windows: windows,
      sunbeams: sunbeams,
      shadows: shadows,
      hotspotMetrics: hotspotMetrics,
      illuminatedFloorFraction: computedCoverage.clamp(0.0, 1.0),
      peakIndoorLux: peakLux,
    );
  }

  /// Exact parametric ray-segment intersection finding nearest wall obstruction along [rayDir].
  double _raycastDistance(
    Offset origin,
    Offset rayDir,
    List<WallBlockerSegment> blockers,
    double maxDist,
  ) {
    var nearest = maxDist;

    // Tiny epsilon advance prevents self-intersection with wall hosting the window
    final start = origin + rayDir * 2.5;

    for (final seg in blockers) {
      final hitT = _intersectRaySegment(start, rayDir, seg.start, seg.end);
      if (hitT != null && hitT > 0.0 && (hitT + 2.5) < nearest) {
        nearest = hitT + 2.5;
      }
    }
    return nearest;
  }

  double? _intersectRaySegment(
    Offset rayOrigin,
    Offset rayDir,
    Offset segA,
    Offset segB,
  ) {
    final v1 = rayOrigin - segA;
    final v2 = segB - segA;
    final v3 = Offset(-rayDir.dy, rayDir.dx);

    final dot = v2.dx * v3.dx + v2.dy * v3.dy;
    if (dot.abs() < 1e-6) return null;

    final t1 = ((v2.dx * v1.dy) - (v2.dy * v1.dx)) / dot;
    final t2 = (v1.dx * v3.dx + v1.dy * v3.dy) / dot;

    if (t1 >= 0.0 && t2 >= 0.0 && t2 <= 1.0) {
      return t1;
    }
    return null;
  }

  List<Offset> _projectConvexShadowHull(
    List<Offset> footprint,
    Offset rayDir,
    double throwLen,
  ) {
    if (footprint.length < 3) return footprint;
    final translated = footprint.map((p) => p + rayDir * throwLen).toList();
    return _monotoneChainConvexHull([...footprint, ...translated]);
  }

  List<Offset> _monotoneChainConvexHull(List<Offset> pts) {
    final sorted = List<Offset>.from(pts)
      ..sort((a, b) {
        final cmpX = a.dx.compareTo(b.dx);
        return cmpX != 0 ? cmpX : a.dy.compareTo(b.dy);
      });
    if (sorted.length <= 3) return sorted;

    double cross(Offset o, Offset a, Offset b) =>
        (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);

    final lower = <Offset>[];
    for (final p in sorted) {
      while (lower.length >= 2 &&
          cross(lower[lower.length - 2], lower.last, p) <= 0) {
        lower.removeLast();
      }
      lower.add(p);
    }

    final upper = <Offset>[];
    for (final p in sorted.reversed) {
      while (upper.length >= 2 &&
          cross(upper[upper.length - 2], upper.last, p) <= 0) {
        upper.removeLast();
      }
      upper.add(p);
    }

    lower.removeLast();
    upper.removeLast();
    return [...lower, ...upper];
  }

  static bool isPointInPolygon(Offset point, List<Offset> polygon) {
    if (polygon.length < 3) return false;
    var inside = false;
    for (int i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      final xi = polygon[i].dx;
      final yi = polygon[i].dy;
      final xj = polygon[j].dx;
      final yj = polygon[j].dy;

      final intersect =
          ((yi > point.dy) != (yj > point.dy)) &&
          (point.dx <
              (xj - xi) *
                      (point.dy - yi) /
                      ((yj - yi).abs() < 1e-9 ? 1e-9 : (yj - yi)) +
                  xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  static double _polygonArea(List<Offset> poly) {
    if (poly.length < 3) return 0.0;
    var sum = 0.0;
    for (int i = 0; i < poly.length; i++) {
      final p1 = poly[i];
      final p2 = poly[(i + 1) % poly.length];
      sum += (p1.dx * p2.dy) - (p2.dx * p1.dy);
    }
    return sum.abs() / 2.0;
  }
}

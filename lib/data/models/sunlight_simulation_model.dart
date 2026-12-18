import 'dart:ui';

enum SolarSeason {
  springEquinox(
    dayOfYear: 80,
    shortLabel: 'Spring',
    fullLabel: 'Equinox (Mar 21)',
  ),
  summerSolstice(
    dayOfYear: 172,
    shortLabel: 'Summer',
    fullLabel: 'Solstice (Jun 21)',
  ),
  autumnEquinox(
    dayOfYear: 265,
    shortLabel: 'Autumn',
    fullLabel: 'Equinox (Sep 22)',
  ),
  winterSolstice(
    dayOfYear: 355,
    shortLabel: 'Winter',
    fullLabel: 'Solstice (Dec 21)',
  );

  final int dayOfYear;
  final String shortLabel;
  final String fullLabel;

  const SolarSeason({
    required this.dayOfYear,
    required this.shortLabel,
    required this.fullLabel,
  });
}

class SolarPosition {
  final double latitudeDeg;
  final double longitudeDeg;
  final int dayOfYear;
  final double hourOfDay;
  final double azimuthDeg;
  final double elevationDeg;
  final double zenithDeg;
  final double declinationDeg;
  final double equationOfTimeMinutes;
  final double sunriseHour;
  final double sunsetHour;
  final double directNormalIrradianceWm2;
  final double estimatedOutdoorLux;
  final String exposureLabel;

  const SolarPosition({
    required this.latitudeDeg,
    required this.longitudeDeg,
    required this.dayOfYear,
    required this.hourOfDay,
    required this.azimuthDeg,
    required this.elevationDeg,
    required this.zenithDeg,
    required this.declinationDeg,
    required this.equationOfTimeMinutes,
    required this.sunriseHour,
    required this.sunsetHour,
    required this.directNormalIrradianceWm2,
    required this.estimatedOutdoorLux,
    required this.exposureLabel,
  });

  bool get isDaylight => elevationDeg > 0.0;

  String get formattedClockTime {
    final normalized = hourOfDay % 24.0;
    final totalMinutes = (normalized * 60).round();
    final hours24 = (totalMinutes ~/ 60) % 24;
    final minutes = totalMinutes % 60;
    final suffix = hours24 >= 12 ? 'PM' : 'AM';
    final hours12 = hours24 % 12 == 0 ? 12 : hours24 % 12;
    final minPadded = minutes.toString().padLeft(2, '0');
    return '$hours12:$minPadded $suffix';
  }
}

class WindowOpeningSpec {
  final String id;
  final String wallLabel;
  final Offset start;
  final Offset end;
  final Offset outwardNormal;
  final double sillHeightMeters;
  final double headHeightMeters;

  const WindowOpeningSpec({
    required this.id,
    required this.wallLabel,
    required this.start,
    required this.end,
    required this.outwardNormal,
    required this.sillHeightMeters,
    required this.headHeightMeters,
  });

  double get widthUnits => (end - start).distance;
}

class WallBlockerSegment {
  final String id;
  final Offset start;
  final Offset end;
  final double heightMeters;

  const WallBlockerSegment({
    required this.id,
    required this.start,
    required this.end,
    required this.heightMeters,
  });
}

class SunbeamIngressPolygon {
  final String windowId;
  final String wallLabel;
  final List<Offset> points;
  final double incidentCosine;
  final double incidentAngleDeg;
  final double penetrationRatio;
  final double intensity;

  const SunbeamIngressPolygon({
    required this.windowId,
    required this.wallLabel,
    required this.points,
    required this.incidentCosine,
    required this.incidentAngleDeg,
    required this.penetrationRatio,
    required this.intensity,
  });
}

class ShadowObstaclePolygon {
  final String sourceId;
  final List<Offset> footprint;
  final List<Offset> castPolygon;
  final double shadowThrowUnits;
  final double opacity;

  const ShadowObstaclePolygon({
    required this.sourceId,
    required this.footprint,
    required this.castPolygon,
    required this.shadowThrowUnits,
    required this.opacity,
  });
}

class HotspotIrradianceMetric {
  final String hotspotId;
  final String hotspotName;
  final Offset position;
  final bool inDirectSunbeam;
  final bool inUmbraShadow;
  final double directBeamFraction;
  final double estimatedIndoorLux;
  final double solarHeatGainWm2;
  final String rating;

  const HotspotIrradianceMetric({
    required this.hotspotId,
    required this.hotspotName,
    required this.position,
    required this.inDirectSunbeam,
    required this.inUmbraShadow,
    required this.directBeamFraction,
    required this.estimatedIndoorLux,
    required this.solarHeatGainWm2,
    required this.rating,
  });
}

class SunlightFrameResult {
  final SolarPosition solarPosition;
  final double buildingRotationDeg;
  final Offset sunRayDirection;
  final Offset vectorTowardSun;
  final List<WindowOpeningSpec> windows;
  final List<SunbeamIngressPolygon> sunbeams;
  final List<ShadowObstaclePolygon> shadows;
  final List<HotspotIrradianceMetric> hotspotMetrics;
  final double illuminatedFloorFraction;
  final double peakIndoorLux;

  const SunlightFrameResult({
    required this.solarPosition,
    required this.buildingRotationDeg,
    required this.sunRayDirection,
    required this.vectorTowardSun,
    required this.windows,
    required this.sunbeams,
    required this.shadows,
    required this.hotspotMetrics,
    required this.illuminatedFloorFraction,
    required this.peakIndoorLux,
  });
}

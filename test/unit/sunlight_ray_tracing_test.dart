import 'package:estate_view_app/core/services/solar_ephemeris_service.dart';
import 'package:estate_view_app/core/services/sunlight_ray_tracer.dart';
import 'package:estate_view_app/data/models/floorplan_model.dart';
import 'package:estate_view_app/data/models/staged_furniture_model.dart';
import 'package:estate_view_app/data/models/sunlight_simulation_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SolarEphemerisService Astronomical Unit Tests', () {
    late SolarEphemerisService ephemeris;

    setUp(() {
      ephemeris = SolarEphemerisService();
    });

    test('1. Spring Equinox solar trajectory progresses East -> South -> West across daylight hours', () {
      // Lahore coordinates (31.5204 N, 74.3587 E, UTC+5)
      final morning = ephemeris.calculateSolarPosition(
        latitudeDeg: 31.5204,
        longitudeDeg: 74.3587,
        dayOfYear: SolarSeason.springEquinox.dayOfYear,
        hourOfDay: 8.5,
        timezoneOffsetHours: 5.0,
      );
      final solarNoon = ephemeris.calculateSolarPosition(
        latitudeDeg: 31.5204,
        longitudeDeg: 74.3587,
        dayOfYear: SolarSeason.springEquinox.dayOfYear,
        hourOfDay: 12.15,
        timezoneOffsetHours: 5.0,
      );
      final afternoon = ephemeris.calculateSolarPosition(
        latitudeDeg: 31.5204,
        longitudeDeg: 74.3587,
        dayOfYear: SolarSeason.springEquinox.dayOfYear,
        hourOfDay: 16.5,
        timezoneOffsetHours: 5.0,
      );

      expect(morning.isDaylight, isTrue);
      expect(morning.azimuthDeg, greaterThan(60.0));
      expect(morning.azimuthDeg, lessThan(135.0));

      // Near solar noon: azimuth passes ~180 (Due South) & peak elevation near 90 - 31.5 = 58.5 deg
      expect(solarNoon.azimuthDeg, closeTo(180.0, 12.0));
      expect(solarNoon.elevationDeg, closeTo(58.5, 3.0));

      // Afternoon: sun is in the West (> 225 deg)
      expect(afternoon.isDaylight, isTrue);
      expect(afternoon.azimuthDeg, greaterThan(225.0));
      expect(afternoon.azimuthDeg, lessThan(290.0));
    });

    test('2. Summer Solstice yields substantially higher solar altitude than Winter Solstice', () {
      final summerNoon = ephemeris.calculateSolarPosition(
        latitudeDeg: 31.5204,
        longitudeDeg: 74.3587,
        dayOfYear: SolarSeason.summerSolstice.dayOfYear,
        hourOfDay: 12.0,
        timezoneOffsetHours: 5.0,
      );
      final winterNoon = ephemeris.calculateSolarPosition(
        latitudeDeg: 31.5204,
        longitudeDeg: 74.3587,
        dayOfYear: SolarSeason.winterSolstice.dayOfYear,
        hourOfDay: 12.0,
        timezoneOffsetHours: 5.0,
      );

      // Expect declination +23.4 in summer vs -23.4 in winter
      expect(summerNoon.declinationDeg, closeTo(23.4, 0.8));
      expect(winterNoon.declinationDeg, closeTo(-23.4, 0.8));
      expect(
        summerNoon.elevationDeg - winterNoon.elevationDeg,
        greaterThan(42.0),
      );
      expect(
        summerNoon.directNormalIrradianceWm2,
        greaterThan(winterNoon.directNormalIrradianceWm2),
      );
    });

    test('3. Nighttime hours report non-daylight negative elevation and zero irradiance', () {
      final night = ephemeris.calculateSolarPosition(
        latitudeDeg: 31.5204,
        longitudeDeg: 74.3587,
        dayOfYear: 80,
        hourOfDay: 23.0,
        timezoneOffsetHours: 5.0,
      );

      expect(night.isDaylight, isFalse);
      expect(night.elevationDeg, lessThan(0.0));
      expect(night.directNormalIrradianceWm2, equals(0.0));
      expect(night.estimatedOutdoorLux, equals(0.0));
      expect(night.exposureLabel, equals('NIGHT_TWILIGHT'));
    });
  });

  group('SunlightRayTracer Geometry & Shadow Projection Tests', () {
    late SolarEphemerisService ephemeris;
    late SunlightRayTracer rayTracer;

    setUp(() {
      ephemeris = SolarEphemerisService();
      rayTracer = SunlightRayTracer();
    });

    test('4. Morning East sun enters East windows and casts Westward floor shadows', () {
      const floorplan = FloorplanData(
        blueprintId: 'bp-solar-01',
        totalAreaSqFt: 2500.0,
        rooms: [
          RoomHotspot(
            id: 'rm-east',
            name: 'East Morning Suite',
            widthFt: 20.0,
            lengthFt: 16.0,
            areaSqFt: 320.0,
            flooringType: 'Oak',
            sunOrientation: 'East',
            relativePosition: Offset(0.75, 0.30),
            description: 'Morning sun',
          ),
          RoomHotspot(
            id: 'rm-west',
            name: 'West Study',
            widthFt: 18.0,
            lengthFt: 14.0,
            areaSqFt: 252.0,
            flooringType: 'Terrazzo',
            sunOrientation: 'West',
            relativePosition: Offset(0.25, 0.30),
            description: 'Shaded morning study',
          ),
        ],
      );

      const canvasSize = Size(360, 240);
      final (windows, blockers) = rayTracer.buildBlueprintGeometry(
        floorplan: floorplan,
        canvasSize: canvasSize,
      );

      final morningPos = ephemeris.calculateSolarPosition(
        latitudeDeg: 31.5204,
        longitudeDeg: 74.3587,
        dayOfYear: SolarSeason.springEquinox.dayOfYear,
        hourOfDay: 8.5,
        timezoneOffsetHours: 5.0,
      );

      final frame = rayTracer.traceFloorplan(
        solarPosition: morningPos,
        canvasSize: canvasSize,
        windows: windows,
        blockers: blockers,
        hotspots: floorplan.rooms,
      );

      // Sun is East (+X), incoming ray travels West (-X)
      expect(frame.vectorTowardSun.dx, greaterThan(0.5));
      expect(frame.sunRayDirection.dx, lessThan(-0.5));

      // East window should admit sunbeam; West window must NOT emit direct morning sunbeam
      expect(frame.sunbeams.any((b) => b.windowId == 'win-east-suite'), isTrue);
      expect(
        frame.sunbeams.any((b) => b.windowId == 'win-west-atrium'),
        isFalse,
      );

      // East room hotspot gets illuminated while interior wall shadows block East beam from reaching West room
      final eastMetric = frame.hotspotMetrics.firstWhere(
        (m) => m.hotspotId == 'rm-east',
      );
      final westMetric = frame.hotspotMetrics.firstWhere(
        (m) => m.hotspotId == 'rm-west',
      );
      expect(eastMetric.inDirectSunbeam, isTrue);
      expect(westMetric.inDirectSunbeam, isFalse);
      expect(
        eastMetric.estimatedIndoorLux,
        greaterThan(westMetric.estimatedIndoorLux),
      );
    });

    test('5. Low Winter solar elevation casts longer shadow throws and generates furniture obstacle umbras', () {
      const canvasSize = Size(360, 240);
      final (windows, blockers) = rayTracer.buildEnclosureGeometry(
        roomPolygon: const [],
        canvasSize: canvasSize,
      );

      final summerNoon = ephemeris.calculateSolarPosition(
        latitudeDeg: 31.5204,
        longitudeDeg: 74.3587,
        dayOfYear: SolarSeason.summerSolstice.dayOfYear,
        hourOfDay: 12.2,
        timezoneOffsetHours: 5.0,
      );
      final winterNoon = ephemeris.calculateSolarPosition(
        latitudeDeg: 31.5204,
        longitudeDeg: 74.3587,
        dayOfYear: SolarSeason.winterSolstice.dayOfYear,
        hourOfDay: 12.2,
        timezoneOffsetHours: 5.0,
      );

      final summerFrame = rayTracer.traceFloorplan(
        solarPosition: summerNoon,
        canvasSize: canvasSize,
        windows: windows,
        blockers: blockers,
        hotspots: const [],
        stagedObstacles: [FurniturePresets.catalog.first],
      );

      final winterFrame = rayTracer.traceFloorplan(
        solarPosition: winterNoon,
        canvasSize: canvasSize,
        windows: windows,
        blockers: blockers,
        hotspots: const [],
        stagedObstacles: [FurniturePresets.catalog.first],
      );

      expect(summerFrame.shadows, isNotEmpty);
      expect(winterFrame.shadows, isNotEmpty);
      expect(
        winterFrame.shadows.last.shadowThrowUnits,
        greaterThan(summerFrame.shadows.last.shadowThrowUnits),
      );
    });
  });
}

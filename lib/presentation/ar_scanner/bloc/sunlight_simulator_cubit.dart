import 'dart:ui';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/services/solar_ephemeris_service.dart';
import '../../../core/services/sunlight_ray_tracer.dart';
import '../../../data/models/floorplan_model.dart';
import '../../../data/models/plane_reconstruction_model.dart';
import '../../../data/models/staged_furniture_model.dart';
import '../../../data/models/sunlight_simulation_model.dart';

class SunlightSimulatorState {
  final double latitudeDeg;
  final double longitudeDeg;
  final SolarSeason season;
  final double hourOfDay;
  final double buildingRotationDeg;
  final bool isPlaying;
  final bool overlayEnabled;
  final SolarPosition solarPosition;

  const SunlightSimulatorState({
    required this.latitudeDeg,
    required this.longitudeDeg,
    required this.season,
    required this.hourOfDay,
    required this.buildingRotationDeg,
    required this.isPlaying,
    required this.overlayEnabled,
    required this.solarPosition,
  });

  factory SunlightSimulatorState.initial(
    SolarEphemerisService ephemeris, {
    double latitudeDeg = 31.4720,
    double longitudeDeg = 74.4390,
    SolarSeason season = SolarSeason.springEquinox,
    double hourOfDay = 14.5,
  }) {
    final pos = ephemeris.calculateSolarPosition(
      latitudeDeg: latitudeDeg,
      longitudeDeg: longitudeDeg,
      dayOfYear: season.dayOfYear,
      hourOfDay: hourOfDay,
    );

    return SunlightSimulatorState(
      latitudeDeg: latitudeDeg,
      longitudeDeg: longitudeDeg,
      season: season,
      hourOfDay: hourOfDay,
      buildingRotationDeg: 0.0,
      isPlaying: false,
      overlayEnabled: true,
      solarPosition: pos,
    );
  }

  SunlightSimulatorState copyWith({
    double? latitudeDeg,
    double? longitudeDeg,
    SolarSeason? season,
    double? hourOfDay,
    double? buildingRotationDeg,
    bool? isPlaying,
    bool? overlayEnabled,
    SolarPosition? solarPosition,
  }) {
    return SunlightSimulatorState(
      latitudeDeg: latitudeDeg ?? this.latitudeDeg,
      longitudeDeg: longitudeDeg ?? this.longitudeDeg,
      season: season ?? this.season,
      hourOfDay: hourOfDay ?? this.hourOfDay,
      buildingRotationDeg: buildingRotationDeg ?? this.buildingRotationDeg,
      isPlaying: isPlaying ?? this.isPlaying,
      overlayEnabled: overlayEnabled ?? this.overlayEnabled,
      solarPosition: solarPosition ?? this.solarPosition,
    );
  }
}

class SunlightSimulatorCubit extends Cubit<SunlightSimulatorState> {
  final SolarEphemerisService _ephemeris;
  final SunlightRayTracer _rayTracer;

  SunlightSimulatorCubit({
    SolarEphemerisService? ephemeris,
    SunlightRayTracer? rayTracer,
  }) : _ephemeris = ephemeris ?? SolarEphemerisService(),
       _rayTracer = rayTracer ?? SunlightRayTracer(),
       super(
         SunlightSimulatorState.initial(ephemeris ?? SolarEphemerisService()),
       );

  void setLocation({
    required double latitudeDeg,
    required double longitudeDeg,
  }) {
    final pos = _ephemeris.calculateSolarPosition(
      latitudeDeg: latitudeDeg,
      longitudeDeg: longitudeDeg,
      dayOfYear: state.season.dayOfYear,
      hourOfDay: state.hourOfDay,
    );
    emit(
      state.copyWith(
        latitudeDeg: latitudeDeg,
        longitudeDeg: longitudeDeg,
        solarPosition: pos,
      ),
    );
  }

  void setHourOfDay(double hour) {
    final clamped = hour.clamp(5.0, 21.0);
    final pos = _ephemeris.calculateSolarPosition(
      latitudeDeg: state.latitudeDeg,
      longitudeDeg: state.longitudeDeg,
      dayOfYear: state.season.dayOfYear,
      hourOfDay: clamped,
    );
    emit(state.copyWith(hourOfDay: clamped, solarPosition: pos));
  }

  void setSeason(SolarSeason season) {
    final pos = _ephemeris.calculateSolarPosition(
      latitudeDeg: state.latitudeDeg,
      longitudeDeg: state.longitudeDeg,
      dayOfYear: season.dayOfYear,
      hourOfDay: state.hourOfDay,
    );
    emit(state.copyWith(season: season, solarPosition: pos));
  }

  void setBuildingRotation(double degrees) {
    final normalized = ((degrees % 360.0) + 360.0) % 360.0;
    emit(state.copyWith(buildingRotationDeg: normalized));
  }

  void setPlaying(bool playing) {
    emit(state.copyWith(isPlaying: playing, overlayEnabled: true));
  }

  void toggleOverlay(bool enabled) {
    emit(
      state.copyWith(
        overlayEnabled: enabled,
        isPlaying: enabled ? state.isPlaying : false,
      ),
    );
  }

  /// Evaluates current frame ray tracing against blueprint floorplan geometry.
  SunlightFrameResult traceBlueprint({
    required FloorplanData floorplan,
    required Size canvasSize,
  }) {
    final (windows, blockers) = _rayTracer.buildBlueprintGeometry(
      floorplan: floorplan,
      canvasSize: canvasSize,
    );
    return _rayTracer.traceFloorplan(
      solarPosition: state.solarPosition,
      canvasSize: canvasSize,
      windows: windows,
      blockers: blockers,
      hotspots: floorplan.rooms,
      buildingRotationDeg: state.buildingRotationDeg,
    );
  }

  /// Evaluates current frame ray tracing against AR scanned enclosure & staged furniture.
  SunlightFrameResult traceArRoom({
    required Size canvasSize,
    required List<Offset> roomPolygon,
    RoomEnclosureModel? enclosure,
    List<StagedFurnitureModel> stagedObstacles = const [],
  }) {
    final (windows, blockers) = _rayTracer.buildEnclosureGeometry(
      roomPolygon: roomPolygon,
      enclosure: enclosure,
      canvasSize: canvasSize,
    );
    return _rayTracer.traceFloorplan(
      solarPosition: state.solarPosition,
      canvasSize: canvasSize,
      windows: windows,
      blockers: blockers,
      hotspots: const [],
      stagedObstacles: stagedObstacles,
      buildingRotationDeg: state.buildingRotationDeg,
    );
  }
}

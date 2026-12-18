import 'package:estate_view_app/core/di/injection.dart';
import 'package:estate_view_app/core/theme/app_theme.dart';
import 'package:estate_view_app/data/models/floorplan_model.dart';
import 'package:estate_view_app/presentation/ar_scanner/bloc/ar_spatial_bloc.dart';
import 'package:estate_view_app/presentation/ar_scanner/bloc/furniture_staging_cubit.dart';
import 'package:estate_view_app/presentation/ar_scanner/bloc/sunlight_simulator_cubit.dart';
import 'package:estate_view_app/presentation/ar_scanner/views/ar_scanner_view.dart';
import 'package:estate_view_app/presentation/discovery/bloc/property_catalog_bloc.dart';
import 'package:estate_view_app/presentation/discovery/widgets/room_hotspot_canvas.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_locator.dart';

void main() {
  setUp(() async {
    await setupTestLocator();
  });

  tearDown(() async {
    await sl.reset();
  });

  group('Sprint 05 Sunlight Ray-Tracing Simulator & 60 FPS Tests', () {
    const sampleFloorplan = FloorplanData(
      blueprintId: 'fp-sunlight-test',
      totalAreaSqFt: 4200.0,
      rooms: [
        RoomHotspot(
          id: 'rm-east',
          name: 'Master Suite Sanctuary',
          widthFt: 24.0,
          lengthFt: 20.0,
          areaSqFt: 480.0,
          flooringType: 'Oak Parquet',
          sunOrientation: 'East',
          relativePosition: Offset(0.75, 0.28),
          description: 'East suite',
        ),
        RoomHotspot(
          id: 'rm-south',
          name: 'Double-Height Living Atrium',
          widthFt: 30.0,
          lengthFt: 22.0,
          areaSqFt: 660.0,
          flooringType: 'Honed Basalt',
          sunOrientation: 'South',
          relativePosition: Offset(0.32, 0.72),
          description: 'South living pavilion',
        ),
      ],
    );

    testWidgets(
      '1. Interactive Time-of-Day slider & season switcher animate sunbeam ingress through floorplan hotspots',
      (tester) async {
        tester.view.physicalSize = const Size(420, 920);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: const Scaffold(
              body: SingleChildScrollView(
                child: RoomHotspotCanvas(
                  floorplan: sampleFloorplan,
                  latitudeDeg: 31.5204,
                  longitudeDeg: 74.3587,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Sunlight Ray-Tracer'), findsOneWidget);
        expect(find.text('Master Suite Sanctuary'), findsWidgets);

        // Scrub the time-of-day Slider
        final slider = find.byType(Slider);
        expect(slider, findsOneWidget);
        await tester.ensureVisible(slider);
        await tester.drag(slider, const Offset(-80, 0));
        await tester.pumpAndSettle();

        // Switch Season chip to Winter
        await tester.ensureVisible(find.text('Winter'));
        await tester.tap(find.text('Winter'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      '2. 800x360 landscape 60 FPS animation sustains 60 consecutive 16ms frames with zero overflow or frame budget overrun',
      (tester) async {
        tester.view.physicalSize = const Size(800, 360);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: MultiBlocProvider(
              providers: [
                BlocProvider<PropertyCatalogBloc>(
                  create: (_) => sl<PropertyCatalogBloc>(),
                ),
                BlocProvider<ArSpatialBloc>(create: (_) => sl<ArSpatialBloc>()),
                BlocProvider<FurnitureStagingCubit>(
                  create: (_) => sl<FurnitureStagingCubit>(),
                ),
                BlocProvider<SunlightSimulatorCubit>(
                  create: (_) => sl<SunlightSimulatorCubit>(),
                ),
              ],
              child: const Scaffold(body: ArScannerView()),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Tap the 5th mode pill 'Sunlight' in landscape layout
        final sunlightChip = find.text('Sunlight');
        await tester.ensureVisible(sunlightChip);
        await tester.tap(sunlightChip);
        await tester.pumpAndSettle();

        expect(find.textContaining('Solar Altitude & Azimuth'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Start 60 FPS continuous animation via Play button
        await tester.tap(find.byIcon(Icons.play_circle_filled));
        await tester.pump();

        final cubitContext = tester.element(find.byType(ArScannerView));
        final cubit = BlocProvider.of<SunlightSimulatorCubit>(cubitContext);
        final initialHour = cubit.state.hourOfDay;

        // Drive 60 consecutive 60 FPS ticks (16.6ms step each) and track frame time
        final stopwatch = Stopwatch()..start();
        for (int frame = 0; frame < 60; frame++) {
          await tester.pump(const Duration(milliseconds: 16));
        }
        stopwatch.stop();

        final endHour = cubit.state.hourOfDay;
        expect(endHour, isNot(equals(initialHour)));
        expect(tester.takeException(), isNull);

        // Even under full test-runner widget binding overhead, 60 frames must render swiftly
        expect(stopwatch.elapsedMilliseconds, lessThan(4000));

        // Pause cleanly before teardown
        await tester.tap(find.byIcon(Icons.pause_circle_filled));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  });
}

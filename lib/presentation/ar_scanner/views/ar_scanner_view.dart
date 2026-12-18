import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/app_feedback.dart';
import '../../discovery/bloc/property_catalog_bloc.dart';
import '../bloc/ar_spatial_bloc.dart';
import '../bloc/furniture_staging_cubit.dart';
import '../bloc/sunlight_simulator_cubit.dart';
import '../widgets/furniture_catalog_sheet.dart';
import '../widgets/furniture_staging_canvas.dart';
import '../widgets/point_cloud_visualizer.dart';
import '../widgets/room_enclosure_visualizer.dart';
import '../widgets/solar_azimuth_gauge.dart';
import '../widgets/spatial_archive_share_sheet.dart';
import '../widgets/spatial_viewport_canvas.dart';
import '../widgets/sunlight_ray_trace_canvas.dart';
import '../../../data/models/sunlight_simulation_model.dart';

class ArScannerView extends StatefulWidget {
  const ArScannerView({super.key});

  @override
  State<ArScannerView> createState() => _ArScannerViewState();
}

class _ArScannerViewState extends State<ArScannerView> {
  final TextEditingController _roomNameController = TextEditingController(
    text: 'Master Bedroom Suite',
  );
  String _selectedPropertyId = 'prop-lahore-01';
  bool _isStagingActive = false;
  bool _isSunlightActive = false;

  @override
  void initState() {
    super.initState();
    context.read<ArSpatialBloc>().add(const InitializeArSessionEvent());
    context.read<FurnitureStagingCubit>().loadStagedFurniture(
      _selectedPropertyId,
    );
  }

  @override
  void dispose() {
    _roomNameController.dispose();
    super.dispose();
  }

  void _openFurnitureCatalog(BuildContext context, List<Offset> floorAnchors) {
    FurnitureCatalogSheet.show(
      context,
      onSelectPreset: (preset) {
        context.read<FurnitureStagingCubit>().placePresetItem(
          preset,
          const Offset(0.0, 0.0),
          floorPolygon: floorAnchors,
        );
        AppFeedback.showSuccess(
          context,
          'Staged ${preset.name} on room floorplan.',
        );
      },
    );
  }

  void _openArchiveShareSheet(BuildContext context, ArSpatialState state) {
    final stagingItems = context
        .read<FurnitureStagingCubit>()
        .state
        .placedItems;
    final roomName = _roomNameController.text.trim().isEmpty
        ? 'Master Bedroom Suite'
        : _roomNameController.text.trim();

    SpatialArchiveShareSheet.show(
      context,
      propertyId: _selectedPropertyId,
      roomName: roomName,
      anchors: state.anchors,
      existingEnclosure: state.roomEnclosure,
      stagedFurniture: stagingItems,
    );
  }

  void _showSaveScanModal(BuildContext context, ArSpatialState state) {
    final colors = Theme.of(context).colorScheme;
    final properties = context
        .read<PropertyCatalogBloc>()
        .state
        .allUnfilteredProperties;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetContext) {
        return Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(bottomSheetContext).viewInsets.bottom,
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: colors.outlineVariant,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.save_outlined,
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Save Floorplan Measurement',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                            Text(
                              '${state.areaSqFt.toStringAsFixed(1)} sq.ft | ${state.anchors.length} Wall Anchors',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(),
                  const SizedBox(height: 12),

                  // Room Name Field
                  TextFormField(
                    controller: _roomNameController,
                    decoration: const InputDecoration(
                      labelText: 'Room / Space Name',
                      prefixIcon: Icon(Icons.meeting_room_outlined),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Property Selector Dropdown
                  if (properties.isNotEmpty)
                    DropdownButtonFormField<String>(
                      value: _selectedPropertyId,
                      decoration: const InputDecoration(
                        labelText: 'Associate with Property',
                        prefixIcon: Icon(Icons.apartment_outlined),
                      ),
                      items: properties.map((p) {
                        return DropdownMenuItem(
                          value: p.id,
                          child: Text(
                            p.title,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13),
                          ),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedPropertyId = val);
                          context
                              .read<FurnitureStagingCubit>()
                              .loadStagedFurniture(val);
                        }
                      },
                    ),
                  const SizedBox(height: 20),

                  ElevatedButton(
                    onPressed: () {
                      context.read<ArSpatialBloc>().add(
                        SaveRoomScanEvent(
                          propertyId: _selectedPropertyId,
                          roomName: _roomNameController.text.trim(),
                        ),
                      );
                      Navigator.of(bottomSheetContext).pop();
                      AppFeedback.showSuccess(
                        context,
                        'Floorplan scan for ${_roomNameController.text} saved to portfolio.',
                      );
                    },
                    child: const Text('Confirm & Persist to Portfolio'),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isLandscape =
        MediaQuery.of(context).orientation == Orientation.landscape;

    return BlocConsumer<ArSpatialBloc, ArSpatialState>(
      listener: (context, state) {
        if (state.message != null &&
            state.message!.isNotEmpty &&
            !state.isSaved) {
          // message notification
        }
      },
      builder: (context, state) {
        return isLandscape
            ? _buildLandscapeLayout(context, colors, state)
            : _buildPortraitLayout(context, colors, state);
      },
    );
  }

  Widget _buildPortraitLayout(
    BuildContext context,
    ColorScheme colors,
    ArSpatialState state,
  ) {
    return Stack(
      children: [
        Column(
          children: [
            // Spatial Viewport Canvas (2D Planar vs 3D LiDAR vs 3D Wireframe Enclosure vs 3D Staging)
            Expanded(
              flex: 6,
              child: Stack(
                children: [
                  if (_isSunlightActive)
                    _buildSunlightViewport(context, state)
                  else if (_isStagingActive)
                    BlocBuilder<FurnitureStagingCubit, FurnitureStagingState>(
                      builder: (context, stagingState) {
                        return FurnitureStagingCanvas(
                          floorAnchors: state.anchors,
                          stagedItems: stagingState.placedItems,
                          selectedItemId: stagingState.selectedItemId,
                          hasCollisionWarning: stagingState.hasCollisionWarning,
                          isOutOfBoundsWarning:
                              stagingState.isOutOfBoundsWarning,
                          onSelectItem: (id) => context
                              .read<FurnitureStagingCubit>()
                              .selectFurniture(id),
                          onUpdatePosition: (id, newPos) => context
                              .read<FurnitureStagingCubit>()
                              .updateFurnitureTransform(
                                id: id,
                                position: newPos,
                                floorPolygon: state.anchors,
                              ),
                          onUpdateRotation: (id, newRot) => context
                              .read<FurnitureStagingCubit>()
                              .updateFurnitureTransform(
                                id: id,
                                rotationY: newRot,
                                floorPolygon: state.anchors,
                              ),
                          onUpdateScale: (id, newScale) => context
                              .read<FurnitureStagingCubit>()
                              .updateFurnitureTransform(
                                id: id,
                                scale: newScale,
                                floorPolygon: state.anchors,
                              ),
                          onStageFurnitureTap: () =>
                              _openFurnitureCatalog(context, state.anchors),
                        );
                      },
                    )
                  else if (state.isEnclosureActive)
                    RoomEnclosureVisualizer(
                      enclosure: state.roomEnclosure,
                      selectedWall: state.selectedWall,
                      onSelectWall: (wall) {
                        context.read<ArSpatialBloc>().add(
                          SelectWallPlaneEvent(wall),
                        );
                      },
                    )
                  else if (state.isLidarActive)
                    PointCloudVisualizer(
                      pointCloud: state.latestPointCloud,
                      isStreaming: state.isLidarActive,
                    )
                  else ...[
                    SpatialViewportCanvas(
                      anchors: state.anchors,
                      wallLengthsFt: state.wallLengthsFt,
                      areaSqFt: state.areaSqFt,
                      isClosed: state.isClosed,
                      onTap: (point) {
                        context.read<ArSpatialBloc>().add(
                          PlaceCornerAnchorEvent(point),
                        );
                      },
                    ),

                    // Top Solar Azimuth Gauge HUD
                    Positioned(
                      top: 10,
                      left: 12,
                      right: 12,
                      child: SolarAzimuthGauge(
                        azimuthDegrees: state.compassAzimuth,
                        exposureRating: state.solarExposureRating,
                        ambientLux: state.ambientLux,
                        confidencePercent: state.trackingConfidence,
                      ),
                    ),

                    // Raycast Distance Badge (elevated above mode selector pill bar)
                    Positioned(
                      bottom: 54,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainer.withOpacity(0.9),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.straighten,
                              size: 14,
                              color: colors.secondary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Raycast: ${state.raycastDistanceMeters.toStringAsFixed(2)}m',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  // Viewport Mode Switcher Pill (horizontally scrollable for zero overflow)
                  Positioned(
                    bottom: 8,
                    left: 8,
                    right: 8,
                    child: Align(
                      alignment: Alignment.bottomRight,
                      child: _buildViewportModeSelector(context, colors, state),
                    ),
                  ),
                ],
              ),
            ),

            // Metrics & Estimator Bottom Panel
            Expanded(
              flex: 4,
              child: Container(
                color: colors.surface,
                child: _isSunlightActive
                    ? _buildSunlightBottomPanel(context, colors, state)
                    : (_isStagingActive
                          ? _buildStagingBottomPanel(context, colors)
                          : _buildMeasurementBottomPanel(
                              context,
                              colors,
                              state,
                            )),
              ),
            ),
          ],
        ),

        // FAB Controls Bar
        Positioned(
          right: 16,
          bottom: 16,
          child: _isSunlightActive
              ? _buildSunlightFabBar(context, colors)
              : (_isStagingActive
                    ? _buildStagingFabBar(context, colors, state)
                    : _buildMeasurementFabBar(context, colors, state)),
        ),
      ],
    );
  }

  Widget _buildMeasurementBottomPanel(
    BuildContext context,
    ColorScheme colors,
    ArSpatialState state,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Area & Perimeter Tiles
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  context,
                  colors,
                  title: 'Total Floor Area',
                  primaryValue: '${state.areaSqFt.toStringAsFixed(1)} sq.ft',
                  secondaryValue:
                      '${state.areaSqMeters.toStringAsFixed(1)} sq.m',
                  icon: Icons.aspect_ratio_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMetricTile(
                  context,
                  colors,
                  title: 'Perimeter Boundary',
                  primaryValue: '${state.perimeterFt.toStringAsFixed(1)} ft',
                  secondaryValue:
                      '${state.perimeterMeters.toStringAsFixed(1)} m',
                  icon: Icons.timeline_outlined,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Material Cost Estimates
          Row(
            children: [
              Expanded(
                child: _buildMetricTile(
                  context,
                  colors,
                  title: 'Est. Wall Coating / Paint',
                  primaryValue:
                      '\$${state.paintCostEstimate.toStringAsFixed(0)}',
                  secondaryValue: 'Based on 10ft Wall Height',
                  icon: Icons.format_paint_outlined,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMetricTile(
                  context,
                  colors,
                  title: 'Est. Premium Flooring',
                  primaryValue:
                      '\$${state.flooringCostEstimate.toStringAsFixed(0)}',
                  secondaryValue: '\$12.00 / sq.ft Oak/Stone',
                  icon: Icons.layers_outlined,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStagingBottomPanel(BuildContext context, ColorScheme colors) {
    return BlocBuilder<FurnitureStagingCubit, FurnitureStagingState>(
      builder: (context, stagingState) {
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildMetricTile(
                      context,
                      colors,
                      title: 'Staged Items',
                      primaryValue: '${stagingState.placedItems.length} Pieces',
                      secondaryValue: 'Oriented Bounding Boxes',
                      icon: Icons.chair_outlined,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetricTile(
                      context,
                      colors,
                      title: 'Staging Valuation',
                      primaryValue:
                          '\$${stagingState.totalStagingValueUsd.toStringAsFixed(0)}',
                      secondaryValue: 'Curated Designer Budget',
                      icon: Icons.monetization_on_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (stagingState.selectedItem != null) ...[
                _buildMetricTile(
                  context,
                  colors,
                  title: 'Selected: ${stagingState.selectedItem!.name}',
                  primaryValue:
                      '\$${stagingState.selectedItem!.priceUsd.toStringAsFixed(0)} USD',
                  secondaryValue:
                      '${stagingState.selectedItem!.category} | ${stagingState.selectedItem!.widthMeters.toStringAsFixed(2)}m W x ${stagingState.selectedItem!.depthMeters.toStringAsFixed(2)}m D x ${stagingState.selectedItem!.heightMeters.toStringAsFixed(2)}m H',
                  icon: Icons.check_circle_outline,
                ),
              ] else ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Text(
                    'Tap any placed furniture piece to adjust its rotation and scale, or tap + Stage Furniture to place luxury assets.',
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildMeasurementFabBar(
    BuildContext context,
    ColorScheme colors,
    ArSpatialState state,
  ) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state.anchors.isNotEmpty) ...[
          FloatingActionButton.small(
            heroTag: AppConstants.fabArReset,
            backgroundColor: colors.surfaceContainer,
            foregroundColor: colors.error,
            onPressed: () {
              context.read<ArSpatialBloc>().add(
                const ResetSpatialAnchorsEvent(),
              );
            },
            child: const Icon(Icons.refresh, size: 20),
          ),
          const SizedBox(width: 10),
        ],
        if (state.anchors.length >= 3) ...[
          FloatingActionButton.small(
            heroTag: AppConstants.fabArExport3dArchive,
            backgroundColor: colors.tertiaryContainer,
            foregroundColor: colors.onTertiaryContainer,
            tooltip: 'Export 3D (.GLB / .USDZ)',
            onPressed: () => _openArchiveShareSheet(context, state),
            child: const Icon(Icons.archive_outlined, size: 20),
          ),
          const SizedBox(width: 10),
          FloatingActionButton.small(
            heroTag: AppConstants.fabArSaveScan,
            backgroundColor: colors.secondary,
            foregroundColor: colors.onSecondary,
            onPressed: () => _showSaveScanModal(context, state),
            child: const Icon(Icons.bookmark_add_outlined, size: 20),
          ),
          const SizedBox(width: 10),
        ],
        FloatingActionButton.extended(
          heroTag: AppConstants.fabArMeasurePoint,
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          onPressed: () {
            final size = MediaQuery.of(context).size;
            final centerPoint = Offset(size.width / 2, (size.height * 0.6) / 2);
            context.read<ArSpatialBloc>().add(
              PlaceCornerAnchorEvent(centerPoint),
            );
          },
          icon: const Icon(Icons.add_location_alt_outlined, size: 20),
          label: Text(
            state.anchors.length >= 2 ? 'Close Polygon' : '+ Drop Anchor',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildStagingFabBar(
    BuildContext context,
    ColorScheme colors,
    ArSpatialState state,
  ) {
    return BlocBuilder<FurnitureStagingCubit, FurnitureStagingState>(
      builder: (context, stagingState) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (stagingState.selectedItemId != null) ...[
              FloatingActionButton.small(
                heroTag: 'fab_ar_remove_selected_furniture',
                backgroundColor: colors.surfaceContainer,
                foregroundColor: colors.error,
                onPressed: () {
                  context.read<FurnitureStagingCubit>().removeFurniture(
                    stagingState.selectedItemId!,
                  );
                },
                child: const Icon(Icons.delete_outline, size: 20),
              ),
              const SizedBox(width: 10),
            ],
            if (stagingState.placedItems.isNotEmpty) ...[
              FloatingActionButton.small(
                heroTag: AppConstants.fabArClearStaging,
                backgroundColor: colors.surfaceContainer,
                foregroundColor: colors.error,
                onPressed: () {
                  context.read<FurnitureStagingCubit>().clearAllFurniture(
                    _selectedPropertyId,
                  );
                },
                child: const Icon(Icons.delete_sweep_outlined, size: 20),
              ),
              const SizedBox(width: 10),
            ],
            FloatingActionButton.small(
              heroTag: AppConstants.fabArExport3dArchive,
              backgroundColor: colors.tertiaryContainer,
              foregroundColor: colors.onTertiaryContainer,
              tooltip: 'Export 3D (.GLB / .USDZ)',
              onPressed: () => _openArchiveShareSheet(context, state),
              child: const Icon(Icons.archive_outlined, size: 20),
            ),
            const SizedBox(width: 10),
            FloatingActionButton.extended(
              heroTag: AppConstants.fabArStageFurniture,
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              onPressed: () => _openFurnitureCatalog(context, state.anchors),
              icon: const Icon(Icons.chair_outlined, size: 20),
              label: const Text(
                '+ Stage Furniture',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildLandscapeLayout(
    BuildContext context,
    ColorScheme colors,
    ArSpatialState state,
  ) {
    return Row(
      children: [
        // Left Pane: Viewport Canvas
        Expanded(
          flex: 6,
          child: Stack(
            children: [
              if (_isSunlightActive)
                _buildSunlightViewport(context, state)
              else if (_isStagingActive)
                BlocBuilder<FurnitureStagingCubit, FurnitureStagingState>(
                  builder: (context, stagingState) {
                    return FurnitureStagingCanvas(
                      floorAnchors: state.anchors,
                      stagedItems: stagingState.placedItems,
                      selectedItemId: stagingState.selectedItemId,
                      hasCollisionWarning: stagingState.hasCollisionWarning,
                      isOutOfBoundsWarning: stagingState.isOutOfBoundsWarning,
                      onSelectItem: (id) => context
                          .read<FurnitureStagingCubit>()
                          .selectFurniture(id),
                      onUpdatePosition: (id, newPos) => context
                          .read<FurnitureStagingCubit>()
                          .updateFurnitureTransform(
                            id: id,
                            position: newPos,
                            floorPolygon: state.anchors,
                          ),
                      onUpdateRotation: (id, newRot) => context
                          .read<FurnitureStagingCubit>()
                          .updateFurnitureTransform(
                            id: id,
                            rotationY: newRot,
                            floorPolygon: state.anchors,
                          ),
                      onUpdateScale: (id, newScale) => context
                          .read<FurnitureStagingCubit>()
                          .updateFurnitureTransform(
                            id: id,
                            scale: newScale,
                            floorPolygon: state.anchors,
                          ),
                      onStageFurnitureTap: () =>
                          _openFurnitureCatalog(context, state.anchors),
                    );
                  },
                )
              else if (state.isEnclosureActive)
                RoomEnclosureVisualizer(
                  enclosure: state.roomEnclosure,
                  selectedWall: state.selectedWall,
                  onSelectWall: (wall) {
                    context.read<ArSpatialBloc>().add(
                      SelectWallPlaneEvent(wall),
                    );
                  },
                )
              else if (state.isLidarActive)
                PointCloudVisualizer(
                  pointCloud: state.latestPointCloud,
                  isStreaming: state.isLidarActive,
                )
              else ...[
                SpatialViewportCanvas(
                  anchors: state.anchors,
                  wallLengthsFt: state.wallLengthsFt,
                  areaSqFt: state.areaSqFt,
                  isClosed: state.isClosed,
                  onTap: (point) {
                    context.read<ArSpatialBloc>().add(
                      PlaceCornerAnchorEvent(point),
                    );
                  },
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  right: 8,
                  child: SolarAzimuthGauge(
                    azimuthDegrees: state.compassAzimuth,
                    exposureRating: state.solarExposureRating,
                    ambientLux: state.ambientLux,
                    confidencePercent: state.trackingConfidence,
                  ),
                ),
              ],
              Positioned(
                bottom: 8,
                left: 8,
                right: 8,
                child: Align(
                  alignment: Alignment.bottomRight,
                  child: _buildViewportModeSelector(
                    context,
                    colors,
                    state,
                    isLandscape: true,
                  ),
                ),
              ),
            ],
          ),
        ),

        const VerticalDivider(width: 1),

        // Right Pane: Metrics & Actions
        Expanded(
          flex: 5,
          child: _isSunlightActive
              ? _buildLandscapeSunlightPane(context, colors, state)
              : (_isStagingActive
                    ? _buildLandscapeStagingPane(context, colors, state)
                    : _buildLandscapeMeasurementPane(context, colors, state)),
        ),
      ],
    );
  }

  Widget _buildLandscapeMeasurementPane(
    BuildContext context,
    ColorScheme colors,
    ArSpatialState state,
  ) {
    return SingleChildScrollView(
      physics: const ClampingScrollPhysics(),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildMetricTile(
            context,
            colors,
            title: 'Total Floor Area',
            primaryValue: '${state.areaSqFt.toStringAsFixed(1)} sq.ft',
            secondaryValue: '${state.areaSqMeters.toStringAsFixed(1)} sq.m',
            icon: Icons.aspect_ratio_outlined,
          ),
          const SizedBox(height: 8),
          _buildMetricTile(
            context,
            colors,
            title: 'Perimeter Boundary',
            primaryValue: '${state.perimeterFt.toStringAsFixed(1)} ft',
            secondaryValue: '${state.perimeterMeters.toStringAsFixed(1)} m',
            icon: Icons.timeline_outlined,
          ),
          const SizedBox(height: 8),
          _buildMetricTile(
            context,
            colors,
            title: 'Est. Material Costs',
            primaryValue:
                '\$${(state.paintCostEstimate + state.flooringCostEstimate).toStringAsFixed(0)}',
            secondaryValue:
                'Paint: \$${state.paintCostEstimate.toStringAsFixed(0)} | Floor: \$${state.flooringCostEstimate.toStringAsFixed(0)}',
            icon: Icons.monetization_on_outlined,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    context.read<ArSpatialBloc>().add(
                      const ResetSpatialAnchorsEvent(),
                    );
                  },
                  child: const Text('Reset'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  onPressed: state.anchors.length >= 3
                      ? () => _showSaveScanModal(context, state)
                      : null,
                  child: const Text('Save Scan'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: state.anchors.length >= 3
                ? () => _openArchiveShareSheet(context, state)
                : null,
            icon: const Icon(Icons.archive_outlined, size: 16),
            label: const Text('Export 3D (.GLB / .USDZ)'),
          ),
        ],
      ),
    );
  }

  Widget _buildLandscapeStagingPane(
    BuildContext context,
    ColorScheme colors,
    ArSpatialState state,
  ) {
    return BlocBuilder<FurnitureStagingCubit, FurnitureStagingState>(
      builder: (context, stagingState) {
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildMetricTile(
                context,
                colors,
                title: 'Staged Items Count',
                primaryValue: '${stagingState.placedItems.length} Pieces',
                secondaryValue: 'Oriented Bounding Boxes',
                icon: Icons.chair_outlined,
              ),
              const SizedBox(height: 8),
              _buildMetricTile(
                context,
                colors,
                title: 'Staging Valuation',
                primaryValue:
                    '\$${stagingState.totalStagingValueUsd.toStringAsFixed(0)} USD',
                secondaryValue: 'Total Designer Investment',
                icon: Icons.monetization_on_outlined,
              ),
              const SizedBox(height: 12),
              if (stagingState.selectedItem != null) ...[
                _buildMetricTile(
                  context,
                  colors,
                  title: 'Active: ${stagingState.selectedItem!.name}',
                  primaryValue:
                      '\$${stagingState.selectedItem!.priceUsd.toStringAsFixed(0)}',
                  secondaryValue:
                      '${stagingState.selectedItem!.widthMeters.toStringAsFixed(2)}m x ${stagingState.selectedItem!.depthMeters.toStringAsFixed(2)}m',
                  icon: Icons.check_circle_outline,
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    context.read<FurnitureStagingCubit>().removeFurniture(
                      stagingState.selectedItemId!,
                    );
                  },
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('Remove Selected'),
                ),
                const SizedBox(height: 8),
              ],
              ElevatedButton.icon(
                onPressed: () => _openFurnitureCatalog(context, state.anchors),
                icon: const Icon(Icons.chair_outlined, size: 16),
                label: const Text('Stage Furniture'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => _openArchiveShareSheet(context, state),
                icon: const Icon(Icons.archive_outlined, size: 16),
                label: const Text('Export 3D (.GLB / .USDZ)'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMetricTile(
    BuildContext context,
    ColorScheme colors, {
    required String title,
    required String primaryValue,
    required String secondaryValue,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: colors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            primaryValue,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          Text(
            secondaryValue,
            style: TextStyle(fontSize: 10, color: colors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _buildViewportModeSelector(
    BuildContext context,
    ColorScheme colors,
    ArSpatialState state, {
    bool isLandscape = false,
  }) {
    final isEnclosure =
        state.isEnclosureActive && !_isStagingActive && !_isSunlightActive;
    final isLidar =
        state.isLidarActive &&
        !isEnclosure &&
        !_isStagingActive &&
        !_isSunlightActive;
    final isPlanar =
        !state.isLidarActive &&
        !isEnclosure &&
        !_isStagingActive &&
        !_isSunlightActive;

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainer.withOpacity(0.92),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const ClampingScrollPhysics(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildModeButton(
              context,
              colors,
              label: '2D Planar',
              icon: Icons.grid_view_outlined,
              isSelected: isPlanar,
              onTap: () {
                setState(() {
                  _isStagingActive = false;
                  _isSunlightActive = false;
                });
                context.read<ArSpatialBloc>().add(
                  const ToggleLidarPointCloudEvent(false),
                );
                context.read<ArSpatialBloc>().add(
                  const ToggleRoomEnclosureEvent(false),
                );
              },
            ),
            const SizedBox(width: 4),
            _buildModeButton(
              context,
              colors,
              label: '3D LiDAR',
              icon: Icons.blur_on_outlined,
              isSelected: isLidar,
              onTap: () {
                setState(() {
                  _isStagingActive = false;
                  _isSunlightActive = false;
                });
                context.read<ArSpatialBloc>().add(
                  const ToggleRoomEnclosureEvent(false),
                );
                context.read<ArSpatialBloc>().add(
                  const ToggleLidarPointCloudEvent(true),
                );
              },
            ),
            const SizedBox(width: 4),
            _buildModeButton(
              context,
              colors,
              label: '3D Enclosure',
              icon: Icons.architecture_outlined,
              isSelected: isEnclosure,
              onTap: () {
                setState(() {
                  _isStagingActive = false;
                  _isSunlightActive = false;
                });
                context.read<ArSpatialBloc>().add(
                  const ToggleLidarPointCloudEvent(false),
                );
                context.read<ArSpatialBloc>().add(
                  const ToggleRoomEnclosureEvent(true),
                );
              },
            ),
            const SizedBox(width: 4),
            _buildModeButton(
              context,
              colors,
              label: '3D Staging',
              icon: Icons.chair_outlined,
              isSelected: _isStagingActive && !_isSunlightActive,
              onTap: () {
                setState(() {
                  _isStagingActive = true;
                  _isSunlightActive = false;
                });
                context.read<ArSpatialBloc>().add(
                  const ToggleLidarPointCloudEvent(false),
                );
                context.read<ArSpatialBloc>().add(
                  const ToggleRoomEnclosureEvent(false),
                );
              },
            ),
            const SizedBox(width: 4),
            _buildModeButton(
              context,
              colors,
              label: 'Sunlight',
              icon: Icons.wb_sunny_outlined,
              isSelected: _isSunlightActive,
              onTap: () {
                setState(() {
                  _isStagingActive = false;
                  _isSunlightActive = true;
                });
                context.read<ArSpatialBloc>().add(
                  const ToggleLidarPointCloudEvent(false),
                );
                context.read<ArSpatialBloc>().add(
                  const ToggleRoomEnclosureEvent(false),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSunlightViewport(BuildContext context, ArSpatialState state) {
    return BlocBuilder<SunlightSimulatorCubit, SunlightSimulatorState>(
      builder: (context, sunState) {
        final stagingItems = context
            .watch<FurnitureStagingCubit>()
            .state
            .placedItems;
        return SunlightRayTraceViewport(
          roomPolygon: state.anchors,
          enclosure: state.roomEnclosure,
          stagedFurniture: stagingItems,
          latitudeDeg: sunState.latitudeDeg,
          longitudeDeg: sunState.longitudeDeg,
          season: sunState.season,
          hourOfDay: sunState.hourOfDay,
          buildingRotationDeg: sunState.buildingRotationDeg,
          isPlaying: sunState.isPlaying,
          onHourChanged: (h) =>
              context.read<SunlightSimulatorCubit>().setHourOfDay(h),
          onTogglePlay: () => context.read<SunlightSimulatorCubit>().setPlaying(
            !sunState.isPlaying,
          ),
          onSeasonChanged: (s) =>
              context.read<SunlightSimulatorCubit>().setSeason(s),
          onRotationChanged: (deg) =>
              context.read<SunlightSimulatorCubit>().setBuildingRotation(deg),
        );
      },
    );
  }

  Widget _buildSunlightFabBar(BuildContext context, ColorScheme colors) {
    return BlocBuilder<SunlightSimulatorCubit, SunlightSimulatorState>(
      builder: (context, sunState) {
        return FloatingActionButton.extended(
          heroTag: AppConstants.fabArToggleSunlightPlay,
          backgroundColor: colors.primary,
          foregroundColor: colors.onPrimary,
          onPressed: () {
            context.read<SunlightSimulatorCubit>().setPlaying(
              !sunState.isPlaying,
            );
          },
          icon: Icon(
            sunState.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            size: 20,
          ),
          label: Text(
            sunState.isPlaying ? 'Pause Sun Path' : 'Animate 60 FPS Sun',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
      },
    );
  }

  Widget _buildSunlightBottomPanel(
    BuildContext context,
    ColorScheme colors,
    ArSpatialState state,
  ) {
    return BlocBuilder<SunlightSimulatorCubit, SunlightSimulatorState>(
      builder: (context, sunState) {
        final pos = sunState.solarPosition;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
          child: _buildSunlightAnalyticsBody(context, colors, sunState, pos),
        );
      },
    );
  }

  Widget _buildLandscapeSunlightPane(
    BuildContext context,
    ColorScheme colors,
    ArSpatialState state,
  ) {
    return BlocBuilder<SunlightSimulatorCubit, SunlightSimulatorState>(
      builder: (context, sunState) {
        final pos = sunState.solarPosition;
        return SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildSunlightAnalyticsBody(context, colors, sunState, pos),
              const SizedBox(height: 10),
              ElevatedButton.icon(
                onPressed: () {
                  context.read<SunlightSimulatorCubit>().setPlaying(
                    !sunState.isPlaying,
                  );
                },
                icon: Icon(
                  sunState.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 16,
                ),
                label: Text(
                  sunState.isPlaying ? 'Pause Sun Path' : 'Animate 60 FPS Sun',
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSunlightAnalyticsBody(
    BuildContext context,
    ColorScheme colors,
    SunlightSimulatorState sunState,
    SolarPosition pos,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildMetricTile(
                context,
                colors,
                title: 'Solar Altitude & Azimuth',
                primaryValue: '${pos.elevationDeg.toStringAsFixed(1)}° Elev',
                secondaryValue:
                    'Azimuth ${pos.azimuthDeg.toStringAsFixed(1)}° True North',
                icon: Icons.wb_sunny_outlined,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildMetricTile(
                context,
                colors,
                title: 'Direct Solar Irradiance',
                primaryValue:
                    '${pos.directNormalIrradianceWm2.toStringAsFixed(0)} W/m2',
                secondaryValue:
                    'Outdoor ${(pos.estimatedOutdoorLux / 1000).toStringAsFixed(1)}k Lux',
                icon: Icons.flare_outlined,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: colors.surfaceContainer,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Astronomical Season (${sunState.season.fullLabel})',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: SolarSeason.values.map((s) {
                    final sel = sunState.season == s;
                    return Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(
                          s.shortLabel,
                          style: const TextStyle(fontSize: 10),
                        ),
                        selected: sel,
                        selectedColor: colors.primaryContainer,
                        onSelected: (v) {
                          if (v) {
                            context.read<SunlightSimulatorCubit>().setSeason(s);
                          }
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(Icons.explore_outlined, size: 15, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Plot Orientation: ${sunState.buildingRotationDeg.toStringAsFixed(0)}°',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  Expanded(
                    child: Slider(
                      value: sunState.buildingRotationDeg,
                      min: 0.0,
                      max: 355.0,
                      onChanged: (deg) => context
                          .read<SunlightSimulatorCubit>()
                          .setBuildingRotation(deg),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildModeButton(
    BuildContext context,
    ColorScheme colors, {
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? colors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? colors.onPrimary : colors.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: isSelected ? colors.onPrimary : colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

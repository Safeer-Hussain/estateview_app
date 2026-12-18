import 'dart:math';

import '../../data/models/sunlight_simulation_model.dart';

/// Pure-Dart astronomical solar position calculator implementing the NOAA / Meeus
/// solar ephemeris equations and Meinel clear-sky irradiance attenuation model.
class SolarEphemerisService {
  static const double _deg2Rad = pi / 180.0;
  static const double _rad2Deg = 180.0 / pi;

  /// Computes solar elevation, true-North azimuth, declination, Equation of Time,
  /// sunrise/sunset hours, and clear-sky direct irradiance.
  SolarPosition calculateSolarPosition({
    required double latitudeDeg,
    required double longitudeDeg,
    required int dayOfYear,
    required double hourOfDay,
    double? timezoneOffsetHours,
  }) {
    final clampedLat = latitudeDeg.clamp(-89.9, 89.9);
    final clampedDay = dayOfYear.clamp(1, 365);
    final tzOffset =
        timezoneOffsetHours ?? (longitudeDeg / 15.0).roundToDouble();

    // 1. Fractional year (gamma) in radians
    final gamma =
        (2.0 * pi / 365.0) * (clampedDay - 1 + ((hourOfDay - 12.0) / 24.0));

    // 2. Equation of Time (minutes) and Solar Declination (radians)
    final eqTime = _computeEquationOfTime(gamma);
    final declRad = _computeDeclinationRad(gamma);
    final declDeg = declRad * _rad2Deg;

    // 3. True Solar Time (minutes) & Hour Angle (degrees)
    final timeOffset = eqTime + (4.0 * longitudeDeg) - (60.0 * tzOffset);
    var trueSolarTime = (hourOfDay * 60.0) + timeOffset;
    trueSolarTime = ((trueSolarTime % 1440.0) + 1440.0) % 1440.0;

    var hourAngleDeg = (trueSolarTime / 4.0) - 180.0;
    if (hourAngleDeg < -180.0) {
      hourAngleDeg += 360.0;
    }
    final hourAngleRad = hourAngleDeg * _deg2Rad;
    final latRad = clampedLat * _deg2Rad;

    // 4. Solar Zenith & Elevation Angles
    final cosZenith =
        (sin(latRad) * sin(declRad) +
                cos(latRad) * cos(declRad) * cos(hourAngleRad))
            .clamp(-1.0, 1.0);
    final zenithRad = acos(cosZenith);
    final zenithDeg = zenithRad * _rad2Deg;
    final rawElevationDeg = 90.0 - zenithDeg;

    // Apply atmospheric refraction correction for visible sun near horizon
    final refractionDeg = _computeRefractionCorrectionDeg(rawElevationDeg);
    final elevationDeg = (rawElevationDeg + refractionDeg).clamp(-90.0, 90.0);

    // 5. Solar Azimuth Angle (degrees clockwise from True North, 0..360)
    final azimuthDeg = _computeAzimuthDeg(
      latRad: latRad,
      declRad: declRad,
      zenithRad: zenithRad,
      hourAngleDeg: hourAngleDeg,
    );

    // 6. Sunrise & Sunset hours for this day and location
    final (sunriseHour, sunsetHour) = calculateSunriseSunset(
      latitudeDeg: clampedLat,
      longitudeDeg: longitudeDeg,
      dayOfYear: clampedDay,
      timezoneOffsetHours: tzOffset,
    );

    // 7. Clear-sky Direct Normal Irradiance (W/m^2) and outdoor illuminance (Lux)
    final dni = _computeDirectIrradianceWm2(elevationDeg);
    final lux = elevationDeg > 0.0
        ? (dni * 108.0 * max(0.08, sin(elevationDeg * _deg2Rad))).clamp(
            0.0,
            115000.0,
          )
        : 0.0;

    final label = _classifyExposure(
      elevationDeg: elevationDeg,
      azimuthDeg: azimuthDeg,
    );

    return SolarPosition(
      latitudeDeg: clampedLat,
      longitudeDeg: longitudeDeg,
      dayOfYear: clampedDay,
      hourOfDay: hourOfDay,
      azimuthDeg: azimuthDeg,
      elevationDeg: elevationDeg,
      zenithDeg: 90.0 - elevationDeg,
      declinationDeg: declDeg,
      equationOfTimeMinutes: eqTime,
      sunriseHour: sunriseHour,
      sunsetHour: sunsetHour,
      directNormalIrradianceWm2: dni,
      estimatedOutdoorLux: lux,
      exposureLabel: label,
    );
  }

  /// Computes local sunrise and sunset times in fractional clock hours `[0, 24]`.
  (double, double) calculateSunriseSunset({
    required double latitudeDeg,
    required double longitudeDeg,
    required int dayOfYear,
    double? timezoneOffsetHours,
  }) {
    final clampedLat = latitudeDeg.clamp(-89.9, 89.9);
    final clampedDay = dayOfYear.clamp(1, 365);
    final tzOffset =
        timezoneOffsetHours ?? (longitudeDeg / 15.0).roundToDouble();

    final gammaNoon = (2.0 * pi / 365.0) * (clampedDay - 1);
    final eqTime = _computeEquationOfTime(gammaNoon);
    final declRad = _computeDeclinationRad(gammaNoon);
    final latRad = clampedLat * _deg2Rad;

    // Standard NOAA sunrise/sunset zenith = 90.833 degrees (solar disc radius + refraction)
    final cosHa =
        (cos(90.833 * _deg2Rad) / (cos(latRad) * cos(declRad))) -
        (tan(latRad) * tan(declRad));

    if (cosHa >= 1.0) {
      // Polar night
      return (12.0, 12.0);
    }
    if (cosHa <= -1.0) {
      // Midnight sun
      return (0.0, 24.0);
    }

    final haDeg = acos(cosHa) * _rad2Deg;
    final solarNoonMin =
        720.0 - (4.0 * longitudeDeg) - eqTime + (60.0 * tzOffset);
    final sunriseMin = solarNoonMin - (4.0 * haDeg);
    final sunsetMin = solarNoonMin + (4.0 * haDeg);

    return (
      (sunriseMin / 60.0).clamp(0.0, 23.9),
      (sunsetMin / 60.0).clamp(0.1, 24.0),
    );
  }

  double _computeEquationOfTime(double gamma) {
    return 229.18 *
        (0.000075 +
            0.001868 * cos(gamma) -
            0.032077 * sin(gamma) -
            0.014615 * cos(2.0 * gamma) -
            0.040849 * sin(2.0 * gamma));
  }

  double _computeDeclinationRad(double gamma) {
    return 0.006918 -
        0.399912 * cos(gamma) +
        0.070257 * sin(gamma) -
        0.006758 * cos(2.0 * gamma) +
        0.000907 * sin(2.0 * gamma) -
        0.002697 * cos(3.0 * gamma) +
        0.00148 * sin(3.0 * gamma);
  }

  double _computeAzimuthDeg({
    required double latRad,
    required double declRad,
    required double zenithRad,
    required double hourAngleDeg,
  }) {
    final denom = cos(latRad) * sin(zenithRad);
    if (denom.abs() < 1e-6) {
      return hourAngleDeg >= 0 ? 270.0 : 90.0;
    }

    final cosAz = ((sin(latRad) * cos(zenithRad)) - sin(declRad)) / denom;
    final azDelta = acos(cosAz.clamp(-1.0, 1.0)) * _rad2Deg;

    if (hourAngleDeg > 0.0) {
      return (azDelta + 180.0) % 360.0;
    }
    return (540.0 - azDelta) % 360.0;
  }

  double _computeRefractionCorrectionDeg(double elevDeg) {
    if (elevDeg > 85.0 || elevDeg < -1.0) return 0.0;
    if (elevDeg > 5.0) {
      final te = tan(elevDeg * _deg2Rad);
      return (58.1 / te - 0.07 / pow(te, 3) + 0.000086 / pow(te, 5)) / 3600.0;
    }
    if (elevDeg > -0.575) {
      return (1735.0 +
              elevDeg *
                  (-518.2 +
                      elevDeg *
                          (103.4 + elevDeg * (-12.79 + elevDeg * 0.711)))) /
          3600.0;
    }
    return (-20.774 / tan(elevDeg * _deg2Rad)) / 3600.0;
  }

  double _computeDirectIrradianceWm2(double elevationDeg) {
    if (elevationDeg <= 0.0) return 0.0;
    final zenithRad = (90.0 - elevationDeg) * _deg2Rad;
    final cosZ = cos(zenithRad).clamp(0.01, 1.0);
    // Kasten & Young (1989) optical Air Mass formula
    final airMass =
        1.0 / (cosZ + 0.50572 * pow(96.07995 - (90.0 - elevationDeg), -1.6364));
    // Meinel clear-sky model: 1353 * 0.7^(AM^0.678)
    return 1353.0 * pow(0.7, pow(airMass, 0.678));
  }

  String _classifyExposure({
    required double elevationDeg,
    required double azimuthDeg,
  }) {
    if (elevationDeg <= 0.0) return 'NIGHT_TWILIGHT';
    if (elevationDeg < 15.0) {
      return azimuthDeg < 180.0 ? 'DAWN_GOLDEN_HOUR' : 'DUSK_GOLDEN_HOUR';
    }
    if (elevationDeg >= 55.0) return 'PEAK_ZENITH_SOLAR';
    if (azimuthDeg >= 135.0 && azimuthDeg <= 225.0) {
      return 'OPTIMAL_SOUTH_INGRESS';
    }
    return azimuthDeg < 180.0 ? 'EAST_MORNING_INGRESS' : 'WEST_AFTERNOON_GLARE';
  }
}

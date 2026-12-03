import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class LocationUnavailable implements Exception {
  const LocationUnavailable(this.message);
  final String message;
}

Future<Position> locateDeliveryDevice({required bool askPermission}) async {
  try {
    if (!kIsWeb) {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationUnavailable(
          'Ative a localização do dispositivo para continuar.',
        );
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && askPermission) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        throw const LocationUnavailable(
          'Permita a localização nas configurações do dispositivo.',
        );
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        throw const LocationUnavailable(
          'A permissão de localização foi negada.',
        );
      }
    }
    return await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 16),
      ),
    );
  } on PermissionDeniedException {
    throw const LocationUnavailable(
      'Permita a localização neste dispositivo ou navegador.',
    );
  } on LocationServiceDisabledException {
    throw const LocationUnavailable(
      'Ative a localização do dispositivo para continuar.',
    );
  } on TimeoutException {
    throw const LocationUnavailable(
      'A localização demorou para chegar. Tente novamente com sinal melhor.',
    );
  } on UnsupportedError {
    throw const LocationUnavailable(
      'A localização precisa de um navegador compatível e uma página HTTPS.',
    );
  } on PositionUpdateException {
    throw const LocationUnavailable(
      'O dispositivo não conseguiu obter a posição.',
    );
  }
}

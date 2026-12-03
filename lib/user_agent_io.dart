import 'dart:io';

String get pawRescueUserAgent {
  final value = 'Paw Rescue/1.0 (${Platform.operatingSystem}; ${Platform.operatingSystemVersion})';
  return value.length <= 300 ? value : value.substring(0, 300);
}

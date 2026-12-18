import 'package:dabaitu_clash/state.dart';

String daBaiTuVersionLabel() {
  final info = globalState.packageInfo;
  var seq = const String.fromEnvironment('APP_BUILD_SEQ').trim();
  var rev = const String.fromEnvironment('APP_BUILD_REV').trim();
  var time = const String.fromEnvironment('APP_BUILD_TIME').trim();
  final buildNumber = info.buildNumber.trim();
  final numericBuild = RegExp(r'^\d{10}$').hasMatch(buildNumber);
  if (seq.isEmpty) {
    if (numericBuild) {
      final tail = int.parse(buildNumber.substring(8));
      seq = '${tail > 0 ? tail : 1}';
    } else {
      seq = '1';
    }
  }
  if (rev.isEmpty) rev = '1';
  if (time.isEmpty && numericBuild) time = '${buildNumber}00';
  final base = 'v${info.version}.$seq-r$rev';
  return time.isEmpty ? base : '$base-$time';
}

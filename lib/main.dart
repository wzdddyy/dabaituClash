import 'dart:async';
import 'dart:io';

import 'package:dabaitu_clash/enum/enum.dart';
import 'package:dabaitu_clash/pages/error.dart';
import 'package:dabaitu_clash/providers/app.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rust_api/rust_api.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'application.dart';
import 'bootstrap.dart';
import 'plugins/app.dart';
import 'providers/app_data.dart';
import 'common/common.dart';
import 'common/local_vault.dart';
import 'common/preferences_store.dart';
import 'common/window.dart';
import 'providers/http.dart';
import 'dabaitu/device.dart';
import 'state.dart';

void main() {
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      if (Platform.isWindows || Platform.isLinux) {
        SharedPreferencesStorePlatform.instance = AtomicFilePreferencesStore(
          appPath.sharedPreferencesPath,
        );
      }
      await localVault.ensureInitialized();
      FlutterError.onError = (details) {
        Future.microtask(() {
          commonPrint.log(
            'exception: ${details.exception} stack: ${details.stack}',
            logLevel: LogLevel.warning,
          );
        });
      };
      try {
        await RustLib.init();
        final version = await system.init(() => app!.getDeviceInfo());
        final container = await bootstrap.init(version);
        await initDaBaiTuDevice();
        await DaBaiTuHttpOverrides.trustCoreRoots();
        HttpOverrides.global = DaBaiTuHttpOverrides(container);
        request.attach(
          proxyFor: (uri) => DaBaiTuHttpOverrides.findProxyFor(container, uri),
          userAgent: () => globalState.ua,
          extraHeaders: daBaiTuDeviceHeaders,
        );
        runApp(buildAppRoot(container));
      } catch (e, s) {
        runApp(initFailureApp(e, s));
        unawaited(window?.showInitFailure(onExit: _exitAfterInitFailure));
      }
    },
    (error, stack) {
      FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    },
  );
}

@visibleForTesting
Widget buildAppRoot(ProviderContainer container) {
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    final view = dispatcher.implicitView ?? dispatcher.views.firstOrNull;
    if (view != null &&
        view.devicePixelRatio > 0 &&
        !view.physicalSize.isEmpty) {
      container.read(viewSizeProvider.notifier).value =
          view.physicalSize / view.devicePixelRatio;
    }
  }
  return UncontrolledProviderScope(
    container: container,
    child: const Application(),
  );
}

@visibleForTesting
Widget initFailureApp(Object error, StackTrace stack) {
  commonPrint.log('Startup failed: $error\n$stack', logLevel: LogLevel.error);
  return InitErrorApp(
    error: error,
    stack: stack,
    onClearData: clearAppData,
    onExit: _exitAfterInitFailure,
  );
}

Future<void> _exitAfterInitFailure() async {
  await system.exit();
  window?.forceExit();
}

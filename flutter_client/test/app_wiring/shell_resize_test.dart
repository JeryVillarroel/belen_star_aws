import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:belen_star/app.dart';
import 'package:belen_star/app_wiring/app_dependencies.dart';
import 'package:belen_star/core/branding/browser_metadata.dart';
import 'package:belen_star/core/storage/key_value_store.dart';
import 'package:belen_star/features/portal/data/location_provider.dart';

class _EmptyAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    return ResponseBody.fromString('[]', 200, headers: {
      Headers.contentTypeHeader: ['application/json'],
    });
  }

  @override
  void close({bool force = false}) {}
}

class _NoLocation implements LocationProvider {
  @override
  Future<GeoPoint?> current() async => null;
}

void main() {
  testWidgets('resizing the mounted app across breakpoints does not throw',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(500, 900);
    addTearDown(t.view.reset);
    final deps = AppDependencies.create(
      store: InMemoryKeyValueStore({'bs.locale': 'es'}),
      adapter: _EmptyAdapter(),
      browserMetadata: FakeBrowserMetadata(),
      locationProvider: _NoLocation(),
      logEnabled: false,
    );
    await t.pumpWidget(App(dependencies: deps));
    await t.pumpAndSettle();
    addTearDown(() async {
      await t.pumpWidget(const SizedBox.shrink());
    });

    const widths = <double>[500, 800, 1400, 800, 500, 1400, 500, 900, 1300];
    for (final w in widths) {
      t.view.physicalSize = Size(w, 900);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: 'width $w');
    }
  });
}

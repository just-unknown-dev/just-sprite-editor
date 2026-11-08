// The canvas: a trackpad pans and pinches it, it lets its GPU images
// go, and it draws the backdrop for what shows.

import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_sprite_editor/just_sprite_editor.dart';
import 'package:just_sprite_editor/src/studio/studio_canvas.dart';

Future<SpriteStudioState> _pump(
  WidgetTester tester, {
  String? root,
  Future<String?> Function()? pickFile,
}) async {
  tester.view
    ..physicalSize = const Size(1400, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey<SpriteStudioState>();
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SpriteStudio(key: key, root: root, pickFile: pickFile),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return key.currentState!;
}

/// Lets work off the test's clock — files, other isolates, images being
/// made — finish, and the frames it asks for, until [until] holds.
Future<void> _settle(WidgetTester tester, {bool Function()? until}) async {
  for (var i = 0; i < 100 && !(until?.call() ?? false); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

Offset _pixel(WidgetTester tester, SpriteStudioSession s, int x, int y) {
  final box = tester.getRect(find.byType(StudioCanvas));
  final z = s.zoom.value;
  final origin =
      box.topLeft +
      Offset(
        (box.width - s.document.width * z) / 2,
        (box.height - s.document.height * z) / 2,
      ) +
      s.pan.value;
  return origin + Offset((x + 0.5) * z, (y + 0.5) * z);
}

void main() {
  testWidgets('a trackpad pans and pinches the canvas', (tester) async {
    final s = (await _pump(tester)).session!;
    final centre = tester.getCenter(find.byType(StudioCanvas));
    final pan = s.pan.value, zoom = s.zoom.value;
    final pointer = TestPointer(1, PointerDeviceKind.trackpad);
    await tester.sendEventToBinding(pointer.panZoomStart(centre));
    await tester.sendEventToBinding(
      pointer.panZoomUpdate(centre, pan: const Offset(30, 10)),
    );
    expect(s.pan.value, pan + const Offset(30, 10));
    await tester.sendEventToBinding(
      pointer.panZoomUpdate(centre, pan: const Offset(30, 10), scale: 1.5),
    );
    expect(s.zoom.value, greaterThan(zoom));
    await tester.sendEventToBinding(pointer.panZoomEnd());
  });

  testWidgets('the canvas lets its GPU images go, and brings the onion skin '
      'back after playing', (tester) async {
    final studio = await _pump(tester);
    final s = studio.session!;
    final canvas = tester.state<StudioCanvasState>(find.byType(StudioCanvas));
    s
      ..addFrame()
      ..addFrame()
      ..goToFrame(1)
      ..onionSkin.value = const OnionSkin(enabled: true);
    await _settle(tester, until: () => canvas.onionFrameCount == 2);
    expect(canvas.onionFrameCount, 2);

    // Many strokes, each move a new picture: what is held stays the frame
    // and its two neighbours.
    for (var i = 0; i < 12; i++) {
      await tester.tapAt(_pixel(tester, s, i, i));
      await _settle(tester, until: () => !canvas.isRefreshing);
    }
    expect(canvas.liveImageCount, 3);

    s.play();
    await _settle(tester, until: () => canvas.onionFrameCount == 0);
    expect(canvas.onionFrameCount, 0, reason: 'none while playing');
    s.stop();
    await _settle(tester, until: () => canvas.onionFrameCount == 2);
    expect(canvas.onionFrameCount, 2, reason: 'back when it stops');

    await tester.pumpWidget(const SizedBox());
    expect(canvas.liveImageCount, 0, reason: 'all let go with the canvas');
  });

  testWidgets('a stroke makes again only the pixels it changes, and the '
      'picture is the whole frame', (tester) async {
    final studio = await _pump(tester);
    final s = studio.session!;
    final canvas = tester.state<StudioCanvasState>(find.byType(StudioCanvas));
    // Two layers, so a frame made whole is made from both.
    s
      ..addLayer()
      ..layerIndex.value = 0;
    await tester.tapAt(_pixel(tester, s, 0, 0));
    s.layerIndex.value = 1;
    await _settle(tester, until: () => !canvas.isRefreshing);
    final before = canvas.fullComposites;

    final gesture = await tester.startGesture(
      _pixel(tester, s, 2, 2),
      kind: PointerDeviceKind.mouse,
    );
    for (var x = 3; x < 20; x++) {
      await gesture.moveTo(_pixel(tester, s, x, 2 + x ~/ 4));
      await _settle(tester, until: () => !canvas.isRefreshing);
    }
    expect(
      canvas.fullComposites,
      before,
      reason: 'every move made only the pixels it changed',
    );
    // What is on the GPU is the frame, every layer of it.
    final shown = await tester.runAsync(
      () => canvas.frameImage!.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    final flat = s.document.flatten(s.frameIndex.value);
    for (final (x, y) in [(0, 0), (2, 2), (10, 4), (19, 6), (25, 25)]) {
      final o = (y * s.document.width + x) * 4;
      final argb = flat.get(x, y);
      expect(
        [for (var k = 0; k < 4; k++) shown!.getUint8(o + k)],
        [(argb >> 16) & 255, (argb >> 8) & 255, argb & 255, argb >>> 24],
        reason: '($x, $y)',
      );
    }
    await gesture.up();
    await _settle(tester, until: () => !canvas.isRefreshing);
    expect(
      canvas.fullComposites,
      before + 1,
      reason: 'the step, once let go, is a new structure: one whole frame',
    );
    await tester.pumpWidget(const SizedBox());
  });

  test('the checkerboard is drawn for the part of the sprite in view', () {
    final painter = BackdropPainter(
      origin: const Offset(-40000, -40000),
      zoom: 64,
      width: SpriteDocument.maxSize,
      height: SpriteDocument.maxSize,
    );
    final recorder = ui.PictureRecorder();
    painter.paint(Canvas(recorder), const Size(800, 600));
    recorder.endRecording().dispose();
    // 2048² pixels at 64× is 4 million squares; what shows is a few dozen.
    expect(painter.squaresPainted, greaterThan(0));
    expect(painter.squaresPainted, lessThan(200));
  });
}

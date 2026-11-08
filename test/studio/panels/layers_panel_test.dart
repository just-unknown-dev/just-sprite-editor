// The layers panel: an opacity drag is one undo step from where it began —
// the panel's own start, whatever another panel is doing.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_sprite_editor/just_sprite_editor.dart';
import 'package:just_sprite_editor/src/studio/panels/layers_panel.dart';

void main() {
  testWidgets('two panels dragging at once each undo to their own start', (
    tester,
  ) async {
    final a = SpriteStudioSession(SpriteDocument.blank(4, 4));
    final b = SpriteStudioSession(SpriteDocument.blank(4, 4));
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    b.structural('Fade', (d) => d.layers.first.opacity = 100);
    tester.view
      ..physicalSize = const Size(800, 600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              SizedBox(width: 240, child: LayersPanel(session: a)),
              SizedBox(width: 240, child: LayersPanel(session: b)),
            ],
          ),
        ),
      ),
    );
    Slider slider(int i) => tester.widget<Slider>(find.byType(Slider).at(i));

    slider(0).onChangeStart!(1);
    slider(1).onChangeStart!(100 / 255);
    slider(0).onChanged!(0.5);
    await tester.pump();
    slider(0).onChangeEnd!(0.5);
    await tester.pump();
    expect(a.layer.opacity, 128);

    a.undo();
    expect(a.layer.opacity, 255, reason: "where a's drag began, not b's");
    await tester.pumpWidget(const SizedBox());
  });
}

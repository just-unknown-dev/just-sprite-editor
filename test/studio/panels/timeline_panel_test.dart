// The timeline: a move of the frame cursor — what playback does every few
// dozen milliseconds — builds again only the cells that look different.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_sprite_editor/just_sprite_editor.dart';
import 'package:just_sprite_editor/src/studio/panels/timeline_panel.dart';

void main() {
  testWidgets('a step of the frame builds two columns of cells, not all', (
    tester,
  ) async {
    final doc = SpriteDocument.blank(8, 8);
    for (var i = 0; i < 3; i++) {
      doc.addLayer(name: 'L$i');
    }
    for (var i = 0; i < 11; i++) {
      doc.addFrame();
    }
    final s = SpriteStudioSession(doc);
    addTearDown(s.dispose);
    tester.view
      ..physicalSize = const Size(1200, 400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(height: 176, child: TimelinePanel(session: s)),
        ),
      ),
    );
    final layers = doc.layers.length, frames = doc.frames.length;
    expect(TimelinePanel.cellBuilds, greaterThanOrEqualTo(layers * frames));

    TimelinePanel.cellBuilds = 0;
    s.goToFrame(5);
    await tester.pump();
    expect(
      TimelinePanel.cellBuilds,
      2 * layers,
      reason: 'the column it left and the one it reached',
    );
    expect(find.text('Frame 6/$frames'), findsOneWidget);

    // A change to the sprite's shape still builds the whole grid.
    TimelinePanel.cellBuilds = 0;
    s.addFrame();
    await tester.pump();
    expect(TimelinePanel.cellBuilds, layers * (frames + 1));
    await tester.pumpWidget(const SizedBox());
  });
}

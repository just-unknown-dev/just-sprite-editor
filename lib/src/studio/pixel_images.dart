/// Pixels to and from what Flutter draws and decodes: the bridge between
/// the document core, which knows no images, and the screen.
library;

import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../document/document.dart';

/// Turns pixels into something the GPU can draw. The bytes are premultiplied
/// on the way, which is what the engine's raw RGBA upload expects.
Future<ui.Image> imageFromPixels(PixelBuffer buffer) {
  final bytes = Uint8List(buffer.pixels.length * 4);
  for (var i = 0, o = 0; i < buffer.pixels.length; i++, o += 4) {
    final c = buffer.pixels[i];
    final a = (c >> 24) & 0xFF;
    bytes[o] = (((c >> 16) & 0xFF) * a + 127) ~/ 255;
    bytes[o + 1] = (((c >> 8) & 0xFF) * a + 127) ~/ 255;
    bytes[o + 2] = ((c & 0xFF) * a + 127) ~/ 255;
    bytes[o + 3] = a;
  }
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    bytes,
    buffer.width,
    buffer.height,
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  return done.future;
}

/// Decodes an image file's bytes into straight-alpha pixels.
///
/// Throws [FormatException] for an image too big to open
/// ([SheetImporter.checkImportSize]) — found from its header, before any
/// of it is decoded.
Future<PixelBuffer> pixelsFromImageBytes(List<int> bytes) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(
    Uint8List.fromList(bytes),
  );
  ui.ImageDescriptor? descriptor;
  ui.Codec? codec;
  ui.Image? image;
  try {
    descriptor = await ui.ImageDescriptor.encoded(buffer);
    SheetImporter.checkImportSize(descriptor.width, descriptor.height);
    codec = await descriptor.instantiateCodec();
    image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (data == null) {
      throw const FormatException('The image could not be read.');
    }
    return PixelBuffer.fromRgbaBytes(
      image.width,
      image.height,
      data.buffer.asUint8List(),
    );
  } finally {
    image?.dispose();
    codec?.dispose();
    descriptor?.dispose();
    buffer.dispose();
  }
}

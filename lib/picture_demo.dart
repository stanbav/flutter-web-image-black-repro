// The mechanism, isolated to its smallest form — no list, no scrolling, no
// packages, two images on screen.
//
// A `ui.Picture` that draws an image stays valid after the `ui.Image` handle is
// disposed: Skia retains the SkImage the picture references. But on CanvasKit an
// image loaded through `ui_web.createImageCodecFromUrl` is a *lazy* texture over
// an `<img>` element, and the engine ties that element's lifetime to the Dart
// handles instead of to the SkImage — `ImageElementImageSource._doClose()` sets
// `imageElement.src = ''` as soon as the last `ui.Image` is disposed.
//
// So re-rasterising the still-valid picture uploads an empty texture and paints
// solid black. The panel on the right disposes its handle; the panel on the left
// is identical except that it does not. Any difference between them is the bug.

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';

@JS('fetch')
external JSPromise<JSObject> _fetch(String url);

class PictureDisposalDemo extends StatefulWidget {
  const PictureDisposalDemo({super.key, required this.url});

  final String url;

  @override
  State<PictureDisposalDemo> createState() => _PictureDisposalDemoState();
}

class _PictureDisposalDemoState extends State<PictureDisposalDemo> {
  ui.Picture? _retained;
  ui.Picture? _disposed;
  ui.Picture? _bytesDisposed;
  ui.Image? _keptAlive; // holds the control image's handle open
  String _status = 'loading…';

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  /// The `<img>`-element path — what `ImageRenderMethodForWeb.HtmlImage` uses.
  Future<ui.Image> _load() async {
    final codec = await ui_web.createImageCodecFromUrl(Uri.base.resolve(widget.url));
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  /// The byte-decode path — what `ImageRenderMethodForWeb.HttpGet` uses. Same
  /// image, same picture, same disposal; only the decode route differs.
  Future<ui.Image> _loadFromBytes() async {
    final response = await _fetch(widget.url).toDart;
    final buffer = await (response.callMethod<JSPromise<JSArrayBuffer>>('arrayBuffer'.toJS)).toDart;
    final bytes = Uint8List.view(buffer.toDart);
    final immutable = await ui.ImmutableBuffer.fromUint8List(bytes);
    final descriptor = await ui.ImageDescriptor.encoded(immutable);
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  /// Records a picture that draws [image], at a fixed size.
  ui.Picture _record(ui.Image image) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      const Rect.fromLTWH(0, 0, 320, 240),
      Paint(),
    );
    return recorder.endRecording();
  }

  Future<void> _prepare() async {
    // Control: record a picture and keep the handle alive.
    final control = await _load();
    final controlPicture = _record(control);

    // Subject: record an identical picture, then release every handle. The
    // picture remains valid; the engine closes the image source underneath it.
    final subject = await _load();
    final subjectPicture = _record(subject);
    subject.dispose();

    // Same disposal, but the image came from decoded bytes instead of an
    // `<img>` element. If this one survives, disposal is not the problem —
    // the `<img>`-backed source's lifetime is.
    final byteSubject = await _loadFromBytes();
    final bytePicture = _record(byteSubject);
    byteSubject.dispose();

    if (!mounted) return;
    setState(() {
      _keptAlive = control;
      _retained = controlPicture;
      _disposed = subjectPicture;
      _bytesDisposed = bytePicture;
      _status = 'each panel draws a ui.Picture; two of them disposed their ui.Image first';
    });
  }

  @override
  void dispose() {
    _keptAlive?.dispose();
    _retained?.dispose();
    _disposed?.dispose();
    _bytesDisposed?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'ui.Picture re-rasterised after ui.Image.dispose()  —  $_status',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        Row(
          children: [
            _Panel(label: '<img> path · handle KEPT (control)', picture: _retained),
            _Panel(label: '<img> path · handle DISPOSED', picture: _disposed),
            _Panel(label: 'bytes path · handle DISPOSED', picture: _bytesDisposed),
          ],
        ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.label, required this.picture});

  final String label;
  final ui.Picture? picture;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 6),
          Container(
            width: 260,
            height: 240,
            decoration: BoxDecoration(border: Border.all(color: const Color(0xFFBDBDBD))),
            // A continuously changing transform forces the layer to be
            // re-rasterised every frame, which is what makes the engine upload
            // the texture again from the (possibly cleared) element.
            child: picture == null
                ? const Center(child: CircularProgressIndicator())
                : _RepaintingPicture(picture: picture!),
          ),
        ],
      ),
    );
  }
}

/// Draws [picture] every frame, so the texture is re-uploaded continuously.
class _RepaintingPicture extends StatefulWidget {
  const _RepaintingPicture({required this.picture});

  final ui.Picture picture;

  @override
  State<_RepaintingPicture> createState() => _RepaintingPictureState();
}

class _RepaintingPictureState extends State<_RepaintingPicture>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 2),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _PicturePainter(picture: widget.picture, repaint: _controller),
      size: const Size(320, 240),
    );
  }
}

class _PicturePainter extends CustomPainter {
  _PicturePainter({required this.picture, required Listenable repaint}) : super(repaint: repaint);

  final ui.Picture picture;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(picture);
  }

  @override
  bool shouldRepaint(_PicturePainter oldDelegate) => true;
}

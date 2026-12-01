import 'dart:math' as math;
import 'dart:typed_data';
import 'face_tracker.dart';
// Browser frames are processed in memory, never saved or uploaded.
// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:async';
import 'dart:html' as html;
import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';

class CameraFeed extends StatefulWidget {
  final ValueChanged<List<int>> onFrame;
  final ValueChanged<String> onError;
  final ValueChanged<Rect?>? onFace;
  final ValueChanged<bool>? onMirror;
  const CameraFeed({
    super.key,
    this.onFace,
    this.onMirror,
    required this.onFrame,
    required this.onError,
  });
  @override
  State<CameraFeed> createState() => _CameraFeedState();
}

class _CameraFeedState extends State<CameraFeed>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  FaceTracker? tracker;
  static int counter = 0;
  late final String viewId = 'brush-camera-${counter++}';
  final video = html.VideoElement()
    ..autoplay = true
    ..muted = true;
  final canvas = html.CanvasElement(width: 24, height: 24);
  final trackingCanvas = html.CanvasElement();
  html.MediaStream? stream;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    video.setAttribute('playsinline', 'true');
    video.style.pointerEvents = 'none';
    video.style
      ..width = '100%'
      ..height = '100%'
      ..objectFit = 'contain'
      ..transform = 'scaleX(-1)';
    ui_web.platformViewRegistry.registerViewFactory(viewId, (_) => video);
    FaceTracker.model.then((value) {
      if (mounted) tracker = value;
    }, onError: (Object _) {});
    start();
  }

  Future<void> start() async {
    try {
      final result = await html.window.navigator.mediaDevices!.getUserMedia({
        'video': {'facingMode': 'user'},
        'audio': false,
      });
      if (!mounted) {
        for (final track in result.getTracks()) {
          track.stop();
        }
        return;
      }
      widget.onMirror?.call(true);
      stream = result;
      video.srcObject = result;
      await video.play();
      if (!mounted) return;
      timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted ||
            video.readyState < 2 ||
            video.videoWidth == 0 ||
            video.videoHeight == 0)
          return;
        try {
          final size =
              (video.videoWidth < video.videoHeight
                  ? video.videoWidth
                  : video.videoHeight) *
              0.4;
          canvas.context2D.drawImageScaledFromSource(
            video,
            (video.videoWidth - size) / 2,
            (video.videoHeight - size) / 2,
            size,
            size,
            0,
            0,
            24,
            24,
          );
          final bytes = canvas.context2D.getImageData(0, 0, 24, 24).data;
          widget.onFrame(
            List.generate(
              24 * 24,
              (i) => ((bytes[i * 4] + bytes[i * 4 + 1] + bytes[i * 4 + 2]) / 3)
                  .round(),
            ),
          );
        } catch (_) {
          // A frame can disappear while the browser changes camera state.
          // The stopwatch watchdog pauses until a readable frame arrives.
          return;
        }
        try {
          if (tracker != null && context.size != null) {
            final ratio = 144 / math.max(video.videoWidth, video.videoHeight);
            final w = (video.videoWidth * ratio).round(),
                h = (video.videoHeight * ratio).round();
            if (trackingCanvas.width != w || trackingCanvas.height != h) {
              trackingCanvas.width = w;
              trackingCanvas.height = h;
            }
            final ctx = trackingCanvas.context2D;
            ctx.drawImageScaled(video, 0, 0, w, h);
            final rgba = ctx.getImageData(0, 0, w, h).data;
            final gray = Uint8List(w * h);
            for (int i = 0; i < gray.length; i++) {
              gray[i] =
                  (rgba[i * 4] * 77 +
                      rgba[i * 4 + 1] * 150 +
                      rgba[i * 4 + 2] * 29) >>
                  8;
            }
            widget.onFace?.call(
              tracker!.locate(gray, w, h, context.size!, true),
            );
          }
        } catch (error) {
          debugPrint('Face tracking paused: $error');
          tracker = null;
          widget.onFace?.call(null);
        }
      });
    } catch (error) {
      if (mounted) {
        final reason = error is html.DomException ? error.name : '';
        widget.onError(switch (reason) {
          'NotAllowedError' =>
            'Энэ сайтад камер ашиглахыг зөвшөөрөөд дахин асаана уу.',
          'NotFoundError' =>
            'Камер олдсонгүй. Камераа холбоод дахин асаана уу.',
          'NotReadableError' =>
            'Камер завгүй байна. Камер ашиглаж буй бусад цонхыг хаагаад дахин асаана уу.',
          _ => 'Камер нээгдсэнгүй. Зөвшөөрлөө шалгаад дахин асаана уу.',
        });
      }
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    for (final track in stream?.getTracks() ?? <html.MediaStreamTrack>[]) {
      track.stop();
    }
    video.srcObject = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return HtmlElementView(viewType: viewId);
  }
}

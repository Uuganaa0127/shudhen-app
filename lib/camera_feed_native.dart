import 'dart:math' as math;
import 'dart:typed_data';
import 'face_tracker.dart';
import 'package:camera/camera.dart';
import 'package:flutter/services.dart';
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
  CameraController? camera;
  int last = 0;
  @override
  void initState() {
    super.initState();
    FaceTracker.model.then((value) {
      if (mounted) tracker = value;
    }, onError: (Object _) {});
    start();
  }

  Future<void> start() async {
    try {
      final devices = await availableCameras();
      if (!mounted) return;
      if (devices.isEmpty) throw StateError('No camera');
      final device = devices.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => devices.first,
      );
      final controller = CameraController(
        device,
        ResolutionPreset.low,
        enableAudio: false,
      );
      camera = controller;
      await controller.initialize();
      if (!mounted) return;
      widget.onMirror?.call(device.lensDirection == CameraLensDirection.front);
      setState(() {});
      await controller.startImageStream((frame) {
        if (!mounted || DateTime.now().millisecondsSinceEpoch - last < 250) {
          return;
        }
        last = DateTime.now().millisecondsSinceEpoch;
        final plane = frame.planes.first;
        if (tracker != null && context.size != null) {
          final front = device.lensDirection == CameraLensDirection.front;
          final orientation = const {
            DeviceOrientation.portraitUp: 0,
            DeviceOrientation.landscapeLeft: 90,
            DeviceOrientation.portraitDown: 180,
            DeviceOrientation.landscapeRight: 270,
          }[controller.value.deviceOrientation]!;
          final bgra = frame.format.group == ImageFormatGroup.bgra8888;
          final rotation = bgra
              ? 0
              : (device.sensorOrientation +
                        (front ? orientation : -orientation) +
                        360) %
                    360;
          final swap = rotation == 90 || rotation == 270;
          final ratio = 144 / math.max(frame.width, frame.height);
          final w = ((swap ? frame.height : frame.width) * ratio).round();
          final h = ((swap ? frame.width : frame.height) * ratio).round();
          final gray = Uint8List(w * h);
          for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
              final u = (x + .5) / w, v = (y + .5) / h;
              final px =
                  ((rotation == 90
                              ? v
                              : rotation == 270
                              ? 1 - v
                              : rotation == 180
                              ? 1 - u
                              : u) *
                          frame.width)
                      .floor();
              final py =
                  ((rotation == 90
                              ? 1 - u
                              : rotation == 270
                              ? u
                              : rotation == 180
                              ? 1 - v
                              : v) *
                          frame.height)
                      .floor();
              final offset =
                  py * plane.bytesPerRow +
                  px * (plane.bytesPerPixel ?? (bgra ? 4 : 1));
              gray[y * w + x] = bgra
                  ? plane.bytes[offset + 1]
                  : plane.bytes[offset];
            }
          }
          widget.onFace?.call(
            tracker!.locate(gray, w, h, context.size!, front),
          );
        }
        final side =
            (frame.width < frame.height ? frame.width : frame.height) * 0.4;
        final pixels = <int>[];
        for (int y = 0; y < 24; y++) {
          for (int x = 0; x < 24; x++) {
            final px = ((frame.width - side) / 2 + x * side / 24).floor();
            final py = ((frame.height - side) / 2 + y * side / 24).floor();
            final offset =
                py * plane.bytesPerRow + px * (plane.bytesPerPixel ?? 1);
            if (frame.format.group == ImageFormatGroup.bgra8888) {
              pixels.add(
                ((plane.bytes[offset] +
                            plane.bytes[offset + 1] +
                            plane.bytes[offset + 2]) /
                        3)
                    .round(),
              );
            } else {
              pixels.add(plane.bytes[offset]);
            }
          }
        }
        widget.onFrame(pixels);
      });
    } catch (_) {
      if (mounted) {
        widget.onError(
          'Камер нээгдэхгүй байна. Төхөөрөмжийн тохиргоонд камераа зөвшөөрөөд дахин оролдоно уу.',
        );
      }
    }
  }

  @override
  void dispose() {
    camera?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return camera?.value.isInitialized == true
        ? Center(child: CameraPreview(camera!))
        : const Center(child: CircularProgressIndicator());
  }
}

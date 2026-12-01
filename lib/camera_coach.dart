import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'camera_feed_native.dart' if (dart.library.html) 'camera_feed_web.dart';
import 'motion_check.dart';
import 'session.dart';
import 'teeth_art.dart';
import 'floss_icon.dart';

const filterIcons = ['🦷', '🪥', '😁', '👑', '🫧', '✨', '💎', '💖', '🌈', '⭐'];
const filterNames = [
  'Цэвэрхэн шүд',
  'Сойзны найз',
  'Инээмсэглэл',
  'Шүдний титэм',
  'Хөөстэй шүд',
  'Гялалзсан шүд',
  'Сувдан инээмсэглэл',
  'Зүрхэн шүд',
  'Солонгон инээмсэглэл',
  'Одтой шүд',
];

class CameraCoach extends StatefulWidget {
  final Future<void> Function()? onFloss;
  final bool autoStart;
  final int? age;
  final BrushingSession session;
  final Future<void> Function() onFinish;
  const CameraCoach({
    super.key,
    required this.session,
    required this.onFinish,
    this.autoStart = false,
    this.age,
    this.onFloss,
  });
  @override
  State<CameraCoach> createState() => _CameraCoachState();
}

class _CameraCoachState extends State<CameraCoach>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  static const names = ['Дээд зүүн', 'Дээд баруун', 'Доод зүүн', 'Доод баруун'];
  bool active = false, finishing = false;
  bool flossOpen = false;
  int filter = 0;
  Offset mouth = const Offset(.5, .61);
  double mouthScale = 1;
  double pinchStart = 1;
  bool mirrored = true;

  Rect? face;
  Offset adjustment = Offset.zero;

  Offset mouthFor(Rect box) => box.center + Offset(0, box.height * .22);

  void followFace(Rect? detection) {
    if (!mounted || !active) return;
    if (detection == null) {
      face = null;
      return;
    }
    setState(() {
      final previous = face;
      final box = previous == null
          ? detection
          : Rect.lerp(previous, detection, .72)!;
      face = box;
      mouth = mouthFor(box) + adjustment;
    });
  }

  void alignMouth(Offset point, Size size) {
    mouth = Offset(
      (point.dx / size.width).clamp(.09, .91).toDouble(),
      (point.dy / size.height).clamp(.15, .85).toDouble(),
    );
    adjustment = face == null ? Offset.zero : mouth - mouthFor(face!);
  }

  String status = 'Бэлэн бол эхлээрэй';
  MotionCheck check = MotionCheck();
  DateTime? lastFrame;
  Timer? timer;
  int lastShownSecond = -1;
  late final AnimationController animation = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 3),
  )..repeat();
  BrushingSession get session => widget.session;
  @override
  void initState() {
    super.initState();
    active = widget.autoStart;
    if (active) status = 'Камер холбож байна…';
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (!mounted) return;
      if (session.watch.isRunning &&
          (lastFrame == null ||
              DateTime.now().difference(lastFrame!).inMilliseconds > 600)) {
        session.pause();
        status = 'Камерын дүрс тасарлаа — хугацаа зогслоо';
      }
      final second = session.watch.elapsed.inSeconds;
      if (active && second != lastShownSecond) {
        lastShownSecond = second;
        setState(() {});
      }
    });
  }

  void resetMotion() {
    session.pause();
    check = MotionCheck();
    lastFrame = null;
  }

  void frame(List<int> pixels) {
    if (!mounted || !active || finishing || flossOpen) return;
    setState(() {
      lastFrame = DateTime.now();
      status = check.inspect(pixels);
      check.isMoving ? session.start() : session.pause();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) resetMotion();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      setState(() {
        active = false;
        status = 'Камер түр зогслоо. Камер асаах товчийг дарна уу.';
      });
    }
  }

  @override
  void dispose() {
    session.pause();
    timer?.cancel();
    animation.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String clock(Duration time) =>
      '${time.inMinutes.toString().padLeft(2, '0')}:${(time.inSeconds % 60).toString().padLeft(2, '0')}';
  Future<void> completeSection() async {
    if (finishing || flossOpen) return;
    setState(() {
      finishing = true;
      resetMotion();
    });
    try {
      await widget.onFinish();
    } catch (_) {
      if (mounted) {
        setState(() {
          finishing = false;
          status = 'Хадгалж чадсангүй. Дуусгах товчийг дахин дарна уу.';
        });
      }
      return;
    }
    if (!mounted) return;
    if (session.complete) {
      setState(() => active = false);
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('🌟 Дөрвөн хэсгээ угааж дууслаа!'),
          content: Text(
            '${session.times.every((t) => t! >= const Duration(seconds: 30)) ? 'Та инээмсэглэлийн од авлаа.' : 'Угаалтыг хадгаллаа. Од авахын тулд хэсэг бүрт 30 секунд хүргээрэй.'} Нийт идэвхтэй хугацаа: ${clock(session.total)}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Мундаг байна!'),
            ),
          ],
        ),
      );
      if (mounted) Navigator.pop(context);
      return;
    }
    setState(() {
      finishing = false;
      status = 'Шинэ хэсэг — сойзоо хөдөлгөж хугацааг эхлүүлээрэй';
    });
  }

  Future<void> floss() async {
    if (flossOpen || finishing || session.complete) return;
    resetMotion();
    setState(() => flossOpen = true);
    final done = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('🦷 Шүдний утас'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FlossIcon(size: 80),
            SizedBox(height: 12),
            Text('Аав, ээжтэйгээ хамт хийгээрэй.'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Арай дуусаагүй',
            onPressed: () => Navigator.pop(c, false),
            icon: const Icon(Icons.close_rounded, size: 30),
          ),
          IconButton.filled(
            tooltip: 'Утас хэрэглэж дууслаа',
            onPressed: () => Navigator.pop(c, true),
            icon: const Icon(Icons.check_rounded, size: 36),
          ),
        ],
      ),
    );
    if (mounted) {
      setState(() {
        flossOpen = false;
        resetMotion();
      });
    }
    if (done == true && mounted) {
      try {
        await widget.onFloss?.call();
        if (mounted) {
          setState(
            () => status =
                'Утас хэрэглэснийг бүртгэлээ. Бэлэн бол шүдээ угаагаарай.',
          );
        }
      } catch (_) {
        if (mounted) {
          setState(() => status = 'Бүртгэж чадсангүй. Дахин оролдоно уу.');
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('🦷 Угаацгаая!'),
      actions: [
        IconButton(
          tooltip: 'Тусламж',
          icon: const Icon(Icons.help_outline),
          onPressed: () => showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
              title: const Text('Хэрхэн тоглох вэ?'),
              content: const Text(
                '''① Амныхаа дүрсэн дээр товшиж сойзоо байрлуулаарай. Хоёр хуруугаар хэмжээг нь тохируулна. Шүдний хэсгээ сонгоорой.
② Сойзоо хөдөлгө — хугацаа тоолно.
③ Дуусгах товчийг дар.

Хөдөлгөөнөөр хугацаа хэмжинэ; угаалтын чанарыг батлахгүй. Нүүрний хүрээ нь байрлал заах зориулалттай. Камерын дүрс хадгалахгүй, илгээхгүй.''',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(c),
                  child: const Text('Ойлголоо'),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: ElevatedButton.icon(
          onPressed:
              !finishing &&
                  !flossOpen &&
                  !session.complete &&
                  session.watch.elapsed.inSeconds >= 1
              ? completeSection
              : null,
          style: ElevatedButton.styleFrom(
            minimumSize: const Size.fromHeight(58),
            backgroundColor: const Color(0xFF7358C8),
            foregroundColor: Colors.white,
          ),
          icon: const Icon(Icons.check_circle, size: 30),
          label: Text(
            session.section == 3 ? 'Дуусгах 🌟' : 'Дуусгах →',
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            key: const ValueKey('camera-external-timer'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFE6F1DD),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        names[session.section],
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        session.watch.isRunning
                            ? '▶ Угааж байна'
                            : '⏸ Сойзоо хөдөлгөөрэй',
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '⏳ ${(30 - session.watch.elapsed.inSeconds).clamp(0, 30)} сек',
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Text('Үлдсэн'),
                    Text(
                      '🪥 ${session.watch.elapsed.inSeconds} сек угаасан',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            height:
                MediaQuery.sizeOf(context).height.clamp(520, 820).toDouble() *
                .48,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  const ColoredBox(color: Color(0xFF183E38)),
                  if (active)
                    CameraFeed(
                      onFrame: frame,
                      onFace: followFace,
                      onMirror: (value) => setState(() => mirrored = value),
                      onError: (message) {
                        if (mounted) {
                          setState(() {
                            resetMotion();
                            status = message;
                            active = false;
                          });
                        }
                      },
                    ),
                  Positioned.fill(
                    child: LayoutBuilder(
                      builder: (_, bounds) {
                        final size = bounds.biggest;
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (d) =>
                              setState(() => alignMouth(d.localPosition, size)),
                          onScaleStart: (_) => pinchStart = mouthScale,
                          onScaleUpdate: (d) => setState(() {
                            alignMouth(d.localFocalPoint, size);
                            mouthScale = (pinchStart * d.scale)
                                .clamp(.55, 1.8)
                                .toDouble();
                          }),
                          child: AnimatedBuilder(
                            animation: animation,
                            builder: (_, __) => CustomPaint(
                              painter: FaceGuide(
                                phase: animation.value,
                                section: session.section,
                                filter: filter,
                                anchor: mouth,
                                zoom:
                                    mouthScale *
                                    (face == null
                                        ? 1
                                        : (face!.width *
                                                  size.width /
                                                  (176 *
                                                      math.min(
                                                        size.shortestSide / 300,
                                                        1.35,
                                                      )))
                                              .clamp(.35, 2.5)),

                                mirrored: mirrored,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (!active)
                    ColoredBox(
                      color: const Color(0xFF183E38),
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(18),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                status,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white),
                              ),
                              const SizedBox(height: 12),
                              FilledButton.icon(
                                icon: const Icon(Icons.videocam),
                                label: const Text('Камер асаах'),
                                onPressed: () => setState(() {
                                  resetMotion();
                                  active = true;
                                  status = 'Камер холбож байна…';
                                }),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            '👇 Хэсгээ сонгоорой',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          SizedBox(
            height: 135,
            child: LayoutBuilder(
              builder: (context, bounds) => GestureDetector(
                key: const ValueKey('camera-teeth-selector'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  if (finishing) return;
                  final scale = math.min(
                    bounds.maxWidth / 340,
                    bounds.maxHeight / 230,
                  );
                  final x =
                      (details.localPosition.dx - bounds.maxWidth / 2) / scale;
                  final y =
                      (details.localPosition.dy - bounds.maxHeight / 2) / scale;
                  if (x.abs() > 157 || y < -95 || y > 85) return;
                  final i = (y < 0 ? 0 : 2) + (x < 0 ? 1 : 0);
                  if (session.times[i] != null) return;
                  setState(() {
                    resetMotion();
                    session.select(i);
                    status = 'Хэсгийг сонголоо — сойзоо хөдөлгөж эхлээрэй';
                  });
                },
                child: CustomPaint(
                  painter: TeethPainter(
                    active: session.section,
                    night: DateTime.now().hour >= 19 || DateTime.now().hour < 7,
                    done: session.times.map((t) => t != null).toList(),
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
          const Text(
            'Урдаас харсан зураг · таны зүүн тал зурагт баруун талд байна',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: List.generate(
              filterIcons.length,
              (i) => Tooltip(
                message: filterNames[i],
                child: Semantics(
                  label: filterNames[i],
                  selected: filter == i,
                  child: ChoiceChip(
                    label: Text(
                      filterIcons[i],
                      style: const TextStyle(fontSize: 30),
                    ),
                    showCheckmark: false,
                    padding: const EdgeInsets.all(10),
                    selectedColor: const Color(0xFFE4D9FF),
                    selected: filter == i,
                    onSelected: (_) => setState(() => filter = i),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(
                tooltip: active ? 'Камер унтраах' : 'Камер асаах',
                iconSize: 36,
                style: IconButton.styleFrom(minimumSize: const Size(72, 72)),
                onPressed: () => setState(() {
                  resetMotion();
                  active = !active;
                  status = active
                      ? 'Камер холбож байна…'
                      : 'Камер унтарсан — хугацаа түр зогссон';
                }),
                icon: Icon(
                  active ? Icons.videocam_off_rounded : Icons.videocam_rounded,
                ),
              ),
              const SizedBox(width: 20),
              IconButton.filledTonal(
                tooltip: 'Шүдний утас',
                style: IconButton.styleFrom(minimumSize: const Size(72, 72)),
                onPressed: floss,
                icon: const FlossIcon(size: 40),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text('🎯 30 сек × 4 = 120 сек', textAlign: TextAlign.center),
          Text(
            widget.age == null
                ? 'Нас бүрт 2 минут · Том хүнтэй хамт угаагаарай'
                : widget.age! < 3
                ? '👨‍👧 ${widget.age} нас · Эцэг эх нь угааж өгнө'
                : widget.age! < 7
                ? '👨‍👧 ${widget.age} нас · Том хүнтэй хамт угаагаарай'
                : '🪥 ${widget.age} нас · Том хүнээр шалгуулаарай',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class FaceGuide extends CustomPainter {
  final double phase, zoom;
  final int section, filter;
  final Offset anchor;
  final bool mirrored;
  const FaceGuide({
    required this.phase,
    required this.zoom,
    required this.section,
    required this.filter,
    required this.anchor,
    required this.mirrored,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      Color(0xffffcc60),
      Color(0xffef96bb),
      Color(0xffb69cf1),
      Color(0xff77e0d3),
      Color(0xffdda4ef),
      Color(0xffa3deb1),
      Color(0xff93caff),
      Color(0xffc4afff),
      Color(0xff7bddea),
      Color(0xffffacbb),
    ];
    final accent = colors[filter];
    final scale = math.min(size.shortestSide / 300, 1.35) * zoom;
    canvas.save();
    canvas.translate(anchor.dx * size.width, anchor.dy * size.height);
    canvas.scale(scale);
    // The open ring frames the face while leaving the mouth and eyes visible.
    final frame = Rect.fromCenter(
      center: const Offset(0, -35),
      width: 176,
      height: 206,
    );
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (int i = 0; i < 12; i++) {
      final start = i * math.pi / 6;
      canvas.drawArc(
        frame,
        start,
        .40,
        false,
        ring
          ..color = const Color(0x99344C53)
          ..strokeWidth = 5,
      );
      canvas.drawArc(
        frame,
        start,
        .40,
        false,
        ring
          ..color = (i.isEven ? accent : Colors.white)
          ..strokeWidth = 3,
      );
    }
    // Draw directly on the camera: translucent enamel leaves the real teeth visible.
    for (final upper in [true, false]) {
      for (final side in [-1, 1]) {
        final childLeft = mirrored ? side == -1 : side == 1;
        final selected = upper == (section < 2) && childLeft == section.isEven;
        for (int i = 0; i < 4; i++) {
          final x = side * (8.0 + i * 14);
          final y = (upper ? -9.0 : 9.0) - i * i * .42;
          final tooth = RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset(x, y),
              width: 15 - i * .9,
              height: 16 - i * .6,
            ),
            const Radius.circular(5),
          );
          canvas.drawRRect(
            tooth,
            Paint()
              ..color = selected
                  ? accent.withValues(alpha: .54)
                  : Colors.white.withValues(alpha: .09),
          );
          canvas.drawRRect(
            tooth,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = selected ? 1.8 : 1
              ..color = selected ? accent : Colors.white54,
          );
        }
      }
    }

    // Bristle tips trace small circles while travelling along the selected row.
    final direction = (section.isEven == mirrored) ? -1.0 : 1.0;
    final upper = section < 2;
    // Keep the loop steady so a child can follow one full circle at a time.
    final circle = phase * 4 * math.pi;
    final target = Offset(direction * 30, upper ? -11 : 9);
    const radius = 9.0;
    final path = Rect.fromCircle(center: target, radius: radius);
    canvas.drawCircle(
      target,
      radius,
      ring
        ..color = const Color(0xff254950)
        ..strokeWidth = 4,
    );
    canvas.drawCircle(
      target,
      radius,
      ring
        ..color = Colors.white
        ..strokeWidth = 2,
    );
    canvas.drawArc(
      path,
      circle - 1.9,
      1.9,
      false,
      ring
        ..color = accent
        ..strokeWidth = 4,
    );
    final contact = target + Offset.fromDirection(circle, radius);
    canvas.drawCircle(contact, 3.5, Paint()..color = Colors.white);
    canvas.translate(contact.dx, contact.dy);
    canvas.scale(direction, upper ? 1 : -1);
    canvas.rotate(.32);
    final paint = Paint()..strokeCap = StrokeCap.round;
    // Neck, grip, head and individual bristles form one continuous toothbrush.
    canvas.drawLine(
      const Offset(4, 12),
      const Offset(76, 30),
      paint
        ..color = const Color(0xff164854)
        ..strokeWidth = 9,
    );
    canvas.drawLine(
      const Offset(4, 12),
      const Offset(76, 30),
      paint
        ..color = const Color(0xff93e6da)
        ..strokeWidth = 5,
    );
    canvas.drawLine(
      const Offset(45, 23),
      const Offset(88, 34),
      paint
        ..color = const Color(0xff287c7d)
        ..strokeWidth = 13,
    );
    canvas.drawLine(
      const Offset(46, 22),
      const Offset(86, 32),
      paint
        ..color = accent
        ..strokeWidth = 7,
    );
    for (int i = -3; i <= 3; i++) {
      final x = i * 3.4;
      canvas.drawLine(
        Offset(x, 10),
        Offset(x - 1, 0),
        paint
          ..color = Colors.white
          ..strokeWidth = 2.8,
      );
    }
    canvas.drawLine(
      const Offset(-12, 12),
      const Offset(13, 12),
      paint
        ..color = const Color(0xff287c7d)
        ..strokeWidth = 8,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant FaceGuide old) =>
      old.phase != phase ||
      old.section != section ||
      old.filter != filter ||
      old.anchor != anchor ||
      old.zoom != zoom ||
      old.mirrored != mirrored;
}

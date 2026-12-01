import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tooth_time/main.dart';
import 'package:tooth_time/camera_coach.dart';
import 'package:tooth_time/connection/gate.dart';
import 'support/connection_fakes.dart';
import 'package:tooth_time/connection/recovery.dart';

void main() {
  testWidgets('Phone recovery requires a verified child and explicit consent', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final care = testController(
      credentials: MemoryCredentials(),
      respond: (r) async {
        if (r.url.path.endsWith('/recovery')) {
          expect(jsonDecode(r.body), {'phone': '99112233'});
          return jsonReply({
            'id': 'attempt',
            'smsUri': 'sms:144773?body=ABC123',
            'instruction': 'SMS илгээнэ үү.',
          });
        }
        if (r.url.path.endsWith('/recovery/attempt')) {
          if (r.method == 'GET') {
            return jsonReply({
              'verified': true,
              'children': [
                {'id': 'child-1', 'name': 'Саруул'},
              ],
            });
          }
          expect(jsonDecode(r.body), {
            'enrollmentId': 'child-1',
            'consentVersion': 'shudhen-care-v1',
            'consentAccepted': true,
          });
          return jsonReply({
            'accessToken': 'restored-secret',
            'device': {
              'enrollmentId': 'child-1',
              'expiresAt': DateTime.now()
                  .add(const Duration(days: 30))
                  .toIso8601String(),
            },
          });
        }
        return defaultReply(r, enrollment: 'child-1');
      },
    );
    addTearDown(care.dispose);
    await care.initialize();
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => RecoveryScreen(
                  care: care,
                  consent: const {
                    'version': 'shudhen-care-v1',
                    'text': 'Зөвшөөрлийн мэдээлэл',
                  },
                ),
              ),
            ),
            child: const Text('Open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '99112233');
    await tester.tap(find.text('Дугаар баталгаажуулах'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('SMS илгээсэн, шалгах'));
    await tester.pumpAndSettle();
    expect(find.text('Саруул'), findsOneWidget);
    final restore = find.widgetWithText(FilledButton, 'Холболт сэргээх');
    expect(tester.widget<FilledButton>(restore).onPressed, isNull);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.tap(restore);
    await tester.pumpAndSettle();
    expect(care.connection?.enrollmentId, 'child-1');
  });

  testWidgets(
    'Consent errors are actionable and empty text cannot enable linking',
    (tester) async {
      var attempt = 0;
      final care = testController(
        credentials: MemoryCredentials(),
        respond: (r) async {
          attempt++;
          if (attempt == 1) return jsonReply({}, 404);
          if (attempt == 2) return jsonReply({'version': 'v1', 'text': ''});
          return defaultReply(r);
        },
      );
      addTearDown(care.dispose);
      await tester.pumpWidget(MaterialApp(home: LinkScreen(care: care)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.scrollUntilVisible(
        find.text('Холбох'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('үйлчилгээ олдсонгүй'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Холбох'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Зөвшөөрлийг дахин татах'));
      await tester.pump();
      expect(find.textContaining('зөвшөөрлийн мэдээлэл буруу'), findsOneWidget);
      expect(find.byType(CheckboxListTile), findsNothing);
      await tester.tap(find.text('Зөвшөөрлийг дахин татах'));
      await tester.pump();
      expect(find.byType(CheckboxListTile), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Холбох'))
            .onPressed,
        isNotNull,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('shudhen/device'),
          (_) async => 'Asia/Ulaanbaatar',
        );
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('shudhen/device'), null);
  });
  testWidgets('Connection requires explicit consent before exchange', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    var exchanges = 0;
    final care = testController(
      credentials: MemoryCredentials(),
      respond: (r) async {
        if (r.url.path.endsWith('/exchange')) {
          exchanges++;
          expect(jsonDecode(r.body), {
            'token': 'A7KM-92TX-R4EP',
            'consentVersion': 'shudhen-care-v1',
            'consentAccepted': true,
          });
        }
        return defaultReply(r);
      },
    );
    addTearDown(care.dispose);
    await tester.pumpWidget(ToothTime(controller: care));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final field = find.byType(TextFormField);
    expect(field, findsOneWidget);
    await tester.enterText(field, 'A7KM-92TX-R4EP');
    await tester.scrollUntilVisible(
      find.text('Холбох'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Холбох'));
    await tester.pump();
    expect(exchanges, 0);
    expect(find.text('Мэдээлэл хуваалцах зөвшөөрлөө өгнө үү.'), findsOneWidget);
    await tester.ensureVisible(find.byType(CheckboxListTile));
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pump();
    await tester.ensureVisible(find.text('Холбох'));
    await tester.tap(find.text('Холбох'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(exchanges, 1);
    expect(care.connection, isNotNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('Multiple saved reminders have independent controls', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'doctorClients': <String>['KID-001'],
      'activeClient': 'KID-001',
      'signedIn': true,
      'reminderTimes:$testBase#$enrollmentA':
          '[{"hour":8,"minute":0,"enabled":true},{"hour":20,"minute":30,"enabled":false}]',
    });
    final care = testController();
    addTearDown(care.dispose);
    await tester.pumpWidget(ToothTime(controller: care));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Тохиргоо'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Бэлэн үү? Угаацгаая!'), findsNothing);
    expect(find.byTooltip('Сануулга устгах'), findsNWidgets(2));
    expect(find.text('Сануулга нэмэх'), findsOneWidget);
    final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
    expect(switches.map((s) => s.value).toList(), [true, false]);
    await tester.pumpWidget(const SizedBox());
  });
  test('Day and night switch at local 7 AM and 7 PM', () {
    expect(isNightTime(DateTime(2026, 9, 7, 6, 59)), true);
    expect(isNightTime(DateTime(2026, 9, 7, 7)), false);
    expect(isNightTime(DateTime(2026, 9, 7, 18, 59)), false);
    expect(isNightTime(DateTime(2026, 9, 7, 19)), true);
    expect(isNightTime(DateTime(2026, 9, 7, 0)), true);
  });
  testWidgets('Introduction opens and closes', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final care = testController();
    addTearDown(care.dispose);
    await tester.pumpWidget(ToothTime(controller: care));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byTooltip('Тохиргоо'));
    await tester.pump(const Duration(seconds: 1));
    await tester.scrollUntilVisible(
      find.text('Хэрхэн угаах вэ?'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Хэрхэн угаах вэ?'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Шүдхэн найзтайгаа танилцаарай ✨'), findsOneWidget);
    expect(find.text('2. Хэсгээ сонгоорой'), findsOneWidget);
    await tester.tap(find.text('Ойлголоо!'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Шүдхэн найзтайгаа танилцаарай ✨'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'Demo IDs cannot sign in; invitation form validates required fields',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'doctorClients': <String>['123456'],
        'activeClient': '123456',
        'signedIn': true,
      });
      final care = testController(credentials: MemoryCredentials());
      addTearDown(care.dispose);
      await tester.pumpWidget(ToothTime(controller: care));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('123456'), findsNothing);
      expect(find.byTooltip('Тохиргоо'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Холбох'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Холбох'));
      await tester.pump();
      expect(find.text('Урилгын код оруулна уу'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('Start brushing opens camera directly with selectable filters', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'doctorClients': <String>['KID-001'],
      'activeClient': 'KID-001',
      'signedIn': true,
    });
    final care = testController();
    addTearDown(care.dispose);
    await tester.pumpWidget(ToothTime(controller: care));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Саруул'), findsOneWidget);
    await tester.ensureVisible(find.text('Шүдээ угаах'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Шүдээ угаах'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('🦷 Угаацгаая!'), findsOneWidget);
    expect(find.text('За, шүдээ угаая'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('👑'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(CameraCoach),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('👑'));
    await tester.pump();
    final crown = tester.widget<ChoiceChip>(
      find.ancestor(of: find.text('👑'), matching: find.byType(ChoiceChip)),
    );
    expect(crown.selected, true);
    await tester.pumpWidget(const SizedBox());
  });
}

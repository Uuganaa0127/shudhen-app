import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'controller.dart';

class RecoveryScreen extends StatefulWidget {
  const RecoveryScreen({super.key, required this.care, required this.consent});

  final CareController care;
  final Map<String, dynamic> consent;

  @override
  State<RecoveryScreen> createState() => _RecoveryScreenState();
}

class _RecoveryScreenState extends State<RecoveryScreen> {
  final phone = TextEditingController();
  String? attempt;
  Uri? sms;
  String instruction = '';
  List<Map<String, dynamic>>? children;
  String? selected;
  String? message;
  bool busy = false;
  bool accepted = false;
  DateTime? checkedAt;

  @override
  void dispose() {
    phone.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      await action();
    } on ApiFailure catch (error) {
      if (mounted) {
        setState(
          () => message = error.status == 401
              ? 'Баталгаажуулалтын хугацаа дууссан эсвэл дугаар өөрчлөгдсөн. Дахин эхлүүлнэ үү.'
              : error.message,
        );
      }
    } catch (_) {
      if (mounted) setState(() => message = 'Дахин оролдоно уу.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> start() => run(() async {
    if (phone.text.length != 8) {
      setState(() => message = '8 оронтой утасны дугаар оруулна уу.');
      return;
    }
    final result = await widget.care.api.request(
      'POST',
      'recovery',
      body: {'phone': phone.text},
    );
    if (!mounted) return;
    final address = Uri.parse(result['smsUri'] as String);
    if (address.scheme != 'sms' ||
        address.hasAuthority ||
        address.path != '144773') {
      throw const FormatException('Invalid SMS address');
    }
    setState(() {
      attempt = result['id'] as String;
      sms = address;
      instruction = result['instruction'] as String;
    });
  });

  Future<void> check() => run(() async {
    final now = DateTime.now();
    if (checkedAt != null && now.difference(checkedAt!).inSeconds < 3) {
      setState(() => message = 'Түр хүлээгээд дахин шалгана уу.');
      return;
    }
    checkedAt = now;
    final result = await widget.care.api.request('GET', 'recovery/$attempt');
    if (!mounted) return;
    if (result['verified'] != true) {
      setState(() => message = 'SMS хараахан баталгаажаагүй байна.');
      return;
    }
    setState(() {
      children = (result['children'] as List).cast<Map<String, dynamic>>();
      if (children!.length == 1) selected = children!.single['id'] as String;
      if (children!.isEmpty) {
        message =
            'Энэ дугаарт холбогдсон бүртгэл алга. Эмнэлэгтэйгээ холбогдоно уу.';
      }
    });
  });

  Future<void> finish() => run(() async {
    await widget.care.recoverConnection(
      attempt!,
      selected!,
      widget.consent['version'] as String,
    );
    if (mounted) Navigator.of(context).pop(true);
  });

  void reset() => setState(() {
    attempt = null;
    children = null;
    selected = null;
    accepted = false;
    message = null;
    checkedAt = null;
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Утсаар сэргээх')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (attempt == null) ...[
            TextField(
              controller: phone,
              enabled: !busy,
              maxLength: 8,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                labelText: 'Эмнэлэгт бүртгүүлсэн асран хамгаалагчийн утас',
              ),
            ),
            FilledButton(
              onPressed: busy ? null : start,
              child: const Text('Дугаар баталгаажуулах'),
            ),
          ] else if (children == null) ...[
            Text(instruction),
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      if (!await launchUrl(
                        sms!,
                        mode: LaunchMode.externalApplication,
                      )) {
                        throw const ApiFailure('SMS аппыг нээж чадсангүй.');
                      }
                    }),
              child: const Text('SMS бичих'),
            ),
            FilledButton(
              onPressed: busy ? null : check,
              child: const Text('SMS илгээсэн, шалгах'),
            ),
          ] else if (children!.isNotEmpty) ...[
            for (final child in children!)
              ListTile(
                selected: selected == child['id'],
                trailing: selected == child['id']
                    ? const Icon(Icons.check)
                    : null,
                title: Text(child['name'] as String),
                onTap: busy
                    ? null
                    : () => setState(() => selected = child['id'] as String),
              ),
            Text(widget.consent['text'] as String),
            CheckboxListTile(
              title: const Text('Уншиж танилцсан, зөвшөөрч байна'),
              value: accepted,
              onChanged: busy
                  ? null
                  : (value) => setState(() => accepted = value ?? false),
            ),
            FilledButton(
              onPressed: !busy && accepted && selected != null ? finish : null,
              child: const Text('Холболт сэргээх'),
            ),
          ],
          if (busy) const LinearProgressIndicator(),
          if (message != null) Text(message!),
          if (attempt != null)
            TextButton(
              onPressed: busy ? null : reset,
              child: const Text('Дахин эхлэх'),
            ),
        ],
      ),
    ),
  );
}

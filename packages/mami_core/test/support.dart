import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mami_core/mami_core.dart';

http.StreamedResponse sse(List<Map<String, Object?>> parts) {
  final body = parts
      .map((p) => 'data: ${jsonEncode({
                'candidates': [
                  {
                    'content': {
                      'parts': [p]
                    }
                  }
                ]
              })}\n\n')
      .join();
  return http.StreamedResponse(Stream.value(utf8.encode(body)), 200);
}

class FakeSpeaker implements Speaker {
  final spoken = <String>[];
  var stops = 0;
  @override
  Future<void> speak(String text) async => spoken.add(text);
  @override
  Future<void> stop() async => stops++;
}

class FakeDevice implements DeviceControl {
  final ran = <DeviceAction>[];
  @override
  Set<ActionType> get supported => {ActionType.openUrl, ActionType.setVolume};
  @override
  Future<String> run(DeviceAction action) async {
    ran.add(action);
    return 'Yapıldı.';
  }
}

class FakeScheduler implements ReminderScheduler {
  final scheduled = <Reminder>[];
  final cancelled = <Reminder>[];
  @override
  Future<void> schedule(Reminder r) async => scheduled.add(r);
  @override
  Future<void> cancel(Reminder r) async => cancelled.add(r);
}

class Harness {
  Harness._(this.dir, this.controller, this.stores, this.requests,
      this.speaker, this.device, this.scheduler);
  final Directory dir;
  final AssistantController controller;
  final Stores stores;
  final List<Map<String, dynamic>> requests;
  final FakeSpeaker speaker;
  final FakeDevice device;
  final FakeScheduler scheduler;
  bool approve = true;

  /// Her istek için sıradaki yanıtı döndürür.
  static Future<Harness> create(
      {List<http.StreamedResponse Function()> replies = const [],
      String key = 'test-key',
      DateTime? now,
      bool webSearch = false}) async {
    final dir = await Directory.systemTemp.createTemp('mami');
    final stores = Stores(dir);
    await stores.load();
    final requests = <Map<String, dynamic>>[];
    var index = 0;
    final speaker = FakeSpeaker();
    final device = FakeDevice();
    final scheduler = FakeScheduler();
    late Harness h;
    final controller = AssistantController(
      stores: stores,
      gemini: GeminiClient(
          clientFactory: () => MockClient.streaming((request, body) async {
                requests.add(jsonDecode(await body.bytesToString())
                    as Map<String, dynamic>);
                return replies[index++]();
              })),
      research: ResearchService(
          client: MockClient((r) async => http.Response(
              jsonEncode(r.url.host.startsWith('tr.')
                  ? {
                      'query': {
                        'pages': {
                          '1': {
                            'index': 1,
                            'title': 'Ankara',
                            'fullurl': 'https://tr.wikipedia.org/wiki/Ankara',
                            'extract': 'Ankara Türkiye\'nin başkentidir.'
                          }
                        }
                      }
                    }
                  : <String, Object>{}),
              200,
              headers: {'content-type': 'application/json; charset=utf-8'}))),
      apiKey: () async => key,
      model: () => geminiDefaultModel,
      speaker: speaker,
      device: device,
      scheduler: scheduler,
      webSearch: () => webSearch,
      confirm: (_) async => h.approve,
      clock: () => now ?? DateTime(2026, 12, 25, 23, 30),
    );
    return h = Harness._(
        dir, controller, stores, requests, speaker, device, scheduler);
  }

  String get lastReply => controller.current!.messages.last.text;
  Future<void> dispose() => dir.delete(recursive: true);
}

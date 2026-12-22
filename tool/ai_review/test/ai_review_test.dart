import 'dart:convert';

import 'package:ai_review/diff.dart';
import 'package:ai_review/gemini.dart';
import 'package:ai_review/review.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';

const _diff = '''
diff --git a/lib/a.dart b/lib/a.dart
index 111..222 100644
--- a/lib/a.dart
+++ b/lib/a.dart
@@ -10,3 +10,4 @@ class A {
 keep
-old
+new
+++ counter
 tail
diff --git a/lib/gone.dart b/lib/gone.dart
deleted file mode 100644
--- a/lib/gone.dart
+++ /dev/null
@@ -1 +0,0 @@
-bye
diff --git a/i.png b/i.png
Binary files a/i.png and b/i.png differ
diff --git a/lib/b.dart b/lib/b.dart
new file mode 100644
--- /dev/null
+++ b/lib/b.dart
@@ -0,0 +1 @@
+hello
''';

Map<String, Object?> _finding(
  String file,
  int line, [
  String severity = 'major',
  String comment = 'c',
]) => {'file': file, 'line': line, 'severity': severity, 'comment': comment};

String _answer(List<Object?> findings, [String summary = 's']) =>
    jsonEncode({'summary': summary, 'findings': findings});

void main() {
  final diff = annotateDiff(_diff);

  group('annotateDiff', () {
    test('номера строк новой версии, удалённые и бинарные пропущены', () {
      expect(diff.lines, {
        'lib/a.dart': {10, 11, 12, 13},
        'lib/b.dart': {1},
      });
      expect(diff.text, contains('   11 +new'));
      expect(diff.text, contains('      -old'));
    });

    test('добавленная строка «++ …» — не заголовок файла', () {
      expect(diff.text, contains('   12 +++ counter'));
    });

    test('не поместившийся файл пропущен целиком и назван', () {
      final small = annotateDiff(_diff, maxChars: 60);
      expect(small.lines.keys, ['lib/b.dart']);
      expect(small.skippedFiles, ['lib/a.dart']);
    });

    test('пустой diff', () => expect(annotateDiff('').isEmpty, isTrue));
  });

  group('parseReview', () {
    test('строки вне diff отброшены, важные замечания первыми', () {
      final r = parseReview(
        _answer([
          _finding('lib/a.dart', 11, 'minor'),
          _finding('lib/a.dart', 99),
          _finding('lib/none.dart', 1),
          _finding('lib/b.dart', 1, 'critical'),
          _finding('lib/b.dart', 1, 'blocker'),
        ]),
        diff,
      );
      expect(r.findings.map((f) => (f.file, f.severity)), [
        ('lib/b.dart', Severity.critical),
        ('lib/a.dart', Severity.minor),
      ]);
      expect(r.dropped, 3);
    });

    test('не по схеме', () {
      expect(() => parseReview('{}', diff), throwsFormatException);
      expect(() => parseReview('ok', diff), throwsFormatException);
    });
  });

  group('renderComment', () {
    test('ссылка на строку, упоминания и разметка обезврежены', () {
      final r = parseReview(
        _answer([
          _finding(
            'lib/a.dart',
            11,
            'major',
            '@boss <img src=x>\n[a](http://e)',
          ),
        ]),
        diff,
      );
      final text = renderComment(
        r,
        diff,
        model: 'm',
        blobUrl: 'https://g/blob/1',
      );
      expect(
        text,
        contains('[`lib/a.dart:11`](https://g/blob/1/lib/a.dart#L11)'),
      );
      expect(text, isNot(contains('@boss')));
      expect(text, isNot(contains('<img')));
      expect(text, isNot(contains('[a](')));
    });

    test('непроверенные файлы названы', () {
      final small = annotateDiff(_diff, maxChars: 60);
      final text = renderComment(
        parseReview(_answer([]), small),
        small,
        model: 'm',
      );
      expect(text, contains('Замечаний нет'));
      expect(text, contains('Не проверено'));
      expect(text, contains('`lib/a.dart`'));
    });
  });

  group('Gemini', () {
    http.Response ok(String text) => http.Response.bytes(
      utf8.encode(
        jsonEncode({
          'candidates': [
            {
              'content': {
                'parts': [
                  {'text': 'думаю', 'thought': true},
                  {'text': text},
                ],
              },
            },
          ],
        }),
      ),
      200,
    );

    Future<(String, String)> run(MockClientHandler handler) => Gemini(
      apiKey: 'k',
      models: ['main', 'spare'],
      client: MockClient(handler),
      retryDelays: const [Duration.zero],
    ).generateJson(system: 's', prompt: 'p', schema: reviewSchema);

    test('ключ в заголовке, схема в теле, размышления отброшены', () async {
      late http.Request sent;
      final result = await run((r) async {
        sent = r;
        return ok('{"ответ":1}');
      });
      expect(result, ('{"ответ":1}', 'main'));
      expect(sent.headers['x-goog-api-key'], 'k');
      expect(sent.url.toString(), isNot(contains('key=')));
      final config = (jsonDecode(sent.body) as Map)['generationConfig'] as Map;
      expect(config['responseMimeType'], 'application/json');
      expect(config['responseSchema'], isNotNull);
    });

    test('перегрузка: повтор, затем запасная модель', () async {
      final urls = <String>[];
      final (_, model) = await run((r) async {
        urls.add(r.url.path);
        return urls.length <= 2 ? http.Response('busy', 503) : ok('{}');
      });
      expect(urls, hasLength(3));
      expect(model, 'spare');
    });

    test('400 не повторяется', () async {
      var calls = 0;
      await expectLater(
        run((_) async {
          calls++;
          return http.Response('bad', 400);
        }),
        throwsA(isA<GeminiException>()),
      );
      expect(calls, 1);
    });

    test('ответ заблокирован', () {
      expect(
        run((_) async => http.Response('{"promptFeedback":{}}', 200)),
        throwsA(isA<GeminiException>()),
      );
    });
  });
}

import 'dart:convert';
import 'dart:io';

import 'package:ai_review/diff.dart';
import 'package:ai_review/gemini.dart';
import 'package:ai_review/review.dart';

/// Читает `git diff` из stdin и печатает комментарий к PR в stdout.
///
/// ```sh
/// git diff main...HEAD | GEMINI_API_KEY=... dart run ai_review ../../CLAUDE.md
/// ```
Future<void> main(List<String> args) async {
  final env = Platform.environment;
  final apiKey = env['GEMINI_API_KEY'] ?? '';
  if (args.length != 1 || apiKey.isEmpty) {
    stderr.writeln(
      'git diff ... | GEMINI_API_KEY=... dart run ai_review <CLAUDE.md>',
    );
    exit(64);
  }

  final rules = File(args.single).readAsStringSync();
  // Не UTF-8 в diff — не повод падать: такие байты заменяются.
  final raw = await const Utf8Decoder(allowMalformed: true).bind(stdin).join();
  final diff = annotateDiff(raw);
  if (diff.isEmpty) {
    stderr.writeln('В diff нет кода для ревью.');
    return;
  }

  String or(String? value, String fallback) =>
      value == null || value.isEmpty ? fallback : value;
  final gemini = Gemini(
    apiKey: apiKey,
    models: [
      or(env['GEMINI_MODEL'], 'gemini-3.5-flash'),
      or(env['GEMINI_FALLBACK_MODEL'], 'gemini-3.5-flash-lite'),
    ],
  );
  try {
    final (json, model) = await gemini.generateJson(
      system: systemPrompt(rules),
      prompt: userPrompt(diff),
      schema: reviewSchema,
    );
    stdout.write(
      renderComment(
        parseReview(json, diff),
        diff,
        model: model,
        blobUrl: env['BLOB_URL'],
      ),
    );
  } on Exception catch (e) {
    stderr.writeln('AI-ревью не удалось: $e');
    exitCode = 1;
  } finally {
    gemini.close();
  }
}

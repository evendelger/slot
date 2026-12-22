/// Diff, подготовленный для модели, и строки, на которые можно ссылаться.
final class AnnotatedDiff {
  const AnnotatedDiff({
    required this.text,
    required this.lines,
    required this.skippedFiles,
  });

  /// Diff с номерами строк новой версии: сама модель считает их с ошибками.
  final String text;

  /// Файл → номера его строк, которые видны в diff.
  final Map<String, Set<int>> lines;

  /// Файлы, не поместившиеся в лимит. О них пишем в комментарии: молчание
  /// выглядело бы как «проверено, замечаний нет».
  final List<String> skippedFiles;

  bool get isEmpty => text.isEmpty && skippedFiles.isEmpty;
}

final _hunk = RegExp(r'^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@');

/// Размечает вывод `git diff --no-ext-diff`. Файл входит целиком или
/// не входит совсем: по обрезанному файлу модель придумала бы ошибки.
AnnotatedDiff annotateDiff(String diff, {int maxChars = 200000}) {
  final out = StringBuffer();
  final lines = <String, Set<int>>{};
  final skipped = <String>[];

  for (final file in _splitFiles(diff)) {
    final (name, text, numbers) = _annotateFile(file);
    if (name == null || numbers.isEmpty) continue; // удалён, бинарный, chmod
    if (out.length + text.length > maxChars) {
      skipped.add(name);
      continue;
    }
    out.write(text);
    lines[name] = numbers;
  }
  return AnnotatedDiff(
    text: out.toString(),
    lines: lines,
    skippedFiles: skipped,
  );
}

Iterable<List<String>> _splitFiles(String diff) sync* {
  var file = <String>[];
  for (final line in diff.split('\n')) {
    if (line.startsWith('diff --git ') && file.isNotEmpty) {
      yield file;
      file = [];
    }
    file.add(line);
  }
  if (file.isNotEmpty) yield file;
}

(String?, String, Set<int>) _annotateFile(List<String> diff) {
  String? name;
  final out = StringBuffer();
  final numbers = <int>{};
  int? next; // номер следующей строки новой версии; null — ещё заголовок

  for (final line in diff) {
    if (_hunk.firstMatch(line) case final m?) {
      next = int.parse(m.group(1)!);
      out.writeln(line);
    } else if (next == null) {
      if (line.startsWith('+++ b/')) {
        name = line.substring('+++ b/'.length).trimRight();
        out.writeln('=== $name');
      }
    } else if (line.startsWith('+') || line.startsWith(' ')) {
      out.writeln('${'$next'.padLeft(5)} $line');
      numbers.add(next);
      next++;
    } else if (line.startsWith('-')) {
      out.writeln('      $line');
    }
  }
  return (name, out.toString(), numbers);
}

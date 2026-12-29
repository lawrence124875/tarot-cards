import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarot_cards/core/journal/file_journal_store.dart';
import 'package:tarot_cards/core/journal/journal_entry.dart';

JournalEntry _entry(int n) => JournalEntry.fromLenormand(
      spreadId: 'len_one',
      cards: [n],
      now: DateTime(2026, 12, 1, 8, 0, n),
    );

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('journal_test'));
  tearDown(() async => dir.delete(recursive: true));

  test('寫入後重新開啟可讀回', () async {
    final a = FileJournalStore(directory: () async => dir);
    await a.save(_entry(1));
    await a.save(_entry(2));
    final b = FileJournalStore(directory: () async => dir);
    expect((await b.all()).length, 2);
  });

  test('檔案毀損時先另存原檔，存新紀錄不會蓋掉它', () async {
    final f = File('${dir.path}/journal.json');
    await f.writeAsString('{"entries": [ broken');
    final s = FileJournalStore(directory: () async => dir);
    expect(await s.all(), isEmpty);
    await s.save(_entry(3));
    final kept = dir.listSync().whereType<File>().where((x) => x.path.contains('journal.json.corrupt-')).toList();
    expect(kept, hasLength(1));
    expect(await kept.single.readAsString(), '{"entries": [ broken');
    expect((await FileJournalStore(directory: () async => dir).all()).length, 1);
  });

  test('一次寫檔失敗後，之後的存檔仍會寫入', () async {
    var fail = true;
    final s = FileJournalStore(directory: () async {
      if (fail) throw const FileSystemException('disk full');
      return dir;
    });
    // 第一次 _load 也會失敗 → 空清單（目錄讀不到，沒有原檔可另存）
    await expectLater(s.save(_entry(4)), throwsA(isA<FileSystemException>()));
    fail = false;
    await s.save(_entry(5));
    expect((await FileJournalStore(directory: () async => dir).all()).length, 2);
  });
}

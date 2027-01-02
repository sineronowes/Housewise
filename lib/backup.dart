import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'db.dart';
import 'files.dart';
import 'util.dart';

/// Backup file: "HWBK1\n" then entries of  [name length u32][name][data length u64][data].
/// Entries: data.json (all tables), vault.hwpv (the password vault, still encrypted)
/// and the receipt / warranty photos. No compression is needed, photos are already JPEG.
const String _magic = 'HWBK1\n';
const String _dataName = 'data.json';
const String _vaultName = 'vault.hwpv';
const List<String> _photoFolders = ['receipts', 'warranties', 'notes', 'meter_photos'];

class BadBackup implements Exception {
  const BadBackup();
}

File _vaultFile() => File(p.join(docsPath, 'vault', 'passwords.hwpv'));

Future<void> _writeEntry(IOSink sink, String name, List<int> data) async {
  final nameBytes = utf8.encode(name);
  final head = ByteData(4)..setUint32(0, nameBytes.length);
  sink.add(head.buffer.asUint8List());
  sink.add(nameBytes);
  final len = ByteData(8)..setUint64(0, data.length);
  sink.add(len.buffer.asUint8List());
  sink.add(data);
}

/// Writes a backup into the temporary folder and returns its path.
Future<String> createBackup() async {
  final tmp = await getTemporaryDirectory();
  final now = DateTime.now();
  final stamp = '${isoDate(now).replaceAll('-', '')}_'
      '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
  final out = File(p.join(tmp.path, 'housewise_backup_$stamp.hwbackup'));
  final sink = out.openWrite();
  try {
    sink.add(utf8.encode(_magic));
    final tables = await Db.dumpAll();
    final json = jsonEncode({
      'app': 'housewise',
      'version': 1,
      'created': now.toIso8601String(),
      'tables': tables,
    });
    await _writeEntry(sink, _dataName, utf8.encode(json));
    final vault = _vaultFile();
    if (await vault.exists()) {
      await _writeEntry(sink, _vaultName, await vault.readAsBytes());
    }
    for (final folder in _photoFolders) {
      final dir = Directory(p.join(docsPath, folder));
      if (!await dir.exists()) continue;
      await for (final e in dir.list()) {
        if (e is! File) continue;
        await _writeEntry(
            sink, '$folder/${p.basename(e.path)}', await e.readAsBytes());
      }
    }
  } finally {
    await sink.close();
  }
  return out.path;
}

bool _safePhotoName(String name) {
  if (name.contains('..') || name.contains('\\')) return false;
  final parts = name.split('/');
  return parts.length == 2 &&
      _photoFolders.contains(parts[0]) &&
      parts[1].isNotEmpty &&
      (parts[1].endsWith('.jpg') ||
          parts[1].endsWith('.png') ||
          parts[1].endsWith('.m4a'));
}

class _Entry {
  final String name;
  final int offset;
  final int length;
  _Entry(this.name, this.offset, this.length);
}

Future<List<_Entry>> _scan(RandomAccessFile f) async {
  final total = await f.length();
  final magic = utf8.encode(_magic);
  await f.setPosition(0);
  final head = await f.read(magic.length);
  if (head.length != magic.length) throw const BadBackup();
  for (var i = 0; i < magic.length; i++) {
    if (head[i] != magic[i]) throw const BadBackup();
  }
  final entries = <_Entry>[];
  var pos = magic.length;
  while (pos < total) {
    await f.setPosition(pos);
    final h = await f.read(4);
    if (h.length != 4) throw const BadBackup();
    final nameLen = ByteData.sublistView(h).getUint32(0);
    if (nameLen == 0 || nameLen > 300) throw const BadBackup();
    final nb = await f.read(nameLen);
    final lb = await f.read(8);
    if (nb.length != nameLen || lb.length != 8) throw const BadBackup();
    final dataLen = ByteData.sublistView(lb).getUint64(0);
    final offset = pos + 4 + nameLen + 8;
    if (offset + dataLen > total) throw const BadBackup();
    entries.add(_Entry(utf8.decode(nb), offset, dataLen));
    pos = offset + dataLen;
  }
  return entries;
}

Future<Uint8List> _read(RandomAccessFile f, _Entry e) async {
  await f.setPosition(e.offset);
  final b = await f.read(e.length);
  if (b.length != e.length) throw const BadBackup();
  return b;
}

/// Replaces all data on this phone with the backup. Throws [BadBackup] for other files.
Future<void> restoreBackup(String path) async {
  final f = await File(path).open();
  try {
    final entries = await _scan(f);
    final dataEntry = entries.where((e) => e.name == _dataName).toList();
    if (dataEntry.isEmpty) throw const BadBackup();
    Map<String, dynamic> doc;
    try {
      doc = jsonDecode(utf8.decode(await _read(f, dataEntry.first)))
          as Map<String, dynamic>;
    } catch (_) {
      throw const BadBackup();
    }
    if (doc['app'] != 'housewise') throw const BadBackup();
    final tablesRaw = doc['tables'] as Map<String, dynamic>;
    final tables = <String, List<DbRow>>{
      for (final t in Db.backupTables)
        t: [
          for (final r in (tablesRaw[t] as List<dynamic>? ?? const []))
            Map<String, Object?>.from(r as Map),
        ],
    };

    // Photos: clear old ones, then write the ones from the backup.
    for (final folder in _photoFolders) {
      final dir = Directory(p.join(docsPath, folder));
      if (await dir.exists()) await dir.delete(recursive: true);
    }
    for (final e in entries) {
      if (e.name == _vaultName) {
        final vf = _vaultFile();
        await vf.parent.create(recursive: true);
        await vf.writeAsBytes(await _read(f, e), flush: true);
      } else if (_safePhotoName(e.name)) {
        final target = File(p.join(docsPath, e.name));
        await target.parent.create(recursive: true);
        await target.writeAsBytes(await _read(f, e), flush: true);
      }
    }
    await Db.restoreAll(tables);
  } finally {
    await f.close();
  }
}

// ---------------------------------------------------------------- CSV export

String _csvCell(Object? v) {
  final s = v == null ? '' : v.toString();
  if (s.contains(',') || s.contains('"') || s.contains('\n') || s.contains('\r')) {
    return '"${s.replaceAll('"', '""')}"';
  }
  return s;
}

String toCsv(List<String> columns, List<Map<String, Object?>> rows) {
  final b = StringBuffer(columns.map(_csvCell).join(','));
  for (final r in rows) {
    b.write('\r\n');
    b.write(columns.map((c) => _csvCell(r[c])).join(','));
  }
  return b.toString();
}

/// Writes CSV files (with a UTF-8 marker so Excel shows Urdu correctly). Returns their paths.
Future<List<String>> exportCsvFiles() async {
  final tmp = await getTemporaryDirectory();
  final dir = Directory(p.join(tmp.path, 'housewise_export'));
  if (await dir.exists()) await dir.delete(recursive: true);
  await dir.create(recursive: true);
  final data = await Db.dumpAll();
  final meters = {
    for (final m in data['meters']!) (m['id'] as num).toInt(): m,
  };
  final readings = [
    for (final r in data['meter_readings']!)
      {
        'meter': meters[(r['meter_id'] as num).toInt()]?['name'],
        'type': meters[(r['meter_id'] as num).toInt()]?['type'],
        'meter_no': meters[(r['meter_id'] as num).toInt()]?['meter_no'],
        'date': r['date'],
        'value': r['value'],
        'note': r['note'],
      },
  ];
  final files = <String, String>{
    'transactions.csv': toCsv(
        ['date', 'type', 'category', 'amount', 'note'], data['transactions']!),
    'bills.csv': toCsv(
        ['month', 'type', 'units', 'amount', 'due', 'paid', 'note'], data['bills']!),
    'meter_readings.csv':
        toCsv(['meter', 'type', 'meter_no', 'date', 'value', 'note'], readings),
    'receipts.csv': toCsv(
        ['date', 'title', 'store', 'amount', 'category', 'note'], data['receipts']!),
    'warranties.csv': toCsv([
      'item', 'brand', 'store', 'serial', 'purchase', 'months', 'expiry', 'note'
    ], data['warranties']!),
  };
  final paths = <String>[];
  for (final e in files.entries) {
    final f = File(p.join(dir.path, e.key));
    await f.writeAsBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(e.value)]);
    paths.add(f.path);
  }
  return paths;
}

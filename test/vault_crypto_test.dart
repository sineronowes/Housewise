import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:housewise/vault_crypto.dart';

void main() {
  test('vault round trip, wrong password and tampering', () async {
    final s = await createVault('correct horse', iterations: 2000);
    s.items.add({'site': 'bank', 'user': 'ali', 'pass': 'p@ss'});
    final bytes = await sealVault(s);

    final back = await openVault(bytes, 'correct horse');
    expect(back.items.length, 1);
    expect(back.items.first['pass'], 'p@ss');

    await expectLater(openVault(bytes, 'wrong'), throwsA(isA<WrongPassword>()));

    final bad = Uint8List.fromList(bytes);
    bad[bad.length - 3] ^= 0x55;
    await expectLater(
        openVault(bad, 'correct horse'), throwsA(isA<WrongPassword>()));

    await expectLater(openVault(Uint8List(10), 'x'), throwsA(isA<FormatException>()));
  });

  test('changing the master password', () async {
    final s = await createVault('one', iterations: 2000);
    s.items.add({'site': 'a'});
    final s2 = await changePassword(s, 'two');
    final bytes = await sealVault(s2);
    await expectLater(openVault(bytes, 'one'), throwsA(isA<WrongPassword>()));
    expect((await openVault(bytes, 'two')).items.length, 1);
  });

  test('generated password has the requested length', () {
    expect(generatePassword(length: 20).length, 20);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:sensory_pin_app/services/pin_hash_helper.dart';

void main() {
  test('hashes PIN deterministically and never returns plaintext', () {
    final hash1 = PinHashHelper.hashPin('1234');
    final hash2 = PinHashHelper.hashPin('1234');
    expect(hash1, hash2);
    expect(PinHashHelper.isHashed(hash1), isTrue);
    expect(hash1.contains('1234'), isFalse);
    expect(PinHashHelper.hashPin(hash1), hash1); // idempotent
  });

  test('verifies both hashed and legacy plaintext PINs safely', () {
    final hash = PinHashHelper.hashPin('4321');
    expect(PinHashHelper.verifyPin('4321', hash), isTrue);
    expect(PinHashHelper.verifyPin('0000', hash), isFalse);
    expect(PinHashHelper.verifyPin('4321', '4321'), isTrue);
    expect(PinHashHelper.verifyPin('', hash), isFalse);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:x_browser/services/auth_service.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('PIN format validation accepts 4 to 6 digits only', () {
    expect(AuthService.isValidPinFormat('1234'), isTrue);
    expect(AuthService.isValidPinFormat('098765'), isTrue);
    expect(AuthService.isValidPinFormat('123'), isFalse);
    expect(AuthService.isValidPinFormat('1234567'), isFalse);
    expect(AuthService.isValidPinFormat('12ab'), isFalse);
  });

  test('extractBrowserTriggerPin parses plain PIN and #PIN', () {
    expect(AuthService.extractBrowserTriggerPin('2580'), '2580');
    expect(AuthService.extractBrowserTriggerPin('#2580'), '2580');
    expect(AuthService.extractBrowserTriggerPin('  #123456  '), '123456');
    expect(AuthService.extractBrowserTriggerPin('https://bing.com'), isNull);
    expect(AuthService.extractBrowserTriggerPin('#abc'), isNull);
  });

  test('setPin, verifyPin, and changePin work with salted hashes', () async {
    final prefs = await SharedPreferences.getInstance();
    final auth = AuthService(prefs: prefs);

    expect(await auth.hasPin(), isFalse);
    await auth.setPin('1357');
    expect(await auth.hasPin(), isTrue);

    expect(await auth.verifyPin('1357'), isTrue);
    expect(await auth.verifyPin('2468'), isFalse);

    expect(await auth.changePin('0000', '2468'), isFalse);
    expect(await auth.changePin('1357', '2468'), isTrue);
    expect(await auth.verifyPin('1357'), isFalse);
    expect(await auth.verifyPin('2468'), isTrue);
  });
}

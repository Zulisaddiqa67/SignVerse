import 'package:flutter_test/flutter_test.dart';
import 'package:signverse/services/auth_service.dart';

void main() {
  test('email format validation rejects malformed addresses', () {
    expect(AuthService.hasValidEmailFormat(''), isFalse);
    expect(AuthService.hasValidEmailFormat('person'), isFalse);
    expect(AuthService.hasValidEmailFormat('person@localhost'), isFalse);
    expect(AuthService.hasValidEmailFormat('first..last@example.com'), isFalse);
    expect(AuthService.hasValidEmailFormat(' person@example.com '), isTrue);
    expect(AuthService.hasValidEmailFormat('person+tag@example.co.uk'), isTrue);
  });
}

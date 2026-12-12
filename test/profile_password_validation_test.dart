import 'package:flutter_test/flutter_test.dart';
import 'package:rongsokku_mobile/screens/warga/profil.dart';

void main() {
  test('password change fields may remain empty', () {
    expect(
      profilePasswordValidationError(
        oldPassword: '',
        newPassword: '',
        confirmation: '',
      ),
      isNull,
    );
  });

  test('new password must contain at least eight characters', () {
    expect(
      profilePasswordValidationError(
        oldPassword: 'OldPass123!',
        newPassword: 'short',
        confirmation: 'short',
      ),
      'Kata sandi baru minimal 8 karakter.',
    );
  });

  test('old password is required when the new password is provided', () {
    expect(
      profilePasswordValidationError(
        oldPassword: '',
        newPassword: 'NewPass123!',
        confirmation: 'NewPass123!',
      ),
      'Kata sandi lama wajib diisi.',
    );
  });

  test('confirmation must match the new password', () {
    expect(
      profilePasswordValidationError(
        oldPassword: 'OldPass123!',
        newPassword: 'NewPass123!',
        confirmation: 'Different123!',
      ),
      'Konfirmasi kata sandi baru tidak sama.',
    );
  });

  test('valid password change is accepted', () {
    expect(
      profilePasswordValidationError(
        oldPassword: 'OldPass123!',
        newPassword: 'NewPass123!',
        confirmation: 'NewPass123!',
      ),
      isNull,
    );
  });
}

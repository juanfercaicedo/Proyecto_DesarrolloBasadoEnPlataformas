import { module, test } from 'qunit';
import {
  validateCustomerLogin,
  validateCustomerRegistration,
} from '../../app/utils/customer-account-validation';

module('Unit | Utility | customer account validation', function () {
  test('accepts valid normalized account values', function (assert) {
    assert.deepEqual(
      validateCustomerRegistration({
        name: ' Ana ',
        surname: ' Pérez ',
        email: ' ANA@example.com ',
        phone: '3001234567',
        password: 'contraseña-segura',
        passwordConfirmation: 'contraseña-segura',
      }),
      {},
    );
    assert.deepEqual(
      validateCustomerLogin({
        email: ' ANA@example.com ',
        password: 'contraseña-segura',
      }),
      {},
    );
  });

  test('accepts a 72-byte UTF-8 password', function (assert) {
    const password = 'é'.repeat(36);

    assert.deepEqual(
      validateCustomerRegistration({
        name: 'Ana',
        surname: 'Pérez',
        email: 'ana@example.com',
        phone: '3001234567',
        password,
        passwordConfirmation: password,
      }),
      {},
    );
  });

  test('rejects invalid fields and UTF-8 password overflow', function (assert) {
    const errors = validateCustomerRegistration({
      name: ' ',
      surname: 'P',
      email: 'not-an-email',
      phone: '300 123 4567',
      password: 'é'.repeat(37),
      passwordConfirmation: 'otra-contraseña',
    });

    assert.true(Boolean(errors.name));
    assert.true(Boolean(errors.surname));
    assert.true(Boolean(errors.email));
    assert.true(Boolean(errors.phone));
    assert.match(errors.password, /72 bytes en UTF-8/);
    assert.match(errors.passwordConfirmation, /no coinciden/);
  });

  test('requires a 12-character registration password', function (assert) {
    const errors = validateCustomerRegistration({
      name: 'Ana',
      surname: 'Pérez',
      email: 'ana@example.com',
      phone: '3001234567',
      password: 'x'.repeat(11),
      passwordConfirmation: 'x'.repeat(11),
    });

    assert.match(errors.password, /12 caracteres/);
  });

  test('validates login email and password length', function (assert) {
    const errors = validateCustomerLogin({
      email: 'correo-inválido',
      password: 'x'.repeat(73),
    });

    assert.true(Boolean(errors.email));
    assert.match(errors.password, /72 caracteres/);
  });
});

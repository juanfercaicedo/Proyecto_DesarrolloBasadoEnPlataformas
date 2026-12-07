const emailPattern = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const phonePattern = /^[0-9]{7,15}$/;

function validateEmail(value) {
  const email = typeof value === 'string' ? value.trim() : '';
  if (!email || email.length > 254 || !emailPattern.test(email)) {
    return 'Ingresa un correo electrónico válido.';
  }
  return '';
}

export function validateCustomerLogin({ email, password } = {}) {
  const errors = {};
  const emailError = validateEmail(email);
  const loginPassword = typeof password === 'string' ? password : '';

  if (emailError) errors.email = emailError;
  if (!loginPassword) {
    errors.password = 'Ingresa tu contraseña.';
  } else if (loginPassword.length > 72) {
    errors.password = 'La contraseña no puede superar 72 caracteres.';
  }

  return errors;
}

export function validateCustomerRegistration({
  name,
  surname,
  email,
  phone,
  password,
  passwordConfirmation,
} = {}) {
  const errors = {};
  const names = typeof name === 'string' ? name.trim() : '';
  const surnames = typeof surname === 'string' ? surname.trim() : '';
  const phoneNumber = typeof phone === 'string' ? phone.trim() : '';
  const registrationPassword = typeof password === 'string' ? password : '';
  const confirmation =
    typeof passwordConfirmation === 'string' ? passwordConfirmation : '';
  const emailError = validateEmail(email);

  if (names.length < 2 || names.length > 100) {
    errors.name = 'Ingresa nombres de entre 2 y 100 caracteres.';
  }
  if (surnames.length < 2 || surnames.length > 100) {
    errors.surname = 'Ingresa apellidos de entre 2 y 100 caracteres.';
  }
  if (emailError) errors.email = emailError;
  if (!phonePattern.test(phoneNumber)) {
    errors.phone = 'El teléfono debe tener entre 7 y 15 dígitos, sin espacios.';
  }
  if (registrationPassword.length < 12) {
    errors.password = 'La contraseña debe tener al menos 12 caracteres.';
  } else if (new TextEncoder().encode(registrationPassword).length > 72) {
    errors.password = 'La contraseña no puede superar 72 bytes en UTF-8.';
  }
  if (!confirmation) {
    errors.passwordConfirmation = 'Confirma tu contraseña.';
  } else if (confirmation !== registrationPassword) {
    errors.passwordConfirmation = 'Las contraseñas no coinciden.';
  }

  return errors;
}

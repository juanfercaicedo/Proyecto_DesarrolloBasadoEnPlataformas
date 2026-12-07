import Component from '@glimmer/component';
import { action } from '@ember/object';
import { LinkTo } from '@ember/routing';
import { tracked } from '@glimmer/tracking';
import { pageTitle } from 'ember-page-title';
import { on } from '@ember/modifier';
import apiBaseUrl from '../utils/api-base-url';
import {
  validateCustomerLogin,
  validateCustomerRegistration,
} from '../utils/customer-account-validation';
const tokenKey = 'brasa-viva-customer-session';

async function parseResponse(response) {
  if (response.status === 204) return null;
  let result;
  try {
    result = await response.json();
  } catch {
    throw new Error('El servidor devolvió una respuesta inválida.');
  }
  if (!response.ok) throw new Error(result?.error || 'No fue posible completar la solicitud.');
  return result;
}

export default class AccountPage extends Component {
  @tracked token = '';
  @tracked user = null;
  @tracked addresses = [];
  @tracked orders = [];
  @tracked isLoading = false;
  @tracked isSaving = false;
  @tracked authMode = 'login';
  @tracked loginEmail = '';
  @tracked loginPassword = '';
  @tracked loginPasswordVisible = false;
  @tracked loginErrors = {};
  @tracked loginTouchedFields = [];
  @tracked registerName = '';
  @tracked registerSurname = '';
  @tracked registerEmail = '';
  @tracked registerPhone = '';
  @tracked registerPassword = '';
  @tracked registerPasswordConfirmation = '';
  @tracked registerPasswordVisible = false;
  @tracked registerPasswordConfirmationVisible = false;
  @tracked registerErrors = {};
  @tracked registerTouchedFields = [];
  @tracked addressLabel = '';
  @tracked addressValue = '';
  @tracked addressReference = '';
  @tracked editingAddressId = null;
  @tracked authMessage = '';
  @tracked addressMessage = '';
  @tracked globalMessage = '';
  @tracked messageIsError = false;

  constructor(owner, args) {
    super(owner, args);
    this.restoreSession();
  }

  get isAuthenticated() {
    return Boolean(this.token && this.user);
  }

  get isLoginMode() {
    return this.authMode === 'login';
  }

  get isRegisterMode() {
    return this.authMode === 'register';
  }

  get addressSubmitLabel() {
    return this.editingAddressId ? 'Guardar cambios' : 'Agregar dirección';
  }

  @action
  setAuthMode(mode) {
    if (mode !== 'login' && mode !== 'register') return;
    this.authMode = mode;
    this.authMessage = '';
    this.loginErrors = {};
    this.loginTouchedFields = [];
    this.registerErrors = {};
    this.registerTouchedFields = [];
  }

  @action
  updateAuthField(form, field, event) {
    const properties = form === 'login'
      ? { email: 'loginEmail', password: 'loginPassword' }
      : {
          name: 'registerName',
          surname: 'registerSurname',
          email: 'registerEmail',
          phone: 'registerPhone',
          password: 'registerPassword',
          passwordConfirmation: 'registerPasswordConfirmation',
        };
    const property = properties[field];
    if (!property) return;

    this[property] = event.target.value;
    this.authMessage = '';
    const touchedFields = form === 'login'
      ? this.loginTouchedFields
      : this.registerTouchedFields;
    if (touchedFields.includes(field)) this.refreshAuthErrors(form);
  }

  @action
  touchAuthField(form, field) {
    const touchedProperty = form === 'login'
      ? 'loginTouchedFields'
      : 'registerTouchedFields';
    const touchedFields = this[touchedProperty];
    if (!touchedFields.includes(field)) {
      this[touchedProperty] = [...touchedFields, field];
    }
    this.refreshAuthErrors(form);
  }

  refreshAuthErrors(form) {
    const isLogin = form === 'login';
    const allErrors = isLogin
      ? validateCustomerLogin({
          email: this.loginEmail,
          password: this.loginPassword,
        })
      : validateCustomerRegistration({
          name: this.registerName,
          surname: this.registerSurname,
          email: this.registerEmail,
          phone: this.registerPhone,
          password: this.registerPassword,
          passwordConfirmation: this.registerPasswordConfirmation,
        });
    const touchedFields = isLogin
      ? this.loginTouchedFields
      : this.registerTouchedFields;
    const visibleErrors = Object.fromEntries(
      Object.entries(allErrors).filter(([field]) => touchedFields.includes(field)),
    );

    if (isLogin) {
      this.loginErrors = visibleErrors;
    } else {
      this.registerErrors = visibleErrors;
    }
  }

  validateAuthForm(form, formElement) {
    const isLogin = form === 'login';
    const fields = isLogin
      ? ['email', 'password']
      : ['name', 'surname', 'email', 'phone', 'password', 'passwordConfirmation'];
    const errors = isLogin
      ? validateCustomerLogin({
          email: this.loginEmail,
          password: this.loginPassword,
        })
      : validateCustomerRegistration({
          name: this.registerName,
          surname: this.registerSurname,
          email: this.registerEmail,
          phone: this.registerPhone,
          password: this.registerPassword,
          passwordConfirmation: this.registerPasswordConfirmation,
        });

    if (isLogin) {
      this.loginTouchedFields = fields;
      this.loginErrors = errors;
    } else {
      this.registerTouchedFields = fields;
      this.registerErrors = errors;
    }

    const firstInvalidField = Object.keys(errors)[0];
    if (firstInvalidField) {
      formElement.querySelector(`[name="${firstInvalidField}"]`)?.focus();
      return false;
    }
    return true;
  }

  @action
  toggleLoginPasswordVisibility() {
    this.loginPasswordVisible = !this.loginPasswordVisible;
  }

  @action
  toggleRegisterPasswordVisibility() {
    this.registerPasswordVisible = !this.registerPasswordVisible;
  }

  @action
  toggleRegisterPasswordConfirmationVisibility() {
    this.registerPasswordConfirmationVisible =
      !this.registerPasswordConfirmationVisible;
  }

  @action
  updateField(field, event) {
    this[field] = event.target.value;
  }

  async request(path, { method = 'GET', body, authenticated = true } = {}) {
    const headers = {};
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    if (authenticated && this.token) headers.Authorization = `Bearer ${this.token}`;
    const response = await fetch(`${apiBaseUrl}${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    if (response.status === 401 && authenticated) this.clearSession();
    return parseResponse(response);
  }

  @action
  async login(event) {
    event.preventDefault();
    this.authMessage = '';
    if (!this.validateAuthForm('login', event.currentTarget)) return;
    this.isSaving = true;
    try {
      const result = await this.request('/customer/session', {
        method: 'POST',
        authenticated: false,
        body: {
          email: this.loginEmail.trim().toLowerCase(),
          password: this.loginPassword,
        },
      });
      this.saveSession(result);
      this.loginPassword = '';
      this.loginErrors = {};
      this.loginTouchedFields = [];
      await this.loadDashboard();
    } catch (error) {
      this.authMessage = error.message;
    } finally {
      this.isSaving = false;
    }
  }

  @action
  async register(event) {
    event.preventDefault();
    this.authMessage = '';
    if (!this.validateAuthForm('register', event.currentTarget)) return;
    this.isSaving = true;
    try {
      const result = await this.request('/customer/register', {
        method: 'POST',
        authenticated: false,
        body: {
          name: this.registerName.trim(),
          surname: this.registerSurname.trim(),
          email: this.registerEmail.trim().toLowerCase(),
          phone: this.registerPhone.trim(),
          password: this.registerPassword,
        },
      });
      this.saveSession(result);
      this.registerPassword = '';
      this.registerPasswordConfirmation = '';
      this.registerErrors = {};
      this.registerTouchedFields = [];
      await this.loadDashboard();
    } catch (error) {
      this.authMessage = error.message;
    } finally {
      this.isSaving = false;
    }
  }

  saveSession(result) {
    if (typeof result?.token !== 'string' || typeof result.user?.name !== 'string') {
      throw new Error('El servidor devolvió una sesión de cliente inválida.');
    }
    this.token = result.token;
    this.user = result.user;
    window.sessionStorage.setItem(tokenKey, result.token);
  }

  async restoreSession() {
    const token = window.sessionStorage.getItem(tokenKey);
    if (!token) return;
    this.token = token;
    try {
      await this.loadDashboard();
    } catch (error) {
      this.clearSession();
      this.authMessage = error.message;
    }
  }

  async loadDashboard() {
    this.isLoading = true;
    try {
      const [session, addresses, orders] = await Promise.all([
        this.request('/customer/session'),
        this.request('/customer/addresses'),
        this.request('/customer/orders'),
      ]);
      this.user = session.user;
      this.addresses = addresses.data;
      this.orders = orders.data;
      this.authMessage = '';
    } finally {
      this.isLoading = false;
    }
  }

  @action
  async saveAddress(event) {
    event.preventDefault();
    this.addressMessage = '';
    this.isSaving = true;
    try {
      const path = this.editingAddressId
        ? `/customer/addresses/${this.editingAddressId}`
        : '/customer/addresses';
      await this.request(path, {
        method: this.editingAddressId ? 'PATCH' : 'POST',
        body: {
          label: this.addressLabel,
          address: this.addressValue,
          reference: this.addressReference,
        },
      });
      this.resetAddressForm();
      this.addresses = (await this.request('/customer/addresses')).data;
      this.showGlobalMessage('Dirección guardada.');
    } catch (error) {
      this.addressMessage = error.message;
    } finally {
      this.isSaving = false;
    }
  }

  @action
  editAddress(address) {
    this.editingAddressId = address.id;
    this.addressLabel = address.label;
    this.addressValue = address.address;
    this.addressReference = address.reference || '';
    this.addressMessage = '';
  }

  @action
  async deleteAddress(address) {
    if (!window.confirm(`¿Eliminar la dirección “${address.label}”?`)) return;
    try {
      await this.request(`/customer/addresses/${address.id}`, { method: 'DELETE' });
      this.addresses = (await this.request('/customer/addresses')).data;
      this.showGlobalMessage('Dirección eliminada.');
    } catch (error) {
      this.showGlobalMessage(error.message, true);
    }
  }

  @action
  resetAddressForm() {
    this.editingAddressId = null;
    this.addressLabel = '';
    this.addressValue = '';
    this.addressReference = '';
    this.addressMessage = '';
  }

  @action
  logout() {
    this.clearSession();
    this.authMessage = 'Cerraste sesión.';
  }

  clearSession() {
    this.token = '';
    this.user = null;
    this.addresses = [];
    this.orders = [];
    window.sessionStorage.removeItem(tokenKey);
  }

  showGlobalMessage(message, isError = false) {
    this.globalMessage = message;
    this.messageIsError = isError;
  }

  @action
  formatDate(value) {
    return new Intl.DateTimeFormat('es-CO', {
      dateStyle: 'medium',
      timeStyle: 'short',
    }).format(new Date(value));
  }

  @action
  formatCurrency(value) {
    return new Intl.NumberFormat('en-US', {
      style: 'currency',
      currency: 'USD',
      minimumFractionDigits: 2,
    }).format(Number(value) || 0);
  }

<template>
  {{pageTitle "Mi cuenta | Brasa Viva"}}
  <main class="ember-account">
    <header class="ember-account-header">
      <LinkTo class="ember-admin-brand" @route="index">Brasa <strong>Viva</strong><span>Mi cuenta</span></LinkTo>
      <LinkTo class="account-back-link" @route="index">Volver a la tienda</LinkTo>
    </header>

    {{#if this.isAuthenticated}}
      <section class="ember-account-dashboard">
        <div class="account-welcome">
          <div><p class="admin-kicker">Tu perfil</p><h1>Hola, {{this.user.name}}</h1><p>{{this.user.email}}</p></div>
          <button type="button" class="account-secondary-button" {{on "click" this.logout}}>Cerrar sesión</button>
        </div>
        {{#if this.globalMessage}}<p class="ember-account-message {{if this.messageIsError 'is-error'}}" role="status">{{this.globalMessage}}</p>{{/if}}
        {{#if this.isLoading}}<p class="admin-empty">Cargando tu cuenta…</p>{{else}}
          <div class="ember-account-grid">
            <section class="account-card">
              <p class="admin-kicker">Para llegar más rápido</p><h2>Direcciones frecuentes</h2>
              <form class="account-form" {{on "submit" this.saveAddress}}>
                <label class="admin-field">Nombre<input type="text" value={{this.addressLabel}} minlength="2" maxlength="40" placeholder="Casa, trabajo…" required {{on "input" (fn this.updateField "addressLabel")}}></label>
                <label class="admin-field">Dirección<input type="text" value={{this.addressValue}} minlength="5" maxlength="255" required {{on "input" (fn this.updateField "addressValue")}}></label>
                <label class="admin-field">Referencia (opcional)<input type="text" value={{this.addressReference}} maxlength="180" {{on "input" (fn this.updateField "addressReference")}}></label>
                {{#if this.addressMessage}}<p class="ember-account-message is-error" role="alert">{{this.addressMessage}}</p>{{/if}}
                <div class="account-form-actions"><button class="admin-primary-button" type="submit" disabled={{this.isSaving}}>{{this.addressSubmitLabel}}</button>{{#if this.editingAddressId}}<button type="button" class="account-secondary-button" {{on "click" this.resetAddressForm}}>Cancelar</button>{{/if}}</div>
              </form>
              <ul class="address-list">
                {{#each this.addresses as |address|}}
                  <li class="address-item"><div><h3>{{address.label}}</h3><p>{{address.address}}</p>{{#if address.reference}}<p>Referencia: {{address.reference}}</p>{{/if}}</div><div class="address-item-actions"><button type="button" {{on "click" (fn this.editAddress address)}}>Editar</button><button type="button" {{on "click" (fn this.deleteAddress address)}}>Eliminar</button></div></li>
                {{else}}<li class="account-empty">Aún no tienes direcciones guardadas.</li>{{/each}}
              </ul>
            </section>
            <section class="account-card">
              <p class="admin-kicker">Tus compras</p><h2>Pedidos anteriores</h2><p class="account-note">Se muestran tus 50 pedidos más recientes realizados con la cuenta.</p>
              <div class="customer-order-list">
                {{#each this.orders as |order|}}
                  <article class="customer-order"><div class="customer-order-heading"><strong>Pedido #{{order.id}}</strong><span>{{this.formatDate order.createdAt}}</span></div><p>{{order.status}} · {{order.mode}} · {{this.formatCurrency order.total}}</p><ul>{{#each order.items as |item|}}<li>{{item.quantity}} × {{item.name}}</li>{{/each}}</ul>{{#if order.address}}<p>Entrega: {{order.address}}</p>{{/if}}</article>
                {{else}}<p class="account-empty">Tus pedidos realizados con la cuenta aparecerán aquí. También puedes comprar como invitado.</p>{{/each}}
              </div>
            </section>
          </div>
        {{/if}}
      </section>
    {{else}}
      <section class="account-intro">
        <p class="admin-kicker">Brasa Viva</p>
        <h1>Tu cuenta,<br><em>tu pedido.</em></h1>
        <p>Guarda tus direcciones frecuentes y consulta tus compras hechas con tu cuenta.</p>
      </section>
      <section class="account-auth-container" aria-label="Acceso a tu cuenta">
        {{#if this.authMessage}}<p class="ember-account-message is-error" role="alert">{{this.authMessage}}</p>{{/if}}
        <div class="account-auth-switch" role="group" aria-label="Elige una opción">
          <button
            type="button"
            class={{if this.isLoginMode "account-auth-option is-current" "account-auth-option"}}
            aria-pressed={{this.isLoginMode}}
            {{on "click" (fn this.setAuthMode "login")}}
          >Iniciar sesión</button>
          <button
            type="button"
            class={{if this.isRegisterMode "account-auth-option is-current" "account-auth-option"}}
            aria-pressed={{this.isRegisterMode}}
            {{on "click" (fn this.setAuthMode "register")}}
          >Crear cuenta</button>
        </div>
        {{#if this.isLoginMode}}
          <form
            class="account-card account-form account-auth-form"
            aria-label="Iniciar sesión"
            novalidate
            {{on "submit" this.login}}
          >
            <p class="admin-kicker">Bienvenido de vuelta</p>
            <h2>Iniciar sesión</h2>
            <p class="account-form-description">Todos los campos son obligatorios. Ingresa para consultar tus pedidos y guardar tus direcciones.</p>
            <div class={{if this.loginErrors.email "admin-field has-error" "admin-field"}}>
              <label for="login-email">Correo electrónico</label>
              <input
                id="login-email"
                name="email"
                type="email"
                value={{this.loginEmail}}
                maxlength="254"
                autocomplete="email"
                autocapitalize="none"
                spellcheck="false"
                required
                aria-invalid={{if this.loginErrors.email "true" "false"}}
                aria-describedby={{if this.loginErrors.email "login-email-error" "login-email-help"}}
                {{on "input" (fn this.updateAuthField "login" "email")}}
                {{on "blur" (fn this.touchAuthField "login" "email")}}
              >
              <small id="login-email-help" class="account-field-help">Usa el correo asociado a tu cuenta.</small>
              {{#if this.loginErrors.email}}<small id="login-email-error" class="account-field-error" aria-live="polite">{{this.loginErrors.email}}</small>{{/if}}
            </div>
            <div class={{if this.loginErrors.password "admin-field has-error" "admin-field"}}>
              <label for="login-password">Contraseña</label>
              <span class="account-password-control">
                <input
                  id="login-password"
                  name="password"
                  type={{if this.loginPasswordVisible "text" "password"}}
                  value={{this.loginPassword}}
                  maxlength="72"
                  autocomplete="current-password"
                  required
                  aria-invalid={{if this.loginErrors.password "true" "false"}}
                  aria-describedby={{if this.loginErrors.password "login-password-error" "login-password-help"}}
                  {{on "input" (fn this.updateAuthField "login" "password")}}
                  {{on "blur" (fn this.touchAuthField "login" "password")}}
                >
                <button
                  class="account-password-toggle"
                  type="button"
                  aria-pressed={{this.loginPasswordVisible}}
                  aria-label={{if this.loginPasswordVisible "Ocultar contraseña" "Mostrar contraseña"}}
                  {{on "click" this.toggleLoginPasswordVisibility}}
                >{{if this.loginPasswordVisible "Ocultar" "Mostrar"}}</button>
              </span>
              <small id="login-password-help" class="account-field-help">La contraseña distingue mayúsculas y minúsculas.</small>
              {{#if this.loginErrors.password}}<small id="login-password-error" class="account-field-error" aria-live="polite">{{this.loginErrors.password}}</small>{{/if}}
            </div>
            <button class="admin-primary-button account-submit-button" type="submit" disabled={{this.isSaving}} aria-busy={{this.isSaving}}>
              {{if this.isSaving "Ingresando…" "Entrar a mi cuenta"}}
            </button>
            <p class="account-auth-footer">
              ¿Aún no tienes cuenta?
              <button type="button" class="account-inline-link" {{on "click" (fn this.setAuthMode "register")}}>Crear una cuenta</button>
            </p>
          </form>
        {{else}}
          <form
            class="account-card account-form account-auth-form"
            aria-label="Crear cuenta"
            novalidate
            {{on "submit" this.register}}
          >
            <p class="admin-kicker">Para tus próximas compras</p>
            <h2>Crear cuenta</h2>
            <p class="account-form-description">Todos los campos son obligatorios. Completa tus datos para guardar direcciones y consultar pedidos.</p>
            <button class="admin-primary-button account-submit-button" type="submit" disabled={{this.isSaving}} aria-busy={{this.isSaving}}>
              {{if this.isSaving "Creando cuenta…" "Crear Cuenta"}}
            </button>
            <h3 class="account-fieldset-title">Tus datos</h3>
            <div class={{if this.registerErrors.name "admin-field has-error" "admin-field"}}>
              <label for="register-name">Nombres</label>
              <input
                id="register-name"
                name="name"
                type="text"
                value={{this.registerName}}
                minlength="2"
                maxlength="100"
                autocomplete="given-name"
                required
                aria-invalid={{if this.registerErrors.name "true" "false"}}
                aria-describedby={{if this.registerErrors.name "register-name-error" "register-name-help"}}
                {{on "input" (fn this.updateAuthField "register" "name")}}
                {{on "blur" (fn this.touchAuthField "register" "name")}}
              >
              <small id="register-name-help" class="account-field-help">Entre 2 y 100 caracteres.</small>
              {{#if this.registerErrors.name}}<small id="register-name-error" class="account-field-error" aria-live="polite">{{this.registerErrors.name}}</small>{{/if}}
            </div>
            <div class={{if this.registerErrors.surname "admin-field has-error" "admin-field"}}>
              <label for="register-surname">Apellidos</label>
              <input
                id="register-surname"
                name="surname"
                type="text"
                value={{this.registerSurname}}
                minlength="2"
                maxlength="100"
                autocomplete="family-name"
                required
                aria-invalid={{if this.registerErrors.surname "true" "false"}}
                aria-describedby={{if this.registerErrors.surname "register-surname-error" "register-surname-help"}}
                {{on "input" (fn this.updateAuthField "register" "surname")}}
                {{on "blur" (fn this.touchAuthField "register" "surname")}}
              >
              <small id="register-surname-help" class="account-field-help">Entre 2 y 100 caracteres.</small>
              {{#if this.registerErrors.surname}}<small id="register-surname-error" class="account-field-error" aria-live="polite">{{this.registerErrors.surname}}</small>{{/if}}
            </div>
            <div class={{if this.registerErrors.email "admin-field has-error" "admin-field"}}>
              <label for="register-email">Correo electrónico</label>
              <input
                id="register-email"
                name="email"
                type="email"
                value={{this.registerEmail}}
                maxlength="254"
                autocomplete="email"
                autocapitalize="none"
                spellcheck="false"
                required
                aria-invalid={{if this.registerErrors.email "true" "false"}}
                aria-describedby={{if this.registerErrors.email "register-email-error" "register-email-help"}}
                {{on "input" (fn this.updateAuthField "register" "email")}}
                {{on "blur" (fn this.touchAuthField "register" "email")}}
              >
              <small id="register-email-help" class="account-field-help">Debe tener un formato válido y no superar 254 caracteres.</small>
              {{#if this.registerErrors.email}}<small id="register-email-error" class="account-field-error" aria-live="polite">{{this.registerErrors.email}}</small>{{/if}}
            </div>
            <div class={{if this.registerErrors.phone "admin-field has-error" "admin-field"}}>
              <label for="register-phone">Teléfono</label>
              <input
                id="register-phone"
                name="phone"
                type="tel"
                inputmode="numeric"
                value={{this.registerPhone}}
                pattern="[0-9]{7,15}"
                minlength="7"
                maxlength="15"
                autocomplete="tel"
                placeholder="3001234567"
                required
                aria-invalid={{if this.registerErrors.phone "true" "false"}}
                aria-describedby={{if this.registerErrors.phone "register-phone-error" "register-phone-help"}}
                {{on "input" (fn this.updateAuthField "register" "phone")}}
                {{on "blur" (fn this.touchAuthField "register" "phone")}}
              >
              <small id="register-phone-help" class="account-field-help">Escribe entre 7 y 15 dígitos, sin espacios ni guiones.</small>
              {{#if this.registerErrors.phone}}<small id="register-phone-error" class="account-field-error" aria-live="polite">{{this.registerErrors.phone}}</small>{{/if}}
            </div>
            <h3 class="account-fieldset-title">Seguridad de tu cuenta</h3>
            <div class={{if this.registerErrors.password "admin-field has-error" "admin-field"}}>
              <label for="register-password">Contraseña</label>
              <span class="account-password-control">
                <input
                  id="register-password"
                  name="password"
                  type={{if this.registerPasswordVisible "text" "password"}}
                  value={{this.registerPassword}}
                  minlength="12"
                  autocomplete="new-password"
                  required
                  aria-invalid={{if this.registerErrors.password "true" "false"}}
                  aria-describedby={{if this.registerErrors.password "register-password-error" "register-password-help"}}
                  {{on "input" (fn this.updateAuthField "register" "password")}}
                  {{on "blur" (fn this.touchAuthField "register" "password")}}
                >
                <button
                  class="account-password-toggle"
                  type="button"
                  aria-pressed={{this.registerPasswordVisible}}
                  aria-label={{if this.registerPasswordVisible "Ocultar contraseña" "Mostrar contraseña"}}
                  {{on "click" this.toggleRegisterPasswordVisibility}}
                >{{if this.registerPasswordVisible "Ocultar" "Mostrar"}}</button>
              </span>
              <small id="register-password-help" class="account-field-help">Usa al menos 12 caracteres. El límite es 72 bytes UTF-8.</small>
              {{#if this.registerErrors.password}}<small id="register-password-error" class="account-field-error" aria-live="polite">{{this.registerErrors.password}}</small>{{/if}}
            </div>
            <div class={{if this.registerErrors.passwordConfirmation "admin-field has-error" "admin-field"}}>
              <label for="register-password-confirmation">Confirmar contraseña</label>
              <span class="account-password-control">
                <input
                  id="register-password-confirmation"
                  name="passwordConfirmation"
                  type={{if this.registerPasswordConfirmationVisible "text" "password"}}
                  value={{this.registerPasswordConfirmation}}
                  autocomplete="new-password"
                  required
                  aria-invalid={{if this.registerErrors.passwordConfirmation "true" "false"}}
                  aria-describedby={{if this.registerErrors.passwordConfirmation "register-confirmation-error" "register-confirmation-help"}}
                  {{on "input" (fn this.updateAuthField "register" "passwordConfirmation")}}
                  {{on "blur" (fn this.touchAuthField "register" "passwordConfirmation")}}
                >
                <button
                  class="account-password-toggle"
                  type="button"
                  aria-pressed={{this.registerPasswordConfirmationVisible}}
                  aria-label={{if this.registerPasswordConfirmationVisible "Ocultar confirmación" "Mostrar confirmación"}}
                  {{on "click" this.toggleRegisterPasswordConfirmationVisibility}}
                >{{if this.registerPasswordConfirmationVisible "Ocultar" "Mostrar"}}</button>
              </span>
              <small id="register-confirmation-help" class="account-field-help">Escribe nuevamente la misma contraseña.</small>
              {{#if this.registerErrors.passwordConfirmation}}<small id="register-confirmation-error" class="account-field-error" aria-live="polite">{{this.registerErrors.passwordConfirmation}}</small>{{/if}}
            </div>
            <button class="admin-primary-button account-submit-button account-submit-button-final" type="submit" disabled={{this.isSaving}} aria-busy={{this.isSaving}}>
              {{if this.isSaving "Creando cuenta…" "Crear Cuenta"}}
            </button>
            <p class="account-auth-footer">
              ¿Ya tienes cuenta?
              <button type="button" class="account-inline-link" {{on "click" (fn this.setAuthMode "login")}}>Inicia sesión</button>
            </p>
          </form>
        {{/if}}
      </section>
    {{/if}}
  </main>
</template>
}
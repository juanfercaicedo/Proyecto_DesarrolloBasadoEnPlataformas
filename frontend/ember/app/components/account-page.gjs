import Component from '@glimmer/component';
import { action } from '@ember/object';
import { LinkTo } from '@ember/routing';
import { tracked } from '@glimmer/tracking';
import { pageTitle } from 'ember-page-title';
import { on } from '@ember/modifier';
import apiBaseUrl from '../utils/api-base-url';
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
  @tracked loginEmail = '';
  @tracked loginPassword = '';
  @tracked registerName = '';
  @tracked registerSurname = '';
  @tracked registerEmail = '';
  @tracked registerPhone = '';
  @tracked registerPassword = '';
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

  get addressSubmitLabel() {
    return this.editingAddressId ? 'Guardar cambios' : 'Agregar dirección';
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
    this.isSaving = true;
    try {
      const result = await this.request('/customer/session', {
        method: 'POST',
        authenticated: false,
        body: { email: this.loginEmail, password: this.loginPassword },
      });
      this.saveSession(result);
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
    this.isSaving = true;
    try {
      const result = await this.request('/customer/register', {
        method: 'POST',
        authenticated: false,
        body: {
          name: this.registerName,
          surname: this.registerSurname,
          email: this.registerEmail,
          phone: this.registerPhone,
          password: this.registerPassword,
        },
      });
      this.saveSession(result);
      this.registerPassword = '';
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
      <section class="account-intro"><p class="admin-kicker">Brasa Viva</p><h1>Tu cuenta,<br><em>tu pedido.</em></h1><p>Guarda tus direcciones frecuentes y consulta tus compras hechas con tu cuenta.</p></section>
      {{#if this.authMessage}}<p class="ember-account-message {{if this.messageIsError 'is-error'}}" role="status">{{this.authMessage}}</p>{{/if}}
      <div class="ember-account-grid">
        <form class="account-card account-form" aria-label="Iniciar sesión" {{on "submit" this.login}}><p class="admin-kicker">Bienvenido de vuelta</p><h2>Iniciar sesión</h2><label class="admin-field">Correo electrónico<input type="email" value={{this.loginEmail}} maxlength="254" autocomplete="email" required {{on "input" (fn this.updateField "loginEmail")}}></label><label class="admin-field">Contraseña<input type="password" value={{this.loginPassword}} maxlength="72" autocomplete="current-password" required {{on "input" (fn this.updateField "loginPassword")}}></label><button class="admin-primary-button" type="submit" disabled={{this.isSaving}}>{{if this.isSaving "Ingresando…" "Entrar"}}</button></form>
        <form class="account-card account-form" aria-label="Crear cuenta" {{on "submit" this.register}}><p class="admin-kicker">Para tus próximas compras</p><h2>Crear cuenta</h2><label class="admin-field">Nombres<input type="text" value={{this.registerName}} minlength="2" maxlength="100" autocomplete="given-name" required {{on "input" (fn this.updateField "registerName")}}></label><label class="admin-field">Apellidos<input type="text" value={{this.registerSurname}} minlength="2" maxlength="100" autocomplete="family-name" required {{on "input" (fn this.updateField "registerSurname")}}></label><label class="admin-field">Correo electrónico<input type="email" value={{this.registerEmail}} maxlength="254" autocomplete="email" required {{on "input" (fn this.updateField "registerEmail")}}></label><label class="admin-field">Teléfono<input type="tel" value={{this.registerPhone}} pattern="[0-9]{7,15}" minlength="7" maxlength="15" autocomplete="tel" required {{on "input" (fn this.updateField "registerPhone")}}></label><label class="admin-field">Contraseña<input type="password" value={{this.registerPassword}} minlength="12" maxlength="72" autocomplete="new-password" required {{on "input" (fn this.updateField "registerPassword")}}></label><small>Usa al menos 12 caracteres.</small><button class="admin-primary-button" type="submit" disabled={{this.isSaving}}>{{if this.isSaving "Creando…" "Crear cuenta"}}</button></form>
      </div>
    {{/if}}
  </main>
</template>
}
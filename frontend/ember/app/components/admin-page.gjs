import Component from '@glimmer/component';
import { action } from '@ember/object';
import { LinkTo } from '@ember/routing';
import { tracked } from '@glimmer/tracking';
import { pageTitle } from 'ember-page-title';
import { on } from '@ember/modifier';
import apiBaseUrl from '../utils/api-base-url';
const sessionKey = 'brasa-viva-admin-session';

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

export default class AdminPage extends Component {
  @tracked session = null;
  @tracked email = '';
  @tracked password = '';
  @tracked notice = '';
  @tracked noticeIsError = false;
  @tracked isLoading = false;
  @tracked isSaving = false;
  @tracked activeView = 'products';
  @tracked productFormOpen = false;
  @tracked editingProductId = null;
  @tracked productName = '';
  @tracked productPrice = '';
  @tracked productCategoryId = '';
  @tracked productImageUrl = '';
  @tracked productLabel = 'Nuevo';
  @tracked labelDuration = '7';
  @tracked productAvailable = true;
  @tracked categories = [];
  @tracked products = [];
  @tracked ingredients = [];
  @tracked lots = [];
  @tracked ingredientFilter = '';
  @tracked productFilter = '';

  constructor(owner, args) {
    super(owner, args);
    this.restoreSession();
  }

  get isAuthenticated() {
    return Boolean(this.session?.token);
  }

  get isProductsView() {
    return this.activeView === 'products';
  }

  get isInventoryView() {
    return this.activeView === 'inventory';
  }

  get categoryOptions() {
    return this.categories.map((category) => ({
      ...category,
      selected: String(category.id_categoria) === String(this.productCategoryId),
    }));
  }

  get ingredientFilterOptions() {
    return this.ingredients.map((ingredient) => ({
      ...ingredient,
      selected: String(ingredient.id_ingrediente) === this.ingredientFilter,
    }));
  }

  get productFilterOptions() {
    return this.products.map((product) => ({
      ...product,
      selected: String(product.id_producto) === this.productFilter,
    }));
  }

  get submitLabel() {
    return this.editingProductId ? 'Guardar cambios' : 'Crear producto';
  }

  @action
  updateEmail(event) {
    this.email = event.target.value;
  }

  @action
  updatePassword(event) {
    this.password = event.target.value;
  }

  @action
  updateProductField(field, event) {
    this[field] = event.target.value;
  }

  @action
  updateProductAvailability(event) {
    this.productAvailable = event.target.checked;
  }

  @action
  async login(event) {
    event.preventDefault();
    this.clearNotice();
    this.isSaving = true;
    try {
      const result = await this.request('/admin/session', {
        method: 'POST',
        body: { email: this.email, password: this.password },
        authenticated: false,
      });
      this.session = result;
      window.sessionStorage.setItem(sessionKey, JSON.stringify(result));
      this.password = '';
      await this.loadProductData();
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isSaving = false;
    }
  }

  async restoreSession() {
    try {
      const saved = JSON.parse(window.sessionStorage.getItem(sessionKey) || 'null');
      if (!saved?.token || saved.expiresAt <= Date.now()) return;
      this.session = saved;
      await this.request('/admin/session');
      await this.loadProductData();
    } catch (error) {
      this.clearSession();
      this.showNotice(this.connectionMessage(error), true);
    }
  }

  async request(path, { method = 'GET', body, authenticated = true } = {}) {
    const headers = {};
    if (body !== undefined) headers['Content-Type'] = 'application/json';
    if (authenticated && this.session?.token) {
      headers.Authorization = `Bearer ${this.session.token}`;
    }
    const response = await fetch(`${apiBaseUrl}${path}`, {
      method,
      headers,
      body: body === undefined ? undefined : JSON.stringify(body),
    });
    if (response.status === 401 && authenticated) this.clearSession();
    const result = await parseResponse(response);
    return result;
  }

  connectionMessage(error) {
    return error instanceof TypeError
      ? `No se pudo conectar con la API en ${apiBaseUrl}. Comprueba que el servicio esté disponible.`
      : error.message;
  }

  async loadProductData() {
    this.isLoading = true;
    try {
      const [categoryResult, productResult] = await Promise.all([
        this.request('/categories?limit=100'),
        this.request('/products/manage?limit=100'),
      ]);
      this.categories = categoryResult.data;
      this.products = productResult.data;
      this.clearNotice();
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isLoading = false;
    }
  }

  async loadInventory() {
    this.isLoading = true;
    try {
      const [ingredientResult, productResult] = await Promise.all([
        this.request('/ingredients?limit=100'),
        this.request('/products/manage?limit=100'),
      ]);
      this.ingredients = ingredientResult.data;
      this.products = productResult.data;
      await this.loadLots();
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isLoading = false;
    }
  }

  async loadLots() {
    const query = new URLSearchParams({ limit: '100' });
    if (this.ingredientFilter) query.set('id_ingrediente', this.ingredientFilter);
    if (this.productFilter) query.set('id_producto', this.productFilter);
    try {
      const result = await this.request(`/ingredient-lots?${query}`);
      this.lots = result.data;
      this.clearNotice();
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    }
  }

  @action
  async showProducts() {
    this.activeView = 'products';
    await this.loadProductData();
  }

  @action
  async showInventory() {
    this.activeView = 'inventory';
    await this.loadInventory();
  }

  @action
  openProductForm() {
    this.resetProductForm();
    this.productFormOpen = true;
  }

  @action
  editProduct(product) {
    this.editingProductId = product.id_producto;
    this.productName = product.nombre;
    this.productPrice = String(product.precio_venta_actual);
    this.productCategoryId = String(product.id_categoria);
    this.productImageUrl = product.imagen_url || '';
    this.productLabel = product.etiqueta || 'Nuevo';
    this.labelDuration = String(product.duracion_etiqueta_dias || 7);
    this.productAvailable = product.disponible;
    this.productFormOpen = true;
    window.scrollTo({ top: 0, behavior: 'smooth' });
  }

  @action
  async saveProduct(event) {
    event.preventDefault();
    this.isSaving = true;
    this.clearNotice();
    const payload = {
      nombre: this.productName.trim(),
      precio_venta_actual: Number(this.productPrice),
      id_categoria: Number(this.productCategoryId),
      imagen_url: this.productImageUrl.trim() || null,
      etiqueta: this.productLabel.trim() || 'Nuevo',
      duracion_etiqueta_dias: Number(this.labelDuration),
      disponible: this.productAvailable,
    };
    if (!this.editingProductId) {
      payload.id_usuario_admin = Number(this.session.user.id_usuario ?? this.session.user.sub);
    }
    try {
      const path = this.editingProductId
        ? `/products/manage/${this.editingProductId}`
        : '/products/manage';
      await this.request(path, {
        method: this.editingProductId ? 'PATCH' : 'POST',
        body: payload,
      });
      this.resetProductForm();
      this.productFormOpen = false;
      await this.loadProductData();
      this.showNotice('Producto guardado.');
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isSaving = false;
    }
  }

  @action
  async retireProduct(product) {
    if (!window.confirm(`¿Retirar “${product.nombre}” del menú? Se conservará el historial de ventas.`)) return;
    try {
      await this.request(`/products/manage/${product.id_producto}`, {
        method: 'PATCH',
        body: { disponible: false },
      });
      await this.loadProductData();
      this.showNotice('Producto retirado del menú.');
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    }
  }

  @action
  async deleteLot(lot) {
    if (!window.confirm(`¿Eliminar el lote ${lot.codigo_lote}?`)) return;
    try {
      await this.request(`/ingredient-lots/${lot.id_lote}`, { method: 'DELETE' });
      await this.loadLots();
      this.showNotice('Lote eliminado.');
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    }
  }

  @action
  async filterIngredient(event) {
    this.ingredientFilter = event.target.value;
    await this.loadLots();
  }

  @action
  async filterProduct(event) {
    this.productFilter = event.target.value;
    await this.loadLots();
  }

  @action
  cancelProductForm() {
    this.resetProductForm();
    this.productFormOpen = false;
  }

  resetProductForm() {
    this.editingProductId = null;
    this.productName = '';
    this.productPrice = '';
    this.productCategoryId = '';
    this.productImageUrl = '';
    this.productLabel = 'Nuevo';
    this.labelDuration = '7';
    this.productAvailable = true;
  }

  @action
  logout() {
    this.clearSession();
    this.showNotice('Sesión cerrada.');
  }

  clearSession() {
    this.session = null;
    this.products = [];
    this.categories = [];
    this.ingredients = [];
    this.lots = [];
    window.sessionStorage.removeItem(sessionKey);
  }

  showNotice(message, isError = false) {
    this.notice = message;
    this.noticeIsError = isError;
  }

  clearNotice() {
    this.notice = '';
    this.noticeIsError = false;
  }

  formatCurrency(value) {
    return new Intl.NumberFormat('es-CO', {
      style: 'currency',
      currency: 'USD',
      minimumFractionDigits: 2,
    }).format(Number(value) || 0);
  }

  formatDate(value) {
    if (!value) return '—';
    const date = new Date(value);
    return Number.isNaN(date.valueOf()) ? '—' : date.toLocaleDateString('es-CO');
  }

  ingredientName(id) {
    return this.ingredients.find((ingredient) => ingredient.id_ingrediente === id)?.nombre ?? id;
  }

  categoryName(id) {
    return this.categories.find((category) => category.id_categoria === id)?.nombre_categoria ?? id;
  }

<template>
  {{pageTitle "Administración | Brasa Viva"}}
  <main class="ember-admin">
    {{#if this.isAuthenticated}}
      <header class="ember-admin-header">
        <a class="ember-admin-brand" href="/">Brasa <strong>Viva</strong><span>Administración</span></a>
        <div class="ember-admin-user">
          <span>{{this.session.user.nombres}} {{this.session.user.apellidos}}</span>
          <button type="button" class="admin-quiet-button" {{on "click" this.logout}}>Cerrar sesión</button>
        </div>
      </header>

      <div class="ember-admin-layout">
        <aside class="ember-admin-sidebar" aria-label="Secciones administrativas">
          <p class="admin-kicker">Gestión</p>
          <button type="button" class={{if this.isProductsView "is-current"}} {{on "click" this.showProducts}}>Productos</button>
          <button type="button" class={{if this.isInventoryView "is-current"}} {{on "click" this.showInventory}}>Inventario</button>
          <a href="/">Volver a la tienda</a>
        </aside>

        <section class="ember-admin-content">
          {{#if this.notice}}
            <p class="ember-admin-notice {{if this.noticeIsError 'is-error'}}" role="status" aria-live="polite">{{this.notice}}</p>
          {{/if}}

          {{#if this.isProductsView}}
            <div class="ember-admin-heading">
              <div><p class="admin-kicker">Catálogo</p><h1>Productos</h1></div>
              <button type="button" class="admin-primary-button" {{on "click" this.openProductForm}}>Añadir producto</button>
            </div>
            {{#if this.productFormOpen}}
              <form class="ember-admin-form" {{on "submit" this.saveProduct}}>
                <h2>{{if this.editingProductId "Editar producto" "Nuevo producto"}}</h2>
                <div class="ember-admin-fields">
                  <label class="admin-field admin-field-wide">Imagen (URL)
                    <input type="url" value={{this.productImageUrl}} placeholder="https://..." {{on "input" (fn this.updateProductField "productImageUrl")}}>
                  </label>
                  <label class="admin-field">Nombre
                    <input type="text" value={{this.productName}} maxlength="120" required {{on "input" (fn this.updateProductField "productName")}}>
                  </label>
                  <label class="admin-field">Precio (USD)
                    <input type="number" min="0" step="0.01" value={{this.productPrice}} required {{on "input" (fn this.updateProductField "productPrice")}}>
                  </label>
                  <label class="admin-field">Categoría
                    <select required {{on "change" (fn this.updateProductField "productCategoryId")}}>
                      <option value="">Selecciona una categoría</option>
                      {{#each this.categoryOptions as |category|}}
                        <option value={{category.id_categoria}} selected={{category.selected}}>{{category.nombre_categoria}}</option>
                      {{/each}}
                    </select>
                  </label>
                  <label class="admin-field">Etiqueta
                    <input type="text" value={{this.productLabel}} maxlength="40" {{on "input" (fn this.updateProductField "productLabel")}}>
                  </label>
                  <label class="admin-field">Mostrar “Nuevo” durante (días)
                    <input type="number" min="1" max="365" step="1" value={{this.labelDuration}} required {{on "input" (fn this.updateProductField "labelDuration")}}>
                  </label>
                  <label class="admin-checkbox"><input type="checkbox" checked={{this.productAvailable}} {{on "change" this.updateProductAvailability}}> Disponible para venta</label>
                </div>
                <div class="admin-form-actions">
                  <button type="submit" class="admin-primary-button" disabled={{this.isSaving}}>{{this.submitLabel}}</button>
                  <button type="button" class="admin-quiet-button" {{on "click" this.cancelProductForm}}>Cancelar</button>
                </div>
              </form>
            {{/if}}
            {{#if this.isLoading}}
              <p class="admin-empty">Cargando productos…</p>
            {{else}}
              <div class="ember-admin-table-wrap">
                <table class="ember-admin-table">
                  <thead><tr><th>Producto</th><th>Categoría</th><th>Precio</th><th>Etiqueta</th><th>Estado</th><th>Acciones</th></tr></thead>
                  <tbody>
                    {{#each this.products as |product|}}
                      <tr>
                        <td><span class="admin-product-name">{{product.nombre}}</span>{{#if product.imagen_url}}<img class="admin-product-thumb" src={{product.imagen_url}} alt="" loading="lazy">{{/if}}</td>
                        <td>{{this.categoryName product.id_categoria}}</td>
                        <td>{{this.formatCurrency product.precio_venta_actual}}</td>
                        <td>{{product.etiqueta}} · {{if product.duracion_etiqueta_dias product.duracion_etiqueta_dias "—"}} días</td>
                        <td>{{if product.disponible "Disponible" "Retirado"}}</td>
                        <td class="admin-row-actions"><button type="button" {{on "click" (fn this.editProduct product)}}>Editar</button><button type="button" {{on "click" (fn this.retireProduct product)}} disabled={{not product.disponible}}>Retirar</button></td>
                      </tr>
                    {{else}}
                      <tr><td colspan="6" class="admin-empty">No hay productos para mostrar.</td></tr>
                    {{/each}}
                  </tbody>
                </table>
              </div>
            {{/if}}
          {{else}}
            <div class="ember-admin-heading"><div><p class="admin-kicker">Existencias y vencimientos</p><h1>Inventario</h1></div><button type="button" class="admin-quiet-button" {{on "click" this.loadInventory}}>Actualizar</button></div>
            <div class="ember-admin-filters">
              <label class="admin-field">Filtrar por ingrediente
                <select {{on "change" this.filterIngredient}}><option value="">Todos los ingredientes</option>{{#each this.ingredientFilterOptions as |ingredient|}}<option value={{ingredient.id_ingrediente}} selected={{ingredient.selected}}>{{ingredient.nombre}}</option>{{/each}}</select>
              </label>
              <label class="admin-field">Filtrar por producto
                <select {{on "change" this.filterProduct}}><option value="">Todos los productos</option>{{#each this.productFilterOptions as |product|}}<option value={{product.id_producto}} selected={{product.selected}}>{{product.nombre}}</option>{{/each}}</select>
              </label>
            </div>
            {{#if this.isLoading}}
              <p class="admin-empty">Cargando lotes…</p>
            {{else}}
              <div class="ember-admin-table-wrap">
                <table class="ember-admin-table">
                  <thead><tr><th>Ingrediente</th><th>Lote</th><th>Disponible</th><th>Vence</th><th>Acciones</th></tr></thead>
                  <tbody>
                    {{#each this.lots as |lot|}}
                      <tr><td>{{this.ingredientName lot.id_ingrediente}}</td><td>{{lot.codigo_lote}}</td><td>{{lot.cantidad_disponible}}</td><td>{{this.formatDate lot.fecha_vencimiento}}</td><td><button type="button" class="admin-row-danger" {{on "click" (fn this.deleteLot lot)}}>Eliminar lote</button></td></tr>
                    {{else}}
                      <tr><td colspan="5" class="admin-empty">No hay lotes que coincidan con los filtros.</td></tr>
                    {{/each}}
                  </tbody>
                </table>
              </div>
            {{/if}}
          {{/if}}
        </section>
      </div>
    {{else}}
      <section class="ember-admin-login">
        <a class="ember-admin-brand" href="/">Brasa <strong>Viva</strong><span>Administración</span></a>
        <p class="admin-kicker">Acceso seguro</p>
        <h1>Panel de administración</h1>
        <p class="admin-login-copy">Ingresa con la cuenta de administrador de Brasa Viva.</p>
        {{#if this.notice}}<p class="ember-admin-notice is-error" role="alert">{{this.notice}}</p>{{/if}}
        <form class="ember-admin-login-form" {{on "submit" this.login}}>
          <label class="admin-field">Correo electrónico<input type="email" value={{this.email}} autocomplete="username" required {{on "input" this.updateEmail}}></label>
          <label class="admin-field">Contraseña<input type="password" value={{this.password}} autocomplete="current-password" required {{on "input" this.updatePassword}}></label>
          <button type="submit" class="admin-primary-button" disabled={{this.isSaving}}>{{if this.isSaving "Ingresando…" "Iniciar sesión"}}</button>
        </form>
      </section>
    {{/if}}
  </main>
</template>
}
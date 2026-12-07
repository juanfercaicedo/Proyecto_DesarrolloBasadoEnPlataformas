import Component from '@glimmer/component';
import { action } from '@ember/object';
import { LinkTo } from '@ember/routing';
import { tracked } from '@glimmer/tracking';
import { pageTitle } from 'ember-page-title';
import { on } from '@ember/modifier';
import apiBaseUrl from '../utils/api-base-url';
import { notifyCatalogUpdated } from '../utils/catalog-updates';
import filterIngredientsAwaitingOrder from '../utils/filter-ingredients-awaiting-order';
import resolveApiImageUrl from '../utils/resolve-api-image-url';
import ResourceEditor from './resource-editor';
const sessionKey = 'brasa-viva-admin-session';
const supportedProductImageTypes = new Set(['image/jpeg', 'image/png', 'image/webp']);
const maxProductImageSize = 5 * 1024 * 1024;
const measurementUnits = [
  { value: 'mg', label: 'mg · miligramos', group: 'Masa' },
  { value: 'g', label: 'g · gramos', group: 'Masa' },
  { value: 'KG', label: 'kg · kilogramos', group: 'Masa' },
  { value: 'oz', label: 'oz · onza de masa', group: 'Masa' },
  { value: 'lb', label: 'lb · libras', group: 'Masa' },
  { value: 'mL', label: 'mL · mililitros', group: 'Volumen' },
  { value: 'L', label: 'L · litros', group: 'Volumen' },
  { value: 'fl oz', label: 'fl oz · onza líquida', group: 'Volumen' },
  { value: 'Unidad', label: 'Unidad · conteo', group: 'Conteo' },
];

const resourceConfigs = [
  {
    key: 'categories', title: 'Categorías', path: '/categories', idField: 'id_categoria',
    fields: [{ key: 'nombre_categoria', label: 'Nombre', type: 'text' }],
    columns: [{ key: 'id_categoria', label: 'ID' }, { key: 'nombre_categoria', label: 'Categoría' }],
  },
  {
    key: 'ingredients', title: 'Ingredientes', path: '/ingredients', idField: 'id_ingrediente',
    fields: [
      { key: 'nombre', label: 'Nombre', type: 'text' },
      {
        key: 'unidad_medida',
        label: 'Unidad base',
        type: 'select',
        valueType: 'string',
        options: measurementUnits,
        helpText: 'Se usa en lotes, recetas y stock. Elige la unidad habitual; no podrás cambiarla después de registrar movimientos o recetas.',
      },
      {
        key: 'stock_minimo',
        label: 'Stock mínimo',
        type: 'number',
        min: '0',
        step: '0.001',
        unitField: 'unidad_medida',
        helpText: 'Recibirás una alerta cuando las existencias lleguen a este valor.',
      },
    ],
    columns: [
      { key: 'id_ingrediente', label: 'ID' },
      { key: 'nombre', label: 'Ingrediente' },
      { key: 'unidad_medida', label: 'Unidad base' },
      { key: 'stock_minimo', label: 'Mínimo', unitKey: 'unidad_medida' },
    ],
  },
  {
    key: 'lots', title: 'Lotes de inventario', path: '/ingredient-lots', idField: 'id_lote',
    fields: [
      { key: 'id_ingrediente', label: 'Ingrediente', type: 'select', optionsKey: 'ingredients', valueKey: 'id_ingrediente', labelKey: 'nombre', unitLabelKey: 'unidad_medida' },
      { key: 'codigo_lote', label: 'Código de lote', type: 'text' },
      { key: 'fecha_ingreso', label: 'Fecha de ingreso', type: 'datetime-local' },
      { key: 'fecha_vencimiento', label: 'Fecha de vencimiento', type: 'date' },
      {
        key: 'cantidad_inicial',
        label: 'Cantidad recibida',
        type: 'number',
        min: '0.001',
        step: '0.001',
        unitLookup: { sourceField: 'id_ingrediente', lookupKey: 'ingredients', lookupValueKey: 'id_ingrediente', unitKey: 'unidad_medida' },
      },
      {
        key: 'cantidad_disponible',
        label: 'Cantidad disponible',
        type: 'number',
        min: '0',
        step: '0.001',
        unitLookup: { sourceField: 'id_ingrediente', lookupKey: 'ingredients', lookupValueKey: 'id_ingrediente', unitKey: 'unidad_medida' },
      },
    ],
    columns: [
      { key: 'id_lote', label: 'ID' },
      { key: 'id_ingrediente', label: 'Ingrediente', lookupKey: 'ingredients', lookupValueKey: 'id_ingrediente', lookupLabelKey: 'nombre' },
      { key: 'codigo_lote', label: 'Lote' },
      {
        key: 'cantidad_disponible',
        label: 'Disponible',
        unitLookup: { lookupKey: 'ingredients', lookupValueKey: 'id_ingrediente', sourceField: 'id_ingrediente', unitKey: 'unidad_medida' },
      },
      { key: 'fecha_vencimiento', label: 'Vence', format: 'date' },
    ],
  },
  {
    key: 'suppliers', title: 'Proveedores', path: '/suppliers', idField: 'id_proveedor',
    fields: [
      { key: 'nombre', label: 'Nombre del proveedor', type: 'text' },
      {
        key: 'telefono',
        label: 'Teléfono',
        type: 'tel',
        inputMode: 'tel',
        pattern: '[+]?[0-9 ()-]{7,20}',
        maxLength: 20,
        filter: 'phone',
      },
      { key: 'id_ingrediente', label: 'Ingrediente', type: 'select', optionsKey: 'ingredients', valueKey: 'id_ingrediente', labelKey: 'nombre', unitLabelKey: 'unidad_medida' },
      {
        key: 'unidad_medida',
        label: 'Unidad de compra',
        type: 'select',
        valueType: 'string',
        options: measurementUnits,
        helpText: 'Debe ser compatible con la unidad base del ingrediente; la conversión se aplica al recibir la compra.',
      },
      {
        key: 'cantidad_por_pedido',
        label: 'Cantidad habitual por pedido',
        type: 'number',
        min: '0.001',
        step: '0.001',
        unitField: 'unidad_medida',
      },
    ],
    columns: [
      { key: 'id_proveedor', label: 'ID' }, { key: 'nombre', label: 'Proveedor' }, { key: 'telefono', label: 'Teléfono' },
      { key: 'id_ingrediente', label: 'Ingrediente', lookupKey: 'ingredients', lookupValueKey: 'id_ingrediente', lookupLabelKey: 'nombre' },
      { key: 'cantidad_por_pedido', label: 'Cantidad' }, { key: 'unidad_medida', label: 'Unidad de compra' },
    ],
  },
  {
    key: 'recipes', title: 'Ingredientes por receta', path: '/recipes', idField: 'id_receta',
    fields: [
      { key: 'id_producto', label: 'Producto', type: 'select', optionsKey: 'products', valueKey: 'id_producto', labelKey: 'nombre' },
      { key: 'id_ingrediente', label: 'Ingrediente', type: 'select', optionsKey: 'ingredients', valueKey: 'id_ingrediente', labelKey: 'nombre', unitLabelKey: 'unidad_medida' },
      {
        key: 'cantidad_necesaria',
        label: 'Cantidad necesaria por producto',
        type: 'number',
        min: '0.001',
        step: '0.001',
        unitLookup: { sourceField: 'id_ingrediente', lookupKey: 'ingredients', lookupValueKey: 'id_ingrediente', unitKey: 'unidad_medida' },
        helpText: 'Se descuenta del inventario en la unidad base del ingrediente.',
      },
    ],
    columns: [
      { key: 'id_receta', label: 'ID' },
      { key: 'id_producto', label: 'Producto', lookupKey: 'products', lookupValueKey: 'id_producto', lookupLabelKey: 'nombre' },
      { key: 'id_ingrediente', label: 'Ingrediente', lookupKey: 'ingredients', lookupValueKey: 'id_ingrediente', lookupLabelKey: 'nombre' },
      {
        key: 'cantidad_necesaria',
        label: 'Cantidad',
        unitLookup: { sourceField: 'id_ingrediente', lookupKey: 'ingredients', lookupValueKey: 'id_ingrediente', unitKey: 'unidad_medida' },
      },
    ],
  },
  {
    key: 'users', title: 'Usuarios del equipo', path: '/users', idField: 'id_usuario',
    fields: [
      { key: 'id_rol', label: 'Rol', type: 'select', optionsKey: 'roles', valueKey: 'id_rol', labelKey: 'nombre_rol' },
      { key: 'id_supervisor', label: 'ID supervisor (opcional)', type: 'number', optional: true },
      { key: 'nombres', label: 'Nombres', type: 'text' }, { key: 'apellidos', label: 'Apellidos', type: 'text' },
      { key: 'correo', label: 'Correo', type: 'email' }, { key: 'telefono', label: 'Teléfono', type: 'tel', optional: true },
      { key: 'password', label: 'Contraseña', type: 'password', optionalOnEdit: true },
    ],
    columns: [
      { key: 'id_usuario', label: 'ID' },
      { key: 'nombres', label: 'Nombre' }, { key: 'correo', label: 'Correo' },
      { key: 'id_rol', label: 'Rol', lookupKey: 'roles', lookupValueKey: 'id_rol', lookupLabelKey: 'nombre_rol' },
    ],
  },
  {
    key: 'userRoles', title: 'Roles asignados', path: '/user-roles', idField: 'id_usuario_rol',
    fields: [
      { key: 'id_usuario', label: 'Usuario', type: 'select', optionsKey: 'users', valueKey: 'id_usuario', labelKey: 'correo' },
      { key: 'id_rol', label: 'Rol', type: 'select', optionsKey: 'roles', valueKey: 'id_rol', labelKey: 'nombre_rol' },
    ],
    columns: [
      { key: 'id_usuario', label: 'Usuario', lookupKey: 'users', lookupValueKey: 'id_usuario', lookupLabelKey: 'correo' },
      { key: 'id_rol', label: 'Rol', lookupKey: 'roles', lookupValueKey: 'id_rol', lookupLabelKey: 'nombre_rol' },
      { key: 'es_principal', label: 'Asignación', format: 'principal' },
    ],
  },
];

const recipeEditorConfig = (() => {
  const config = resourceConfigs.find((item) => item.key === 'recipes');
  return {
    ...config,
    fields: config.fields.filter((field) => field.key !== 'id_producto'),
    columns: config.columns.filter((column) => column.key !== 'id_producto'),
  };
})();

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
  @tracked productImageFile = null;
  @tracked productImagePreview = '';
  @tracked productLabel = 'Nuevo';
  @tracked labelDuration = '7';
  @tracked productAvailable = true;
  @tracked categories = [];
  @tracked products = [];
  @tracked ingredients = [];
  @tracked lots = [];
  @tracked isLoadingLots = false;
  @tracked ingredientFilter = '';
  @tracked productFilter = '';
  @tracked recipeProductFilter = '';
  @tracked resourceRows = {};
  @tracked lookups = {};
  @tracked orders = [];
  @tracked statuses = [];
  @tracked lowStock = [];
  @tracked supplierOrders = [];
  @tracked isSavingSupplierOrder = false;
  @tracked reportSince = '';
  @tracked reportUntil = '';
  @tracked reportSummary = null;
  @tracked orderSuppliers = [];
  @tracked selectedSupplierOrder = null;
  @tracked supplierOrderId = '';
  @tracked supplierOrderQuantity = '';
  @tracked receivingSupplierOrder = false;
  @tracked isReceivingSupplierOrder = false;
  @tracked receivingLotCode = '';
  @tracked receivingExpiration = '';
  @tracked pendingOrder = null;
  @tracked orderStatusDraft = {};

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

  get isOrdersView() {
    return this.activeView === 'orders';
  }

  get isReportsView() {
    return this.activeView === 'reports';
  }

  get isCategoriesView() {
    return this.activeView === 'categories';
  }

  get isSuppliersView() {
    return this.activeView === 'suppliers';
  }

  get isRecipesView() {
    return this.activeView === 'recipes';
  }

  get isUsersView() {
    return this.activeView === 'users';
  }

  get isUserRolesView() {
    return this.activeView === 'userRoles';
  }

  get activeResourceConfig() {
    return this.activeView === 'recipes'
      ? recipeEditorConfig
      : resourceConfigs.find((config) => config.key === this.activeView);
  }

  get activeResourceRows() {
    const rows = this.resourceRows[this.activeView] || [];
    if (this.activeView !== 'recipes' || !this.recipeProductFilter) return rows;
    return rows.filter(
      (row) => String(row.id_producto) === this.recipeProductFilter,
    );
  }

  get ingredientResourceConfig() {
    return resourceConfigs.find((config) => config.key === 'ingredients');
  }

  get lotResourceConfig() {
    return resourceConfigs.find((config) => config.key === 'lots');
  }

  get ingredientResourceRows() {
    return this.resourceRows.ingredients || [];
  }

  get lotResourceRows() {
    return this.resourceRows.lots || [];
  }

  get orderRows() {
    return this.orders.map((order) => ({
      ...order,
      productSummary: order.detalles.map((detail) => {
        const name = detail.producto_nombre_historico ?? detail.producto?.nombre ?? 'Producto eliminado';
        const deletedLabel = detail.id_producto === null || detail.producto === null
          ? ' (este producto fue eliminado por el administrador)'
          : '';
        return `${detail.cantidad} × ${name}${deletedLabel}`;
      }).join(', '),
      statuses: this.statuses.map((status) => ({
        ...status,
        selected: String(status.id_estado_pedido) === String(
          this.orderStatusDraft[order.id_pedido] ?? order.id_estado_pedido,
        ),
      })),
    }));
  }

  get supplierOrderOptions() {
    return this.orderSuppliers.map((supplier) => ({
      ...supplier,
      selected: String(supplier.id_proveedor) === this.supplierOrderId,
    }));
  }

  get supplierOrderUnit() {
    const supplier = this.orderSuppliers.find(
      (item) => item.id_proveedor === Number(this.supplierOrderId),
    );
    return supplier?.unidad_medida || this.pendingOrder?.ingredientUnit || '';
  }

  get supplierOrderRows() {
    return this.supplierOrders.map((order) => ({
      ...order,
      quantityUnit:
        order.unidad_medida ||
        order.proveedor?.unidad_medida ||
        order.ingrediente?.unidad_medida ||
        '',
      isPending: order.estado === 'Pendiente',
    }));
  }

  get pendingSupplierOrderCount() {
    return this.supplierOrders.filter((order) => order.estado === 'Pendiente').length;
  }

  get ingredientsAwaitingOrder() {
    return filterIngredientsAwaitingOrder(this.lowStock, this.supplierOrders);
  }

  get hasInventoryFilters() {
    return Boolean(this.ingredientFilter || this.productFilter);
  }

  get inventoryLotRows() {
    const now = new Date();
    const today = Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate());

    return this.lots.map((lot) => {
      const expiryDate = new Date(lot.fecha_vencimiento).toISOString().slice(0, 10);
      const daysUntilExpiry = Math.round(
        (Date.parse(`${expiryDate}T00:00:00.000Z`) - today) / 86_400_000,
      );
      const expiryStatus = daysUntilExpiry < 0
        ? { label: 'Vencido', className: 'is-expired' }
        : daysUntilExpiry <= 14
          ? {
            label: daysUntilExpiry === 0
              ? 'Vence hoy'
              : daysUntilExpiry === 1
                ? 'Vence mañana'
                : `Vence en ${daysUntilExpiry} días`,
            className: 'is-near-expiry',
          }
          : { label: 'Vigente', className: 'is-current' };

      return { ...lot, ...expiryStatus };
    });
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

  get recipeProductOptions() {
    return (this.lookups.products || []).map((product) => ({
      ...product,
      selected: String(product.id_producto) === this.recipeProductFilter,
    }));
  }

  get submitLabel() {
    return this.editingProductId ? 'Guardar cambios' : 'Crear producto';
  }

  get imagePreviewUrl() {
    return this.productImagePreview || resolveApiImageUrl(this.productImageUrl);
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
  updateProductImage(event) {
    const file = event.target.files?.[0];
    if (!file) return;
    if (!supportedProductImageTypes.has(file.type) || file.size > maxProductImageSize) {
      event.target.value = '';
      this.productImageFile = null;
      this.clearProductImagePreview();
      this.showNotice('Usa una imagen JPG, PNG o WebP de máximo 5 MB.', true);
      return;
    }
    this.clearProductImagePreview();
    this.productImageFile = file;
    this.productImagePreview = URL.createObjectURL(file);
    this.clearNotice();
  }

  @action
  clearProductImageFile(event) {
    const fileInput = event.currentTarget.form?.querySelector('input[type="file"]');
    if (fileInput) fileInput.value = '';
    this.productImageFile = null;
    this.clearProductImagePreview();
  }

  clearProductImagePreview() {
    if (this.productImagePreview.startsWith('blob:')) {
      URL.revokeObjectURL(this.productImagePreview);
    }
    this.productImagePreview = '';
  }

  @action
  resolveProductImageUrl(imageUrl) {
    return resolveApiImageUrl(imageUrl);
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
      this.lookups = { ...this.lookups, categories: this.categories, products: this.products };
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
      this.lookups = { ...this.lookups, ingredients: this.ingredients, products: this.products };
      this.resourceRows = { ...this.resourceRows, ingredients: this.ingredients };
      await this.loadLots();
      await Promise.all([this.loadLowStock(), this.loadSupplierOrders()]);
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isLoading = false;
    }
  }

  async loadLots() {
    this.isLoadingLots = true;
    const query = new URLSearchParams({ limit: '100' });
    if (this.ingredientFilter) query.set('id_ingrediente', this.ingredientFilter);
    if (this.productFilter) query.set('id_producto', this.productFilter);
    try {
      const result = await this.request(`/ingredient-lots?${query}`);
      this.lots = result.data;
      this.resourceRows = { ...this.resourceRows, lots: this.lots };
      this.clearNotice();
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isLoadingLots = false;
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
  async showOrders() {
    this.activeView = 'orders';
    await this.loadOrders();
  }

  @action
  async showResource(key) {
    this.activeView = key;
    await this.loadResourceData(key);
  }

  @action
  showUserRoles() {
    this.showResource('userRoles');
  }

  @action
  async showReports() {
    this.activeView = 'reports';
    await this.loadReport();
  }

  async loadResourceData(key) {
    this.isLoading = true;
    try {
      const responses = await Promise.all([
        this.request(`${resourceConfigs.find((item) => item.key === key).path}?limit=100`),
        this.request('/categories?limit=100'),
        this.request('/ingredients?limit=100'),
        this.request('/products/manage?limit=100'),
        this.request('/roles?limit=100'),
        this.request('/users?limit=100'),
      ]);
      this.resourceRows = { ...this.resourceRows, [key]: responses[0].data };
      this.lookups = {
        ...this.lookups,
        categories: responses[1].data,
        ingredients: responses[2].data,
        products: responses[3].data,
        roles: responses[4].data,
        users: responses[5].data,
      };
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isLoading = false;
    }
  }

  @action
  async saveResource(key, id, payload) {
    const config = resourceConfigs.find((item) => item.key === key);
    const data = { ...payload };
    if (!id) {
      if (key === 'lots') data.id_usuario_admin = Number(this.session.user.id_usuario ?? this.session.user.sub);
      if (key === 'users' && !data.password) throw new Error('La contraseña es obligatoria para crear usuarios.');
      if (key === 'recipes') {
        const productId = Number(this.recipeProductFilter);
        if (!Number.isSafeInteger(productId) || productId < 1) {
          throw new Error('Selecciona el producto para asociar sus ingredientes.');
        }
        data.id_producto = productId;
      }
    }
    const path = id ? `${config.path}/${id}` : config.path;
    await this.request(path, { method: id ? 'PATCH' : 'POST', body: data });
    await this.loadResourceData(key);
    if (['categories', 'ingredients', 'lots', 'recipes'].includes(key)) {
      notifyCatalogUpdated();
    }
    this.showNotice('Cambios guardados correctamente.');
  }

  @action
  async deleteResource(key, id) {
    const config = resourceConfigs.find((item) => item.key === key);
    await this.request(`${config.path}/${id}`, { method: 'DELETE' });
    await this.loadResourceData(key);
    if (['categories', 'ingredients', 'lots', 'recipes'].includes(key)) {
      notifyCatalogUpdated();
    }
    this.showNotice('Registro eliminado.');
  }

  async loadOrders() {
    this.isLoading = true;
    try {
      const [orders, statusResult] = await Promise.all([
        this.request('/sales?limit=100'),
        this.request('/order-statuses?limit=100'),
      ]);
      this.orders = orders.data;
      this.statuses = statusResult.data;
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isLoading = false;
    }
  }

  @action
  updateOrderStatus(order, event) {
    this.orderStatusDraft = { ...this.orderStatusDraft, [order.id_pedido]: Number(event.target.value) };
  }

  @action
  async saveOrderStatus(order) {
    const status = this.orderStatusDraft[order.id_pedido] ?? order.id_estado_pedido;
    try {
      await this.request(`/orders/manage/${order.id_pedido}`, {
        method: 'PATCH',
        body: { id_estado_pedido: status },
      });
      const remainingDrafts = { ...this.orderStatusDraft };
      delete remainingDrafts[order.id_pedido];
      this.orderStatusDraft = remainingDrafts;
      await this.loadOrders();
      this.showNotice(`Estado del pedido #${order.id_pedido} actualizado.`);
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isSavingSupplierOrder = false;
    }
  }

  async loadLowStock() {
    try {
      this.lowStock = (await this.request('/inventory/low-stock')).data;
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    }
  }

  async loadSupplierOrders() {
    try {
      this.supplierOrders = (await this.request('/supplier-orders?limit=100')).data;
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    }
  }

  @action
  async startSupplierOrder(ingredient) {
    try {
      const result = await this.request('/suppliers?limit=100');
      this.orderSuppliers = result.data.filter((supplier) => supplier.id_ingrediente === ingredient.id_ingrediente);
      if (!this.orderSuppliers.length) {
        this.showNotice(`Registra primero un proveedor para ${ingredient.nombre}.`, true);
        return;
      }
      const supplier = this.orderSuppliers[0];
      this.supplierOrderId = String(supplier.id_proveedor);
      this.supplierOrderQuantity = String(supplier.cantidad_por_pedido);
      this.pendingOrder = {
        ingredientId: ingredient.id_ingrediente,
        ingredientName: ingredient.nombre,
        ingredientUnit: ingredient.unidad_medida,
      };
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    }
  }

  @action
  updateSupplierOrder(event) {
    this.supplierOrderId = event.target.value;
    const supplier = this.orderSuppliers.find((item) => item.id_proveedor === Number(this.supplierOrderId));
    if (supplier) this.supplierOrderQuantity = String(supplier.cantidad_por_pedido);
  }

  @action
  updateSupplierQuantity(event) {
    this.supplierOrderQuantity = event.target.value;
  }

  @action
  async saveSupplierOrder(event) {
    event.preventDefault();
    this.isSavingSupplierOrder = true;
    try {
      const result = await this.request('/supplier-orders', {
        method: 'POST',
        body: { id_proveedor: Number(this.supplierOrderId), cantidad: Number(this.supplierOrderQuantity) },
      });
      this.supplierOrders = [
        result.data,
        ...this.supplierOrders.filter(
          (order) => order.id_solicitud !== result.data.id_solicitud,
        ),
      ].slice(0, 100);
      this.pendingOrder = null;
      this.showNotice('Solicitud guardada. El inventario cambia al registrar la recepción.');
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isSavingSupplierOrder = false;
    }
  }

  @action
  cancelSupplierOrder() {
    this.pendingOrder = null;
    this.orderSuppliers = [];
  }

  @action
  openReceiving(order) {
    this.selectedSupplierOrder = order;
    this.receivingExpiration = new Date().toISOString().slice(0, 10);
    this.receivingLotCode = '';
    this.receivingSupplierOrder = true;
  }

  @action
  updateReceivedLotCode(event) {
    this.receivingLotCode = event.target.value;
  }

  @action
  updateReceivedExpiration(event) {
    this.receivingExpiration = event.target.value;
  }

  @action
  async receiveSupplierOrder(event) {
    event.preventDefault();
    this.isReceivingSupplierOrder = true;
    try {
      const result = await this.request(`/supplier-orders/${this.selectedSupplierOrder.id_solicitud}/receive`, {
        method: 'POST',
        body: { codigo_lote: this.receivingLotCode, fecha_vencimiento: this.receivingExpiration },
      });
      this.receivingSupplierOrder = false;
      this.supplierOrders = this.supplierOrders.map((order) =>
        order.id_solicitud === result.data.solicitud.id_solicitud
          ? result.data.solicitud
          : order,
      );
      this.selectedSupplierOrder = null;
      await Promise.all([this.loadLowStock(), this.loadLots()]);
      notifyCatalogUpdated();
      this.showNotice('Recepción registrada y lote agregado al inventario.');
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isReceivingSupplierOrder = false;
    }
  }

  @action
  cancelReceiving() {
    this.receivingSupplierOrder = false;
    this.selectedSupplierOrder = null;
    this.isReceivingSupplierOrder = false;
  }

  @action
  async loadReport(event) {
    event?.preventDefault();
    const query = new URLSearchParams();
    if (this.reportSince) query.set('since', new Date(`${this.reportSince}T00:00:00.000Z`).toISOString());
    if (this.reportUntil) query.set('until', new Date(`${this.reportUntil}T23:59:59.999Z`).toISOString());
    try {
      const suffix = query.toString();
      this.reportSummary = (await this.request(`/sales/summary${suffix ? `?${suffix}` : ''}`)).data;
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    }
  }

  updateReportDate(field, event) {
    this[field] = event.target.value;
  }

  @action
  openProductForm() {
    this.resetProductForm();
    this.productFormOpen = true;
  }

  @action
  editProduct(product) {
    this.clearProductImagePreview();
    this.productImageFile = null;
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
    const isNewProduct = !this.editingProductId;
    const productImageFile = this.productImageFile;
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
      const result = await this.request(path, {
        method: this.editingProductId ? 'PATCH' : 'POST',
        body: payload,
      });
      if (productImageFile) {
        const productId = this.editingProductId ?? result?.data?.id_producto;
        if (!Number.isSafeInteger(productId)) {
          throw new Error('No se pudo identificar el producto para guardar su imagen.');
        }
        this.editingProductId = productId;
        await this.uploadProductImage(productId, productImageFile);
      }
      this.resetProductForm();
      this.productFormOpen = false;
      await this.loadProductData();
      notifyCatalogUpdated();
      this.showNotice(
        isNewProduct
          ? 'Producto guardado. Configura su receta y stock vigente para habilitar pedidos.'
          : 'Producto guardado.',
      );
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    } finally {
      this.isSaving = false;
    }
  }

  async uploadProductImage(productId, file) {
    const headers = { 'Content-Type': file.type };
    if (this.session?.token) headers.Authorization = `Bearer ${this.session.token}`;
    const response = await fetch(`${apiBaseUrl}/products/manage/${productId}/image`, {
      method: 'POST',
      headers,
      body: file,
    });
    const result = await parseResponse(response);
    this.productImageUrl = result.data.imagen_url;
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
      notifyCatalogUpdated();
      this.showNotice('Producto retirado del menú.');
    } catch (error) {
      this.showNotice(this.connectionMessage(error), true);
    }
  }

  @action
  async deleteProduct(product) {
    if (!window.confirm(`¿Eliminar permanentemente “${product.nombre}”? El producto desaparecerá del menú y de esta lista; los pedidos anteriores conservarán su nombre y total.`)) return;
    try {
      await this.request(`/products/manage/${product.id_producto}`, { method: 'DELETE' });
      this.products = this.products.filter((item) => item.id_producto !== product.id_producto);
      this.lookups = { ...this.lookups, products: this.products };
      notifyCatalogUpdated();
      this.showNotice('Producto eliminado. Se conservó el historial de pedidos.');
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
      notifyCatalogUpdated();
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
  filterRecipesByProduct(event) {
    this.recipeProductFilter = event.target.value;
  }

  @action
  async clearInventoryFilters() {
    this.ingredientFilter = '';
    this.productFilter = '';
    await this.loadLots();
  }

  @action
  cancelProductForm() {
    this.resetProductForm();
    this.productFormOpen = false;
  }

  resetProductForm() {
    this.clearProductImagePreview();
    this.productImageFile = null;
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

  @action
  formatCurrency(value) {
    return new Intl.NumberFormat('es-CO', {
      style: 'currency',
      currency: 'USD',
      minimumFractionDigits: 2,
    }).format(Number(value) || 0);
  }

  @action
  formatDate(value) {
    if (!value) return '—';
    const date = new Date(value);
    return Number.isNaN(date.valueOf()) ? '—' : date.toLocaleDateString('es-CO');
  }

  @action
  ingredientName(id) {
    return this.ingredients.find((ingredient) => ingredient.id_ingrediente === id)?.nombre ?? id;
  }

  @action
  ingredientUnit(id) {
    return this.ingredients.find((ingredient) => ingredient.id_ingrediente === id)?.unidad_medida ?? '';
  }

  @action
  categoryName(id) {
    return this.categories.find((category) => category.id_categoria === id)?.nombre_categoria ?? id;
  }

<template>
  {{pageTitle "Administración | Brasa Viva"}}
  <main class="ember-admin">
    {{#if this.isAuthenticated}}
      <header class="ember-admin-header">
        <LinkTo class="ember-admin-brand" @route="index">Brasa <strong>Viva</strong><span>Administración</span></LinkTo>
        <div class="ember-admin-user">
          <span>{{this.session.user.nombres}} {{this.session.user.apellidos}}</span>
          <button type="button" class="admin-quiet-button" {{on "click" this.logout}}>Cerrar sesión</button>
        </div>
      </header>

      <div class="ember-admin-layout">
        <aside class="ember-admin-sidebar" aria-label="Secciones administrativas">
          <p class="admin-kicker">Gestión</p>
          <button type="button" class={{if this.isOrdersView "is-current"}} {{on "click" this.showOrders}}>Pedidos</button>
          <button type="button" class={{if this.isProductsView "is-current"}} {{on "click" this.showProducts}}>Productos</button>
          <button type="button" class={{if this.isCategoriesView "is-current"}} {{on "click" (fn this.showResource "categories")}}>Categorías</button>
          <button type="button" class={{if this.isInventoryView "is-current"}} {{on "click" this.showInventory}}>Inventario</button>
          <button type="button" class={{if this.isSuppliersView "is-current"}} {{on "click" (fn this.showResource "suppliers")}}>Proveedores</button>
          <button type="button" class={{if this.isRecipesView "is-current"}} {{on "click" (fn this.showResource "recipes")}}>Recetas</button>
          <button type="button" class={{if this.isUsersView "is-current"}} {{on "click" (fn this.showResource "users")}}>Usuarios</button>
          <button type="button" class={{if this.isUserRolesView "is-current"}} {{on "click" this.showUserRoles}}>Roles asignados</button>
          <button type="button" class={{if this.isReportsView "is-current"}} {{on "click" this.showReports}}>Reportes</button>
          <LinkTo @route="index">Volver a la tienda</LinkTo>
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
                    <input type="text" inputmode="url" value={{this.productImageUrl}} placeholder="https://..." {{on "input" (fn this.updateProductField "productImageUrl")}}>
                  </label>
                  <label class="admin-field admin-field-wide">Adjuntar imagen desde este dispositivo (JPG, PNG o WebP; máximo 5 MB)
                    <input type="file" accept="image/jpeg,image/png,image/webp" {{on "change" this.updateProductImage}}>
                  </label>
                  {{#if this.productImageFile}}<p class="admin-image-selection" role="status">Imagen seleccionada: {{this.productImageFile.name}} <button type="button" class="admin-quiet-button" {{on "click" this.clearProductImageFile}}>Quitar selección</button></p>{{/if}}
                  {{#if this.imagePreviewUrl}}<img class="admin-product-preview" src={{this.imagePreviewUrl}} alt="Vista previa de imagen del producto">{{/if}}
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
                        <td><span class="admin-product-name">{{product.nombre}}</span>{{#if product.imagen_url}}<img class="admin-product-thumb" src={{this.resolveProductImageUrl product.imagen_url}} alt="" loading="lazy">{{/if}}</td>
                        <td>{{this.categoryName product.id_categoria}}</td>
                        <td>{{this.formatCurrency product.precio_venta_actual}}</td>
                        <td>{{product.etiqueta}} · {{if product.duracion_etiqueta_dias product.duracion_etiqueta_dias "—"}} días</td>
                        <td>{{if product.disponible "Disponible" "Retirado"}}</td>
                        <td class="admin-row-actions"><button type="button" {{on "click" (fn this.editProduct product)}}>Editar</button><button type="button" {{on "click" (fn this.retireProduct product)}} disabled={{not product.disponible}}>Retirar</button><button type="button" class="admin-row-danger" {{on "click" (fn this.deleteProduct product)}}>Eliminar</button></td>
                      </tr>
                    {{else}}
                      <tr><td colspan="6" class="admin-empty">No hay productos para mostrar.</td></tr>
                    {{/each}}
                  </tbody>
                </table>
              </div>
            {{/if}}
          {{else if this.isInventoryView}}
            <div class="ember-admin-heading inventory-heading">
              <div>
                <p class="admin-kicker">Existencias y vencimientos</p>
                <h1>Inventario</h1>
                <p class="inventory-intro">Controla qué ingredientes necesitan reposición, sigue las compras y revisa las fechas de vencimiento.</p>
              </div>
              <button type="button" class="admin-quiet-button" disabled={{this.isLoading}} {{on "click" this.loadInventory}}>
                {{if this.isLoading "Actualizando…" "Actualizar datos"}}
              </button>
            </div>

            <section class="inventory-summary" aria-label="Resumen del inventario">
              <article>
                <span class="inventory-summary-label">Ingredientes por solicitar</span>
                <strong class="inventory-summary-value">{{this.ingredientsAwaitingOrder.length}}</strong>
                <p class="inventory-summary-detail">Sin una compra pendiente registrada.</p>
              </article>
              <article>
                <span class="inventory-summary-label">Solicitudes pendientes</span>
                <strong class="inventory-summary-value">{{this.pendingSupplierOrderCount}}</strong>
                <p class="inventory-summary-detail">Esperan que registres su recepción.</p>
              </article>
              <article>
                <span class="inventory-summary-label">Lotes en la lista</span>
                <strong class="inventory-summary-value">{{this.lots.length}}</strong>
                <p class="inventory-summary-detail">Usa los filtros para encontrar uno.</p>
              </article>
            </section>

            <section class="inventory-section" aria-labelledby="inventory-low-stock-title">
              <div class="inventory-section-heading">
                <div>
                  <h2 id="inventory-low-stock-title">Ingredientes por reponer</h2>
                  <p class="inventory-section-description">Aquí aparecen ingredientes sin una solicitud pendiente. Al registrar una compra se ocultan de esta lista; el stock aumenta al confirmar la recepción.</p>
                </div>
              </div>
              {{#if this.isLoading}}
                <p class="inventory-loading" role="status">Cargando niveles de stock…</p>
              {{else}}
                <div class="ember-admin-table-wrap">
                  <table class="ember-admin-table">
                    <thead><tr><th>Ingrediente</th><th>Stock actual</th><th>Nivel mínimo</th><th>Acción</th></tr></thead>
                    <tbody>
                      {{#each this.ingredientsAwaitingOrder as |item|}}
                        <tr>
                          <td>{{item.nombre}}</td>
                          <td><strong class="inventory-stock-critical">{{item.stock_actual}} {{item.unidad_medida}}</strong></td>
                          <td>{{item.stock_minimo}} {{item.unidad_medida}}</td>
                          <td><button type="button" class="admin-primary-button inventory-action-button" {{on "click" (fn this.startSupplierOrder item)}}>Solicitar reposición</button></td>
                        </tr>
                      {{else}}
                        <tr><td colspan="4"><p class="inventory-empty">No hay ingredientes pendientes por solicitar. Las compras abiertas aparecen en la sección siguiente.</p></td></tr>
                      {{/each}}
                    </tbody>
                  </table>
                </div>
              {{/if}}
            </section>

            <section class="inventory-section" aria-labelledby="inventory-orders-title">
              <div class="inventory-section-heading">
                <div>
                  <h2 id="inventory-orders-title">Compras a proveedores</h2>
                  <p class="inventory-section-description">Una solicitud no cambia el stock. Registra la recepción cuando llegue el pedido.</p>
                </div>
              </div>
              {{#if this.pendingOrder.ingredientId}}
                <form class="ember-admin-form inventory-inline-form" {{on "submit" this.saveSupplierOrder}}>
                  <div>
                    <p class="admin-kicker">Nueva solicitud</p>
                    <h3>Reponer {{this.pendingOrder.ingredientName}}</h3>
                  </div>
                  <label class="admin-field">Proveedor
                    <select required {{on "change" this.updateSupplierOrder}}>
                      {{#each this.supplierOrderOptions as |supplier|}}
                        <option value={{supplier.id_proveedor}} selected={{supplier.selected}}>{{supplier.nombre}} · {{supplier.telefono}} · {{supplier.unidad_medida}}</option>
                      {{/each}}
                    </select>
                  </label>
                  <label class="admin-field">Cantidad solicitada ({{this.supplierOrderUnit}})
                    <input type="number" min="0.001" step="0.001" value={{this.supplierOrderQuantity}} required {{on "input" this.updateSupplierQuantity}}>
                  </label>
                  <div class="admin-form-actions">
                    <button class="admin-primary-button" type="submit" disabled={{this.isSavingSupplierOrder}}>
                      {{if this.isSavingSupplierOrder "Guardando…" "Registrar solicitud"}}
                    </button>
                    <button type="button" class="admin-quiet-button" disabled={{this.isSavingSupplierOrder}} {{on "click" this.cancelSupplierOrder}}>Cancelar</button>
                  </div>
                </form>
              {{/if}}
              {{#if this.isLoading}}
                <p class="inventory-loading" role="status">Cargando solicitudes…</p>
              {{else}}
                <div class="ember-admin-table-wrap">
                  <table class="ember-admin-table">
                    <thead><tr><th>Fecha</th><th>Ingrediente</th><th>Proveedor</th><th>Cantidad</th><th>Estado</th><th>Acción</th></tr></thead>
                    <tbody>
                      {{#each this.supplierOrderRows as |order|}}
                        <tr>
                          <td>{{this.formatDate order.fecha_solicitud}}</td>
                          <td>{{order.ingrediente.nombre}}</td>
                          <td>{{order.proveedor.nombre}}</td>
                          <td>{{order.cantidad}} {{order.quantityUnit}}</td>
                          <td><span class="inventory-status {{if order.isPending 'is-pending' 'is-complete'}}">{{order.estado}}</span></td>
                          <td>
                            {{#if order.isPending}}
                              <button type="button" class="admin-row-actions" {{on "click" (fn this.openReceiving order)}}>Registrar recepción</button>
                            {{else}}
                              <span aria-label="Solicitud finalizada">—</span>
                            {{/if}}
                          </td>
                        </tr>
                      {{else}}
                        <tr><td colspan="6"><p class="inventory-empty">Aún no hay solicitudes de compra.</p></td></tr>
                      {{/each}}
                    </tbody>
                  </table>
                </div>
              {{/if}}
              {{#if this.receivingSupplierOrder}}
                <form class="ember-admin-form inventory-inline-form" {{on "submit" this.receiveSupplierOrder}}>
                  <div>
                    <p class="admin-kicker">Confirmar entrega</p>
                    <h3>{{this.selectedSupplierOrder.ingrediente.nombre}} · {{this.selectedSupplierOrder.cantidad}} {{this.selectedSupplierOrder.quantityUnit}}</h3>
                    <p class="inventory-form-note">Al confirmar, la cantidad se convertirá a {{this.selectedSupplierOrder.ingrediente.unidad_medida}} y se agregará al inventario.</p>
                  </div>
                  <label class="admin-field">Código del lote
                    <input type="text" maxlength="80" value={{this.receivingLotCode}} required {{on "input" this.updateReceivedLotCode}}>
                  </label>
                  <label class="admin-field">Fecha de vencimiento
                    <input type="date" min={{this.receivingExpiration}} value={{this.receivingExpiration}} required {{on "change" this.updateReceivedExpiration}}>
                  </label>
                  <div class="admin-form-actions">
                    <button class="admin-primary-button" type="submit" disabled={{this.isReceivingSupplierOrder}}>
                      {{if this.isReceivingSupplierOrder "Registrando…" "Confirmar recepción"}}
                    </button>
                    <button type="button" class="admin-quiet-button" disabled={{this.isReceivingSupplierOrder}} {{on "click" this.cancelReceiving}}>Cancelar</button>
                  </div>
                </form>
              {{/if}}
            </section>

            <section class="inventory-section" aria-labelledby="inventory-lots-title">
              <div class="inventory-section-heading inventory-lots-heading">
                <div>
                  <h2 id="inventory-lots-title">Lotes y vencimientos</h2>
                  <p class="inventory-section-description">Filtra por ingrediente o producto. Los lotes próximos a vencer se marcan para facilitar su revisión.</p>
                </div>
                <span class="inventory-result-count" aria-live="polite">{{this.lots.length}} lotes</span>
              </div>
              <div class="inventory-filters">
                <label class="admin-field">Ingrediente
                  <select {{on "change" this.filterIngredient}}>
                    <option value="">Todos los ingredientes</option>
                    {{#each this.ingredientFilterOptions as |ingredient|}}
                      <option value={{ingredient.id_ingrediente}} selected={{ingredient.selected}}>{{ingredient.nombre}}</option>
                    {{/each}}
                  </select>
                </label>
                <label class="admin-field">Producto
                  <select {{on "change" this.filterProduct}}>
                    <option value="">Todos los productos</option>
                    {{#each this.productFilterOptions as |product|}}
                      <option value={{product.id_producto}} selected={{product.selected}}>{{product.nombre}}</option>
                    {{/each}}
                  </select>
                </label>
                <button type="button" class="admin-quiet-button inventory-clear-filters" disabled={{not this.hasInventoryFilters}} {{on "click" this.clearInventoryFilters}}>Limpiar filtros</button>
              </div>
              {{#if this.isLoadingLots}}
                <p class="inventory-loading" role="status">Buscando lotes…</p>
              {{else}}
                <div class="ember-admin-table-wrap">
                  <table class="ember-admin-table">
                    <thead><tr><th>Ingrediente</th><th>Código de lote</th><th>Disponible</th><th>Vencimiento</th><th>Acciones</th></tr></thead>
                    <tbody>
                      {{#each this.inventoryLotRows key="id_lote" as |lot|}}
                        <tr>
                          <td>{{this.ingredientName lot.id_ingrediente}}</td>
                          <td>{{lot.codigo_lote}}</td>
                          <td>{{lot.cantidad_disponible}} {{this.ingredientUnit lot.id_ingrediente}}</td>
                          <td>
                            {{this.formatDate lot.fecha_vencimiento}}
                            <span class="inventory-status {{lot.className}}">{{lot.label}}</span>
                          </td>
                          <td><button type="button" class="admin-row-danger" {{on "click" (fn this.deleteLot lot)}}>Eliminar lote</button></td>
                        </tr>
                      {{else}}
                        <tr><td colspan="5"><p class="inventory-empty">No hay lotes para estos filtros.</p></td></tr>
                      {{/each}}
                    </tbody>
                  </table>
                </div>
              {{/if}}
            </section>

            <details class="inventory-management">
              <summary>Administrar ingredientes y lotes</summary>
              <p class="inventory-management-description">Usa estos formularios para agregar o editar ingredientes y registrar lotes manualmente.</p>
              <section class="ember-admin-subsection"><ResourceEditor @config={{this.ingredientResourceConfig}} @rows={{this.ingredientResourceRows}} @lookups={{this.lookups}} @onSave={{this.saveResource}} @onDelete={{this.deleteResource}} @onReload={{fn this.loadResourceData "ingredients"}} /></section>
              <section class="ember-admin-subsection"><ResourceEditor @config={{this.lotResourceConfig}} @rows={{this.lotResourceRows}} @lookups={{this.lookups}} @onSave={{this.saveResource}} @onDelete={{this.deleteResource}} @onReload={{fn this.loadResourceData "lots"}} /></section>
            </details>
          {{else if this.isOrdersView}}
            <div class="ember-admin-heading"><div><p class="admin-kicker">Seguimiento</p><h1>Pedidos</h1></div><button type="button" class="admin-quiet-button" {{on "click" this.loadOrders}}>Actualizar</button></div>
            {{#if this.isLoading}}<p class="admin-empty">Cargando pedidos…</p>{{else}}
              <div class="ember-admin-table-wrap"><table class="ember-admin-table"><thead><tr><th>Pedido</th><th>Fecha</th><th>Cliente ID</th><th>Productos</th><th>Total</th><th>Estado</th><th>Acción</th></tr></thead><tbody>
                {{#each this.orderRows as |order|}}<tr><td>{{order.id_pedido}}</td><td>{{this.formatDate order.fecha_hora}}</td><td>{{order.id_usuario}}</td><td>{{order.productSummary}}</td><td>{{this.formatCurrency order.total}}</td><td><select aria-label="Estado del pedido {{order.id_pedido}}" {{on "change" (fn this.updateOrderStatus order)}}>{{#each order.statuses as |status|}}<option value={{status.id_estado_pedido}} selected={{status.selected}}>{{status.descripcion}}</option>{{/each}}</select></td><td><button type="button" class="admin-row-actions" {{on "click" (fn this.saveOrderStatus order)}}>Guardar</button></td></tr>{{else}}<tr><td colspan="7" class="admin-empty">No hay pedidos.</td></tr>{{/each}}
              </tbody></table></div>
            {{/if}}
          {{else if this.isReportsView}}
            <div class="ember-admin-heading"><div><p class="admin-kicker">Rendimiento</p><h1>Reportes</h1></div></div>
            <form class="ember-admin-filters" {{on "submit" this.loadReport}}><label class="admin-field">Desde<input type="date" value={{this.reportSince}} {{on "change" (fn this.updateReportDate "reportSince")}}></label><label class="admin-field">Hasta<input type="date" value={{this.reportUntil}} {{on "change" (fn this.updateReportDate "reportUntil")}}></label><button type="submit" class="admin-primary-button">Consultar</button></form>
            {{#if this.reportSummary}}<div class="ember-report-summary"><article><span>Ventas del período</span><strong>{{this.formatCurrency this.reportSummary.total_ventas}}</strong></article><article><span>Pedidos del período</span><strong>{{this.reportSummary.cantidad_pedidos}}</strong></article></div>{{/if}}
          {{else}}
            {{#if this.isRecipesView}}
              <div class="ember-admin-filters">
                <label class="admin-field">Filtrar recetas por producto
                  <select
                    value={{this.recipeProductFilter}}
                    {{on "change" this.filterRecipesByProduct}}
                  >
                    <option value="">Selecciona un producto…</option>
                    {{#each this.recipeProductOptions as |product|}}
                      <option value={{product.id_producto}} selected={{product.selected}}>{{product.nombre}}</option>
                    {{/each}}
                  </select>
                </label>
              </div>
              {{#if this.recipeProductFilter}}
                <ResourceEditor @config={{this.activeResourceConfig}} @rows={{this.activeResourceRows}} @lookups={{this.lookups}} @onSave={{this.saveResource}} @onDelete={{this.deleteResource}} @onReload={{fn this.loadResourceData this.activeView}} />
              {{else}}
                <p class="admin-empty" role="status">Selecciona un producto para ver o añadir los ingredientes de su receta.</p>
              {{/if}}
            {{else}}
              <ResourceEditor @config={{this.activeResourceConfig}} @rows={{this.activeResourceRows}} @lookups={{this.lookups}} @onSave={{this.saveResource}} @onDelete={{this.deleteResource}} @onReload={{fn this.loadResourceData this.activeView}} />
            {{/if}}
          {{/if}}
        </section>
      </div>
    {{else}}
      <section class="ember-admin-login">
        <LinkTo class="ember-admin-brand" @route="index">Brasa <strong>Viva</strong><span>Administración</span></LinkTo>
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
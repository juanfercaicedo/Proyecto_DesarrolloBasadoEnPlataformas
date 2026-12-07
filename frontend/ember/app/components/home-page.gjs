import Component from '@glimmer/component';
import { registerDestructor } from '@ember/destroyable';
import { action } from '@ember/object';
import { LinkTo } from '@ember/routing';
import { tracked } from '@glimmer/tracking';
import { pageTitle } from 'ember-page-title';
import { on } from '@ember/modifier';
import apiBaseUrl from '../utils/api-base-url';
import { subscribeToCatalogUpdates } from '../utils/catalog-updates';
import filterCatalogProducts, {
  allCategoriesKey,
} from '../utils/filter-catalog-products';
import resolveApiImageUrl from '../utils/resolve-api-image-url';
const customerSessionKey = 'brasa-viva-customer-session';
const catalogCacheKey = 'brasa-viva-public-catalog-v2';
const catalogCacheTtlMs = 5 * 60 * 1000;
const legacyCategoryFallback = [
  'Hamburguesas',
  'Acompañamientos',
  'Bebidas',
  'Postres',
];

function formatPrice(value) {
  return new Intl.NumberFormat('en-US', {
    style: 'currency',
    currency: 'USD',
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  }).format(value / 100);
}

function getProductCategory(product) {
  return product.category
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '');
}

function getCategoryKey(category) {
  return Number.isSafeInteger(category.id_categoria)
    ? String(category.id_categoria)
    : `name:${category.nombre_categoria}`;
}

export default class HomePage extends Component {
  @tracked products = [];
  @tracked categories = [];
  @tracked cart = [];
  @tracked activeCategory = '';
  @tracked searchQuery = '';
  @tracked sortBy = 'featured';
  @tracked isLoading = true;
  @tracked catalogError = '';
  @tracked liveMessage = '';
  @tracked isMenuOpen = false;
  @tracked isCartOpen = false;
  @tracked isDarkTheme = false;
  @tracked orderMode = 'Delivery';
  @tracked customerName = '';
  @tracked customerPhone = '';
  @tracked customerEmail = '';
  @tracked deliveryAddress = '';
  @tracked customerSession = null;
  @tracked savedAddresses = [];
  @tracked selectedAddressId = '';
  @tracked saveAddress = false;
  @tracked addressLabel = '';
  @tracked isSubmitting = false;
  previouslyFocusedElement = null;

  constructor(owner, args) {
    super(owner, args);
    try {
      this.isDarkTheme =
        window.localStorage.getItem('brasa-viva-theme') === 'dark';
    } catch (error) {
      console.error('No se pudo leer la preferencia de tema guardada.', error);
    }
    document.body.dataset.theme = this.isDarkTheme ? 'dark' : 'light';
    const unsubscribeCatalogUpdates = subscribeToCatalogUpdates(() => {
      this.loadProducts();
    });
    registerDestructor(this, unsubscribeCatalogUpdates);
    this.restoreCachedCatalog();
    this.loadProducts();
    this.initializeCustomerSession();
  }

  get visibleProducts() {
    return filterCatalogProducts(
      this.products,
      this.activeCategory,
      this.searchQuery,
      this.sortBy,
    );
  }

  get isAllCategoriesActive() {
    return this.activeCategory === allCategoriesKey;
  }

  get hasActiveFilters() {
    return (
      Boolean(this.searchQuery) ||
      this.sortBy !== 'featured' ||
      !this.isAllCategoriesActive
    );
  }

  get productResultCount() {
    const count = this.visibleProducts.length;
    const noun =
      count === 1 ? 'producto encontrado' : 'productos encontrados';
    return `${count} ${noun}`;
  }

  get categoryTabs() {
    return this.categories.map((category) => ({
      ...category,
      key: getCategoryKey(category),
      isActive: getCategoryKey(category) === this.activeCategory,
    }));
  }

  get itemCount() {
    return this.cart.reduce((count, item) => count + item.quantity, 0);
  }

  get cartTotal() {
    return this.cart.reduce(
      (total, item) => total + (item.price + item.extra) * item.quantity,
      0,
    );
  }

  get isCartEmpty() {
    return this.cart.length === 0;
  }

  get isCartClosed() {
    return !this.isCartOpen;
  }

  get hasNoProducts() {
    return (
      !this.isLoading && !this.catalogError && this.visibleProducts.length === 0
    );
  }

  get isDelivery() {
    return this.orderMode === 'Delivery';
  }

  get isTakeaway() {
    return this.orderMode === 'Para llevar';
  }

  get isDineIn() {
    return this.orderMode === 'En restaurante';
  }

  get hideDeliveryFields() {
    return !this.isDelivery;
  }

  get hideSavedAddressSelect() {
    return !this.isDelivery || !this.customerSession;
  }

  get hideSaveAddressOption() {
    return (
      !this.customerSession ||
      !this.isDelivery ||
      Boolean(this.selectedAddressId)
    );
  }

  get hideAddressLabelInput() {
    return !this.saveAddress || this.hideSaveAddressOption;
  }

  get mobileCartLabel() {
    return this.itemCount
      ? `${this.itemCount} producto(s) · ${formatPrice(this.cartTotal)}`
      : 'Tu pedido está vacío';
  }

  get mobileCartAriaLabel() {
    return this.itemCount
      ? `Abrir tu pedido, ${this.itemCount} productos`
      : 'Abrir tu pedido, vacío';
  }

  get addressLabelRequired() {
    return this.saveAddress && !this.hideSaveAddressOption;
  }

  get headerCartLabel() {
    return this.itemCount
      ? `Abrir carrito, ${this.itemCount} producto${this.itemCount === 1 ? '' : 's'}, total ${formatPrice(this.cartTotal)}`
      : 'Abrir carrito, vacío';
  }

  formatPrice(value) {
    return formatPrice(value);
  }

  cartLineTotal(item) {
    return formatPrice((item.price + item.extra) * item.quantity);
  }

  async readApiResponse(response) {
    let result;
    try {
      result = await response.json();
    } catch {
      throw new Error('El servidor devolvió una respuesta inválida.');
    }
    if (!result || typeof result !== 'object' || Array.isArray(result)) {
      throw new Error('El servidor devolvió una respuesta inválida.');
    }
    return result;
  }

  isValidProduct(product) {
    return Boolean(
      product &&
      typeof product.name === 'string' &&
      Number.isSafeInteger(product.price) &&
      product.price >= 0 &&
      typeof product.description === 'string' &&
      typeof product.category === 'string' &&
      product.category.trim() &&
      (product.categoryId === undefined ||
        (Number.isSafeInteger(product.categoryId) && product.categoryId > 0)) &&
      typeof product.image === 'string' &&
      typeof product.imageAlt === 'string' &&
      typeof product.badge === 'string' &&
      (product.isOrderable === undefined ||
        typeof product.isOrderable === 'boolean') &&
      (product.availabilityReason === undefined ||
        product.availabilityReason === null ||
        ['recipe', 'stock'].includes(product.availabilityReason)) &&
      ['', 'spicy', 'veggie'].includes(product.badgeClass),
    );
  }

  restoreCachedCatalog() {
    let cachedCatalog;
    try {
      cachedCatalog = window.localStorage.getItem(catalogCacheKey);
    } catch (error) {
      console.error('No se pudo leer el menú guardado.', error);
      return;
    }
    if (!cachedCatalog) return;

    try {
      const { savedAt, result } = JSON.parse(cachedCatalog);
      const age = Date.now() - savedAt;
      if (!Number.isSafeInteger(savedAt) || age < 0 || age > catalogCacheTtlMs) {
        this.removeCachedCatalog();
        return;
      }
      this.applyCatalogResult(result);
      this.isLoading = false;
    } catch (error) {
      console.error('No se pudo restaurar el menú guardado.', error);
      this.removeCachedCatalog();
    }
  }

  removeCachedCatalog() {
    try {
      window.localStorage.removeItem(catalogCacheKey);
    } catch (error) {
      console.error('No se pudo eliminar el menú guardado inválido.', error);
    }
  }

  saveCatalogCache(result) {
    try {
      window.localStorage.setItem(
        catalogCacheKey,
        JSON.stringify({ savedAt: Date.now(), result }),
      );
    } catch (error) {
      console.error('No se pudo guardar el menú para la próxima visita.', error);
    }
  }

  applyCatalogResult(result) {
    if (
      !Array.isArray(result.products) ||
      !result.products.every((product) => this.isValidProduct(product))
    ) {
      throw new Error('El catálogo tiene un formato inválido.');
    }
    const categories =
      result.categories === undefined
        ? Array.from(
            new Map(
              [
                ...legacyCategoryFallback.map((name) => [
                  name,
                  { nombre_categoria: name },
                ]),
                ...result.products.map((product) => [
                  product.category,
                  { nombre_categoria: product.category },
                ]),
              ],
            ).values(),
          )
        : result.categories;
    if (
      !Array.isArray(categories) ||
      !categories.every(
        (category) =>
          category &&
          typeof category.nombre_categoria === 'string' &&
          category.nombre_categoria.trim() &&
          (category.id_categoria === undefined ||
            (Number.isSafeInteger(category.id_categoria) &&
              category.id_categoria > 0)),
      ) ||
      !result.products.every((product) =>
        categories.some(
          (category) => category.nombre_categoria === product.category,
        ),
      )
    ) {
      throw new Error('Las categorías del catálogo tienen un formato inválido.');
    }
    this.categories = categories;
    this.products = result.products.map((product) => {
      const isOrderable = product.isOrderable !== false;
      const availabilityReason = isOrderable
        ? null
        : product.availabilityReason || 'stock';
      return {
        ...product,
        image: resolveApiImageUrl(product.image),
        isOrderable,
        availabilityReason,
        availabilityMessage:
          availabilityReason === 'recipe'
            ? 'Configura la receta en Administración para habilitar pedidos.'
            : availabilityReason === 'stock'
              ? 'Agrega inventario vigente de sus ingredientes.'
              : '',
      };
    });
    if (
      this.activeCategory !== allCategoriesKey &&
      !categories.some(
        (category) => getCategoryKey(category) === this.activeCategory,
      )
    ) {
      const defaultCategory =
        categories.find(
          (category) =>
            getProductCategory({ category: category.nombre_categoria }) ===
            'hamburguesas',
        ) || categories[0];
      this.activeCategory = defaultCategory
        ? getCategoryKey(defaultCategory)
        : '';
    }
    this.cart = this.restoreCart();
    this.persistCart();
  }

  async loadProducts() {
    this.isLoading = this.products.length === 0;
    this.catalogError = '';
    try {
      const response = await fetch(`${apiBaseUrl}/products`);
      if (!response.ok) {
        throw new Error(`Error al cargar el catálogo: ${response.status}`);
      }
      const result = await this.readApiResponse(response);
      this.applyCatalogResult(result);
      this.saveCatalogCache(result);
    } catch (error) {
      console.error('No se pudo cargar el catálogo de productos.', error);
      this.catalogError =
        this.products.length > 0
          ? 'No se pudo actualizar el menú; se muestra la última versión guardada.'
          : 'No fue posible cargar el menú. Recarga la página para intentarlo de nuevo.';
      this.liveMessage = this.catalogError;
    } finally {
      this.isLoading = false;
    }
  }

  isValidCartItem(item) {
    if (!item || typeof item !== 'object') return false;
    const product = this.products.find(
      (candidate) =>
        candidate.name === item?.name && candidate.price === item?.price,
    );
    return Boolean(
      product &&
      product.isOrderable !== false &&
      Number.isSafeInteger(item.extra) &&
      [0, 150].includes(item.extra) &&
      Number.isSafeInteger(item.quantity) &&
      item.quantity >= 1 &&
      item.quantity <= 99 &&
      item.customization ===
        (item.extra === 150 ? 'Queso extra' : 'Sin extras'),
    );
  }

  restoreCart() {
    try {
      const storedCart = window.localStorage.getItem('brasa-viva-cart');
      if (storedCart === null) return [];
      const parsedCart = JSON.parse(storedCart);
      if (
        !Array.isArray(parsedCart) ||
        !parsedCart.every((item) => this.isValidCartItem(item))
      ) {
        throw new Error('Los artículos guardados tienen un formato inválido.');
      }
      return parsedCart;
    } catch (error) {
      console.error('No se pudo restaurar el carrito guardado.', error);
      this.liveMessage =
        'No se pudo restaurar el carrito guardado. El pedido empieza vacío.';
      return [];
    }
  }

  persistCart() {
    try {
      window.localStorage.setItem('brasa-viva-cart', JSON.stringify(this.cart));
      return true;
    } catch (error) {
      console.error('No se pudo guardar el carrito.', error);
      return false;
    }
  }

  @action
  toggleMenu() {
    this.isMenuOpen = !this.isMenuOpen;
  }

  @action
  closeMenu() {
    this.isMenuOpen = false;
  }

  @action
  handleMenuKeydown(event) {
    if (event.key === 'Escape' && this.isMenuOpen) {
      this.isMenuOpen = false;
      document.querySelector('.menu-toggle')?.focus();
    }
  }

  @action
  toggleTheme() {
    this.isDarkTheme = !this.isDarkTheme;
    document.body.dataset.theme = this.isDarkTheme ? 'dark' : 'light';
    this.liveMessage = this.isDarkTheme
      ? 'Modo oscuro activado.'
      : 'Modo claro activado.';
    try {
      window.localStorage.setItem(
        'brasa-viva-theme',
        this.isDarkTheme ? 'dark' : 'light',
      );
    } catch (error) {
      console.error('No se pudo guardar la preferencia de tema.', error);
      this.liveMessage += ' No se pudo guardar la preferencia.';
    }
  }

  @action
  selectCategory(event) {
    this.activeCategory = event.currentTarget.dataset.category;
    this.liveMessage = `Categoría ${event.currentTarget.textContent.trim()} seleccionada.`;
  }

  @action
  updateSearch(event) {
    this.searchQuery = event.target.value;
  }

  @action
  updateSort(event) {
    this.sortBy = event.target.value;
  }

  @action
  clearCatalogFilters() {
    this.activeCategory = allCategoriesKey;
    this.searchQuery = '';
    this.sortBy = 'featured';
  }

  @action
  addProduct(event) {
    const button = event.target.closest('.add-button');
    const card = button?.closest('.product-card');
    const product = this.products.find(
      (item) => item.name === card?.dataset.product,
    );
    if (!product || !product.isOrderable) {
      this.liveMessage = 'Este producto no está disponible para pedidos.';
      return;
    }

    const hasExtraCheese = window.confirm(
      `¿Quieres agregar queso extra a ${product.name} por $1.50?\nAceptar: queso extra · Cancelar: sin extras`,
    );
    const extra = hasExtraCheese ? 150 : 0;
    const customization = hasExtraCheese ? 'Queso extra' : 'Sin extras';
    const existing = this.cart.find(
      (item) => item.name === product.name && item.extra === extra,
    );
    if (existing?.quantity >= 99) {
      this.liveMessage = `No puedes agregar más de 99 unidades de ${product.name}.`;
      return;
    }

    this.cart = existing
      ? this.cart.map((item) =>
          item === existing ? { ...item, quantity: item.quantity + 1 } : item,
        )
      : [
          ...this.cart,
          {
            name: product.name,
            price: product.price,
            extra,
            customization,
            quantity: 1,
          },
        ];
    const saved = this.persistCart();
    this.liveMessage = `${product.name} agregado. ${customization}.${saved ? '' : ' No se pudo guardar el carrito.'}`;
    this.openCart(event);
  }

  @action
  changeQuantity(event) {
    const button = event.target.closest('button[data-index]');
    if (!button) return;
    const index = Number(button.dataset.index);
    const item = this.cart[index];
    if (!item) return;
    if (button.dataset.action === 'increase' && item.quantity >= 99) {
      this.liveMessage = `No puedes agregar más de 99 unidades de ${item.name}.`;
      return;
    }

    const itemName = item.name;
    const quantity =
      item.quantity + (button.dataset.action === 'increase' ? 1 : -1);
    this.cart =
      quantity > 0
        ? this.cart.map((cartItem, cartIndex) =>
            cartIndex === index ? { ...cartItem, quantity } : cartItem,
          )
        : this.cart.filter((_, cartIndex) => cartIndex !== index);
    const saved = this.persistCart();
    this.liveMessage =
      quantity > 0
        ? `${itemName}: cantidad ${quantity}. Total: ${formatPrice(this.cartTotal)}.${saved ? '' : ' No se pudo guardar el carrito.'}`
        : `${itemName} eliminado del pedido. Total: ${formatPrice(this.cartTotal)}.${saved ? '' : ' No se pudo guardar el carrito.'}`;
  }

  @action
  openCart(event) {
    this.previouslyFocusedElement =
      event.target.closest('button') ?? event.currentTarget;
    this.isCartOpen = true;
    requestAnimationFrame(() => document.querySelector('#close-cart')?.focus());
  }

  @action
  closeCart() {
    this.isCartOpen = false;
    requestAnimationFrame(() => this.previouslyFocusedElement?.focus());
  }

  @action
  closeCartOnBackdrop(event) {
    if (event.target === event.currentTarget) this.closeCart();
  }

  @action
  handleDrawerKeydown(event) {
    if (event.key === 'Escape') {
      this.closeCart();
      return;
    }
    if (event.key !== 'Tab') return;

    const focusableElements = Array.from(
      event.currentTarget.querySelectorAll(
        'button:not([disabled]):not([tabindex="-1"]), input:not([disabled]), select:not([disabled]), [href], [tabindex]:not([tabindex="-1"])',
      ),
    ).filter((element) => !element.closest('[hidden]'));
    const firstElement = focusableElements[0];
    const lastElement = focusableElements[focusableElements.length - 1];

    if (event.shiftKey && document.activeElement === firstElement) {
      event.preventDefault();
      lastElement?.focus();
    } else if (!event.shiftKey && document.activeElement === lastElement) {
      event.preventDefault();
      firstElement?.focus();
    }
  }

  @action
  changeOrderMode(event) {
    this.orderMode = event.target.value;
    if (!this.isDelivery) {
      this.selectedAddressId = '';
      this.deliveryAddress = '';
      this.saveAddress = false;
    }
  }

  @action
  selectSavedAddress(event) {
    this.selectedAddressId = event.target.value;
    const selected = this.savedAddresses.find(
      (address) => String(address.id) === this.selectedAddressId,
    );
    this.deliveryAddress = selected?.address ?? '';
    this.saveAddress = false;
  }

  @action
  updateDeliveryAddress(event) {
    this.deliveryAddress = event.target.value;
    if (this.selectedAddressId) this.selectedAddressId = '';
  }

  @action
  updateName(event) {
    this.customerName = event.target.value;
  }

  @action
  updatePhone(event) {
    this.customerPhone = event.target.value;
  }

  @action
  updateEmail(event) {
    this.customerEmail = event.target.value;
  }

  @action
  updateAddressLabel(event) {
    this.addressLabel = event.target.value;
  }

  @action
  updateSaveAddress(event) {
    this.saveAddress = event.target.checked;
  }

  async loadSavedAddresses(token) {
    const response = await fetch(`${apiBaseUrl}/customer/addresses`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    const result = await this.readApiResponse(response);
    if (!response.ok || !Array.isArray(result.data)) {
      throw new Error(
        result.error ?? 'No se pudieron cargar las direcciones guardadas.',
      );
    }
    this.savedAddresses = result.data;
  }

  async initializeCustomerSession() {
    let token;
    try {
      token = window.sessionStorage.getItem(customerSessionKey);
    } catch (error) {
      console.error('No se pudo leer la sesión del cliente.', error);
      return;
    }
    if (!token) return;

    try {
      const response = await fetch(`${apiBaseUrl}/customer/session`, {
        headers: { Authorization: `Bearer ${token}` },
      });
      const result = await this.readApiResponse(response);
      if (!response.ok || !result.user)
        throw new Error(result.error ?? 'Inicia sesión nuevamente.');
      this.customerSession = result.user;
      this.customerName = result.user.name;
      this.customerPhone = result.user.phone;
      this.customerEmail = result.user.email;
      await this.loadSavedAddresses(token);
    } catch (error) {
      if (/Inicia sesión/i.test(error.message)) {
        window.sessionStorage.removeItem(customerSessionKey);
        this.liveMessage =
          'Tu sesión venció. Puedes iniciar sesión nuevamente desde Mi cuenta.';
      } else {
        console.error(
          'No se pudieron cargar los datos de la cuenta del cliente.',
          error,
        );
        this.liveMessage =
          'No se pudieron cargar tus datos guardados. Puedes continuar como invitado.';
      }
    }
  }

  @action
  async submitOrder(event) {
    event.preventDefault();
    if (this.isCartEmpty) {
      this.liveMessage = 'Agrega un producto antes de confirmar.';
      return;
    }

    const formData = new FormData(event.currentTarget);
    const customer = {
      name: String(formData.get('name') ?? '').trim(),
      phone: String(formData.get('phone') ?? ''),
      email: String(formData.get('email') ?? '').trim(),
    };
    const token = window.sessionStorage.getItem(customerSessionKey);
    const shouldSaveAddress = Boolean(
      token && this.isDelivery && this.saveAddress,
    );
    this.isSubmitting = true;
    this.liveMessage = 'Enviando tu pedido.';

    try {
      const mode = this.orderMode;
      const response = await fetch(`${apiBaseUrl}/orders`, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          ...(token ? { Authorization: `Bearer ${token}` } : {}),
        },
        body: JSON.stringify({
          customer,
          mode,
          address: this.deliveryAddress,
          ...(this.isDelivery && this.selectedAddressId
            ? { addressId: Number(this.selectedAddressId) }
            : {}),
          ...(shouldSaveAddress
            ? { saveAddress: true, addressLabel: this.addressLabel.trim() }
            : {}),
          items: this.cart.map(({ name, quantity, extra }) => ({
            name,
            quantity,
            extra,
          })),
        }),
      });
      const result = await this.readApiResponse(response);
      if (!response.ok)
        throw new Error(result.error ?? 'No fue posible registrar el pedido.');

      this.cart = [];
      const saved = this.persistCart();
      const orderMessage = `Pedido ${result.order.id} recibido. Total ${formatPrice(result.order.total)}.`;
      this.isCartOpen = false;
      this.deliveryAddress = '';
      this.selectedAddressId = '';
      this.saveAddress = false;
      this.addressLabel = '';
      this.orderMode = 'Delivery';
      if (!this.customerSession) {
        this.customerName = '';
        this.customerPhone = '';
        this.customerEmail = '';
      }
      if (shouldSaveAddress) {
        try {
          await this.loadSavedAddresses(token);
        } catch (error) {
          console.error(
            'El pedido se guardó, pero no se pudo actualizar la lista de direcciones.',
            error,
          );
          this.liveMessage = `Pedido ${result.order.id} recibido. No se pudo actualizar la lista de direcciones.`;
        }
      }
      if (!this.liveMessage.startsWith('Pedido '))
        this.liveMessage = orderMessage;
      window.alert(
        `Gracias, ${customer.name}.\nPedido recibido para ${mode}.\nCódigo: ${result.order.id}\nTotal: ${formatPrice(result.order.total)}${saved ? '' : '\nNo se pudo actualizar el carrito guardado.'}`,
      );
    } catch (error) {
      this.liveMessage = error.message;
      window.alert(error.message);
    } finally {
      this.isSubmitting = false;
    }
  }

  <template>
    {{pageTitle "Brasa Viva | Sabor que se nota"}}
    <header class="site-header">
      <a class="brand" href="#inicio" aria-label="Brasa Viva, inicio">
        <span class="brand-mark">BV</span><span>Brasa
          <strong>Viva</strong></span>
      </a>
      <button
        class="menu-toggle"
        type="button"
        aria-label={{if this.isMenuOpen "Cerrar menú" "Abrir menú"}}
        aria-controls="main-nav"
        aria-expanded={{if this.isMenuOpen "true" "false"}}
        {{on "click" this.toggleMenu}}
        {{on "keydown" this.handleMenuKeydown}}
      >
        <svg aria-hidden="true" viewBox="0 0 24 24" focusable="false"><path
            d="M4 6h16M4 12h16M4 18h16"
          ></path></svg>
      </button>
      <nav
        class="main-nav {{if this.isMenuOpen 'is-open'}}"
        id="main-nav"
        aria-label="Navegación principal"
      >
        <a
          href="#menu"
          {{on "click" this.closeMenu}}
          {{on "keydown" this.handleMenuKeydown}}
        >Menú</a><a
          href="#promos"
          {{on "click" this.closeMenu}}
          {{on "keydown" this.handleMenuKeydown}}
        >Promos</a><a
          href="#ubicaciones"
          {{on "click" this.closeMenu}}
          {{on "keydown" this.handleMenuKeydown}}
        >Ubicaciones</a><LinkTo
          class="main-nav-account"
          @route="account"
          {{on "click" this.closeMenu}}
          {{on "keydown" this.handleMenuKeydown}}
        >Iniciar sesión</LinkTo>
      </nav>
      <div class="header-actions">
        <button
          class="header-cart"
          type="button"
          aria-label={{this.headerCartLabel}}
          aria-controls="order-drawer"
          aria-haspopup="dialog"
          aria-expanded={{if this.isCartOpen "true" "false"}}
          {{on "click" this.openCart}}
        >
          <svg aria-hidden="true" viewBox="0 0 24 24" focusable="false"><path
              d="M3 4h2l2.2 10.2a2 2 0 0 0 2 1.6h7.9a2 2 0 0 0 1.9-1.4L21 8H6"
            ></path><circle cx="10" cy="20" r="1"></circle><circle
              cx="18"
              cy="20"
              r="1"
            ></circle></svg>
          <span
            class="header-cart-count"
            aria-hidden="true"
          >{{this.itemCount}}</span>
        </button>
        <button
          class="theme-toggle"
          type="button"
          aria-label={{if
            this.isDarkTheme
            "Activar modo claro"
            "Activar modo oscuro"
          }}
          aria-pressed={{if this.isDarkTheme "true" "false"}}
          title={{if
            this.isDarkTheme
            "Activar modo claro"
            "Activar modo oscuro"
          }}
          {{on "click" this.toggleTheme}}
        ><span aria-hidden="true">{{if
              this.isDarkTheme
              "☀"
              "☾"
            }}</span></button>
        <LinkTo
          class="header-admin"
          @route="admin"
          aria-label="Abrir el panel de administración"
        ><span class="header-admin-full">Administración</span><span
            class="header-admin-short"
            aria-hidden="true"
          >Admin</span></LinkTo>
        <a class="header-order" href="#menu">Pedir ahora
          <span aria-hidden="true">↗</span></a>
      </div>
    </header>

    <main>
      <section class="hero" id="inicio">
        <div class="hero-copy">
          <p class="eyebrow">Hecho al momento · Desde 2018</p>
          <h1>El hambre<br /><em>pide fuego.</em></h1>
          <p class="hero-text">Hamburguesas artesanales, papas crujientes y
            salsas de la casa. Sabor honesto para comerlo como quieras.</p>
          <div class="hero-actions"><a
              class="button button-primary"
              href="#menu"
            >Ver el menú <span aria-hidden="true">↓</span></a><a
              class="button button-quiet"
              href="#ubicaciones"
            >Encontrar restaurante <span aria-hidden="true">⌖</span></a></div>
          <div class="hero-note"><span class="status-dot"></span>
            Ordena online y recoge en 20 min</div>
        </div>
        <div class="hero-image">
          <img
            src="https://images.unsplash.com/photo-1568901346375-23c9450c58cd?auto=format&amp;fit=crop&amp;w=1200&amp;q=85"
            alt="Hamburguesa artesanal con queso, lechuga y tomate"
          />
          <div class="image-sticker">100%<br /><span>casero</span></div>
          <div class="hero-caption"><span>01</span><strong>La clásica que<br
              />nunca falla.</strong></div>
        </div>
      </section>

      <section class="order-strip" aria-label="Opciones de pedido">
        <div class="strip-intro"><span class="flame">✦</span><span>¿Cómo lo
            quieres?</span></div>
        <a href="#menu"><strong>Delivery</strong><small>Hasta tu puerta
            <span>→</span></small></a>
        <a href="#ubicaciones"><strong>Para llevar</strong><small>Recoge sin
            esperar
            <span>→</span></small></a>
        <a href="#ubicaciones"><strong>En restaurante</strong><small>Encuentra
            tu mesa
            <span>→</span></small></a>
      </section>

      <section class="menu-section" id="menu">
        <div class="section-heading"><div><p class="eyebrow">Directo de la
              parrilla</p><h2>Los favoritos<br /><em>de la casa</em></h2></div><a
            class="text-link"
            href="#menu"
          >Ver menú completo <span>↗</span></a></div>
        <div
          class="category-tabs"
          role="group"
          aria-label="Filtrar productos por categoría"
        >
          <button
            class={{if this.isAllCategoriesActive "active"}}
            type="button"
            data-category="all"
            aria-pressed={{if this.isAllCategoriesActive "true" "false"}}
            {{on "click" this.selectCategory}}
          >Todo el menú</button>
          {{#each this.categoryTabs key="key" as |category|}}
            <button
              class={{if category.isActive "active"}}
              type="button"
              data-category={{category.key}}
              aria-pressed={{if category.isActive "true" "false"}}
              {{on "click" this.selectCategory}}
            >{{category.nombre_categoria}}</button>
          {{/each}}
        </div>
        <div class="catalog-filters">
          <label class="catalog-filter-field">Buscar productos
            <input
              type="search"
              value={{this.searchQuery}}
              placeholder="Nombre o descripción"
              autocomplete="off"
              {{on "input" this.updateSearch}}
            />
          </label>
          <label class="catalog-filter-field">Ordenar por
            <select value={{this.sortBy}} {{on "change" this.updateSort}}>
              <option value="featured">Recomendados</option>
              <option value="name">Nombre (A-Z)</option>
              <option value="price-ascending">Precio: menor a mayor</option>
              <option value="price-descending">Precio: mayor a menor</option>
            </select>
          </label>
          <button
            class="catalog-clear-filters"
            type="button"
            disabled={{not this.hasActiveFilters}}
            {{on "click" this.clearCatalogFilters}}
          >Limpiar filtros</button>
        </div>
        {{#unless this.isLoading}}
          {{#unless this.catalogError}}
            <p class="catalog-result-count" role="status">
              {{this.productResultCount}}
            </p>
          {{/unless}}
        {{/unless}}
        {{#if this.isLoading}}<p class="category-empty" role="status">Cargando
            el menú…</p>{{/if}}
        {{#if this.catalogError}}<p
            class="category-empty"
            role="alert"
          >{{this.catalogError}}</p>{{/if}}
        {{#if this.hasNoProducts}}
          <p class="category-empty" role="status">
            {{#if this.searchQuery}}
              No encontramos productos que coincidan con "{{this.searchQuery}}".
            {{else if this.isAllCategoriesActive}}
              Aún no hay productos disponibles.
            {{else}}
              Aún no hay productos en esta categoría.
            {{/if}}
          </p>
        {{/if}}
        <div class="product-grid">
          {{#each this.visibleProducts key="name" as |product|}}
            <article class="product-card" data-product={{product.name}}>
              <div class="product-image"><img
                  src={{product.image}}
                  alt={{product.imageAlt}}
                  loading="lazy"
                  decoding="async"
                /><span
                  class="tag {{product.badgeClass}}"
                >{{if product.isOrderable product.badge "No disponible"}}</span></div>
              <div class="product-info"><div><h3>{{product.name}}</h3><p
                  >{{product.description}}</p>{{#unless product.isOrderable}}<p class="product-unavailable-note">{{product.availabilityMessage}}</p>{{/unless}}</div><strong
                  class="price"
                >{{this.formatPrice product.price}}</strong></div>
              <button
                class="add-button"
                type="button"
                disabled={{not product.isOrderable}}
                aria-label={{if product.isOrderable "Personalizar y agregar al pedido" "Producto no disponible para pedido"}}
                {{on "click" this.addProduct}}
              >{{if product.isOrderable "+" "–"}}</button>
            </article>
          {{/each}}
        </div>
      </section>

      <section class="promo-section" id="promos">
        <div class="promo-copy"><p class="eyebrow">Solo por esta semana</p><h2
          >Combo de<br /><em>medio día</em></h2><p>Tu hamburguesa favorita +
            papas BV + bebida fría.</p><a
            class="button button-dark"
            href="#menu"
          >Lo quiero <span>↗</span></a></div>
        <div class="promo-image"><img
            src="https://images.unsplash.com/photo-1573080496219-bb080dd4f877?auto=format&amp;fit=crop&amp;w=1000&amp;q=85"
            alt="Papas fritas doradas con salsa de tomate"
            loading="lazy"
            decoding="async"
          /></div>
        <div class="promo-price"><small>Desde</small><strong
          >$15.99</strong><span>Ahorras $3.00</span></div>
      </section>

      <section class="locations-section" id="ubicaciones">
        <div><p class="eyebrow">Siempre cerca de ti</p><h2>Encuentra tu<br /><em
            >Brasa Viva</em></h2><p class="location-text">Elige tu restaurante
            más cercano y mira los horarios de atención.</p></div>
        <div class="location-card"><div
            class="map-placeholder"
            aria-hidden="true"
          ><span class="map-pin">⌖</span><span
              class="map-road road-one"
            ></span><span class="map-road road-two"></span></div><div
            class="location-details"
          ><span class="open-label"><span class="status-dot"></span>
              Abierto ahora</span><h3>Brasa Viva Centro</h3><p>Cra. 7 # 72-41 ·
              Bogotá</p><a
              href="https://www.google.com/maps/search/?api=1&amp;query=Cra.%207%20%23%2072-41%2C%20Bogot%C3%A1"
              aria-label="Cómo llegar a Cra. 7 # 72-41, Bogotá en Google Maps"
              rel="noreferrer"
            >Cómo llegar <span aria-hidden="true">↗</span></a></div></div>
      </section>
    </main>

    <footer class="site-footer"><div class="brand"><span
          class="brand-mark"
        >BV</span><span>Brasa <strong>Viva</strong></span></div><p>Sabor que se
        nota.</p><div class="footer-links"><a
          href="https://www.instagram.com/"
          rel="noreferrer"
        >Instagram</a><a href="mailto:hola@brasaviva.co">Contacto</a><a
          href="#inicio"
        >Privacidad</a><LinkTo @route="admin">Administración</LinkTo></div><small>© 2024 Brasa Viva</small></footer>

    <div
      class="order-drawer {{if this.isCartOpen 'is-open'}}"
      id="order-drawer"
      hidden={{this.isCartClosed}}
      aria-hidden={{if this.isCartOpen "false" "true"}}
      aria-modal="true"
      aria-labelledby="cart-title"
      role="dialog"
      tabindex="-1"
      {{on "keydown" this.handleDrawerKeydown}}
    >
      <button
        class="drawer-backdrop"
        type="button"
        aria-hidden="true"
        tabindex="-1"
        {{on "click" this.closeCartOnBackdrop}}
      ></button>
      <div class="drawer-panel">
        <button
          class="drawer-close"
          id="close-cart"
          type="button"
          aria-label="Cerrar pedido"
          {{on "click" this.closeCart}}
        >×</button>
        <p class="eyebrow">Tu selección</p><h2 id="cart-title" tabindex="-1">Tu
          pedido</h2>
        <fieldset class="order-mode"><legend>¿Cómo lo quieres?</legend>
          <label><input
              type="radio"
              name="order-mode"
              value="Delivery"
              checked={{this.isDelivery}}
              {{on "change" this.changeOrderMode}}
            />
            Delivery</label>
          <label><input
              type="radio"
              name="order-mode"
              value="Para llevar"
              checked={{this.isTakeaway}}
              {{on "change" this.changeOrderMode}}
            />
            Para llevar</label>
          <label><input
              type="radio"
              name="order-mode"
              value="En restaurante"
              checked={{this.isDineIn}}
              {{on "change" this.changeOrderMode}}
            />
            En restaurante</label>
        </fieldset>
        <ul class="cart-list">
          {{#each this.cart key="name" as |item index|}}
            <li class="cart-item"><div><strong>{{item.name}}</strong><small
                >{{item.customization}}</small><span>{{this.cartLineTotal
                    item
                  }}</span></div><div class="quantity-controls"><button
                  type="button"
                  data-action="decrease"
                  data-index={{index}}
                  aria-label="Quitar una unidad"
                  {{on "click" this.changeQuantity}}
                >−</button><span
                  aria-label="Cantidad"
                >{{item.quantity}}</span><button
                  type="button"
                  data-action="increase"
                  data-index={{index}}
                  aria-label="Agregar una unidad"
                  {{on "click" this.changeQuantity}}
                >+</button></div></li>
          {{/each}}
        </ul>
        {{#if this.isCartEmpty}}<p class="empty-cart">Tu pedido está vacío.</p>{{/if}}
        <div class="cart-total"><span>Total</span><strong>{{this.formatPrice
              this.cartTotal
            }}</strong></div>
        <form class="checkout-form" {{on "submit" this.submitOrder}}>
          <div class="checkout-field"><label
              for="customer-name"
            >Nombre</label><input
              id="customer-name"
              name="name"
              type="text"
              autocomplete="name"
              minlength="2"
              maxlength="100"
              value={{this.customerName}}
              readonly={{if this.customerSession true false}}
              required
              {{on "input" this.updateName}}
            /></div>
          <div class="checkout-field"><label
              for="customer-phone"
            >Teléfono</label><input
              id="customer-phone"
              name="phone"
              type="tel"
              autocomplete="tel"
              inputmode="numeric"
              pattern="[0-9]{7,15}"
              minlength="7"
              maxlength="15"
              value={{this.customerPhone}}
              readonly={{if this.customerSession true false}}
              required
              {{on "input" this.updatePhone}}
            /></div>
          <div class="checkout-field" hidden={{this.hideDeliveryFields}}>
            <label for="saved-delivery-address">Dirección frecuente</label>
            <select
              id="saved-delivery-address"
              name="savedAddress"
              value={{this.selectedAddressId}}
              hidden={{this.hideSavedAddressSelect}}
              {{on "change" this.selectSavedAddress}}
            ><option value="">Escribir una dirección nueva</option>{{#each
                this.savedAddresses key="id"
                as |address|
              }}<option value={{address.id}}>{{address.label}}:
                  {{address.address}}{{#if address.reference}}
                    ({{address.reference}}){{/if}}</option>{{/each}}</select>
            <label for="delivery-address">Dirección de entrega</label><input
              id="delivery-address"
              name="address"
              type="text"
              autocomplete="street-address"
              maxlength="255"
              value={{this.deliveryAddress}}
              required={{this.isDelivery}}
              readonly={{if this.selectedAddressId true false}}
              {{on "input" this.updateDeliveryAddress}}
            />
            <div
              class="save-address-option"
              hidden={{this.hideSaveAddressOption}}
            ><label><input
                  type="checkbox"
                  checked={{this.saveAddress}}
                  {{on "change" this.updateSaveAddress}}
                />
                Guardar como dirección frecuente</label><input
                type="text"
                maxlength="40"
                placeholder="Nombre, por ejemplo Casa"
                aria-label="Nombre para la dirección frecuente"
                value={{this.addressLabel}}
                hidden={{this.hideAddressLabelInput}}
                required={{this.addressLabelRequired}}
                {{on "input" this.updateAddressLabel}}
              /></div>
          </div>
          <div class="checkout-field"><label for="customer-email">Correo
              electrónico</label><input
              id="customer-email"
              name="email"
              type="email"
              autocomplete="email"
              maxlength="254"
              value={{this.customerEmail}}
              readonly={{if this.customerSession true false}}
              required
              {{on "input" this.updateEmail}}
            /><small>Ingresa un correo válido, por ejemplo nombre@correo.com.</small></div>
            <p class="checkout-account-link"><LinkTo @route="account">¿Ya tienes
              cuenta? Inicia sesión para ver tus direcciones frecuentes.</LinkTo></p>
          <button
            class="button button-primary checkout-button"
            type="submit"
            disabled={{this.isSubmitting}}
          >Confirmar pedido <span aria-hidden="true">↗</span></button>
        </form>
      </div>
    </div>
    <p class="sr-only" aria-live="polite">{{this.liveMessage}}</p>
    <button
      class="mobile-order"
      type="button"
      aria-label={{this.mobileCartAriaLabel}}
      aria-controls="order-drawer"
      aria-haspopup="dialog"
      aria-expanded={{if this.isCartOpen "true" "false"}}
      {{on "click" this.openCart}}
    ><span>{{this.mobileCartLabel}}</span><strong>Pedir ahora
        <span aria-hidden="true">→</span></strong></button>
  </template>
}

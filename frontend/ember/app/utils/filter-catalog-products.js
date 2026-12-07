export const allCategoriesKey = 'all';

function normalizeText(value) {
  return value
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();
}

function getProductCategoryKey(product) {
  return Number.isSafeInteger(product.categoryId)
    ? String(product.categoryId)
    : `name:${product.category}`;
}

export default function filterCatalogProducts(
  products,
  activeCategory,
  searchQuery,
  sortBy,
) {
  const query = normalizeText(searchQuery.trim());
  const filteredProducts = products.filter((product) => {
    const matchesCategory =
      activeCategory === allCategoriesKey ||
      getProductCategoryKey(product) === activeCategory;
    const searchableText = normalizeText(
      `${product.name} ${product.description}`,
    );
    return matchesCategory && (!query || searchableText.includes(query));
  });

  if (sortBy === 'name') {
    return filteredProducts.sort((left, right) =>
      left.name.localeCompare(right.name, 'es', { sensitivity: 'base' }),
    );
  }
  if (sortBy === 'price-ascending') {
    return filteredProducts.sort((left, right) => left.price - right.price);
  }
  if (sortBy === 'price-descending') {
    return filteredProducts.sort((left, right) => right.price - left.price);
  }
  return filteredProducts;
}

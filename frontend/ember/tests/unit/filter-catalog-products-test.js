import { module, test } from 'qunit';
import filterCatalogProducts, {
  allCategoriesKey,
} from '../../app/utils/filter-catalog-products';

module('Unit | Utility | filter catalog products', function () {
  const products = [
    {
      name: 'Clásica',
      description: 'Hamburguesa con queso',
      category: 'Hamburguesas',
      categoryId: 1,
      price: 1200,
    },
    {
      name: 'Limonada',
      description: 'Bebida fría de limón',
      category: 'Bebidas',
      categoryId: 2,
      price: 500,
    },
    {
      name: 'Doble',
      description: 'Hamburguesa doble',
      category: 'Hamburguesas',
      categoryId: 1,
      price: 1800,
    },
  ];

  test('matches category and accent-insensitive search', function (assert) {
    const results = filterCatalogProducts(
      products,
      '1',
      'clasica',
      'featured',
    );

    assert.deepEqual(
      results.map((product) => product.name),
      ['Clásica'],
    );
  });

  test('sorts the whole menu by name and price', function (assert) {
    assert.deepEqual(
      filterCatalogProducts(products, allCategoriesKey, '', 'name').map(
        (product) => product.name,
      ),
      ['Clásica', 'Doble', 'Limonada'],
    );
    assert.deepEqual(
      filterCatalogProducts(
        products,
        allCategoriesKey,
        '',
        'price-ascending',
      ).map((product) => product.price),
      [500, 1200, 1800],
    );
    assert.deepEqual(
      filterCatalogProducts(
        products,
        allCategoriesKey,
        '',
        'price-descending',
      ).map((product) => product.price),
      [1800, 1200, 500],
    );
  });

  test('keeps the recommended catalog order', function (assert) {
    const results = filterCatalogProducts(
      products,
      allCategoriesKey,
      '',
      'featured',
    );

    assert.deepEqual(
      results.map((product) => product.name),
      ['Clásica', 'Limonada', 'Doble'],
    );
  });
});

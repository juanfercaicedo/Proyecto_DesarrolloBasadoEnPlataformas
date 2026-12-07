import { module, test } from 'qunit';
import filterIngredientsAwaitingOrder from '../../app/utils/filter-ingredients-awaiting-order';

module('Unit | Utility | filter ingredients awaiting order', function () {
  test('hides ingredients with pending orders but keeps received orders actionable', function (assert) {
    const ingredients = [
      { id_ingrediente: 1, nombre: 'Carne' },
      { id_ingrediente: 2, nombre: 'Pan' },
      { id_ingrediente: 3, nombre: 'Queso' },
    ];
    const supplierOrders = [
      { id_ingrediente: 1, estado: 'Pendiente' },
      { id_ingrediente: 2, estado: 'Recibido' },
    ];

    assert.deepEqual(
      filterIngredientsAwaitingOrder(ingredients, supplierOrders).map(
        (ingredient) => ingredient.id_ingrediente,
      ),
      [2, 3],
    );
  });
});

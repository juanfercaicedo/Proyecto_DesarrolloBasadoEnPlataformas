export default function filterIngredientsAwaitingOrder(ingredients, supplierOrders) {
  const pendingIngredientIds = new Set(
    supplierOrders
      .filter((order) => order.estado === 'Pendiente')
      .map((order) => String(order.id_ingrediente)),
  );

  return ingredients.filter(
    (ingredient) => !pendingIngredientIds.has(String(ingredient.id_ingrediente)),
  );
}

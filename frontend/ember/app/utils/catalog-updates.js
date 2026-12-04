const catalogUpdatedEvent = 'brasa-viva:catalog-updated';
const catalogUpdatedStorageKey = 'brasa-viva:catalog-updated';

export function notifyCatalogUpdated() {
  window.dispatchEvent(new Event(catalogUpdatedEvent));
  try {
    window.localStorage.setItem(
      catalogUpdatedStorageKey,
      `${Date.now()}-${Math.random()}`,
    );
  } catch (error) {
    console.error('No se pudo notificar el cambio del catálogo a otras pestañas.', error);
  }
}

export function subscribeToCatalogUpdates(callback) {
  const handleStorage = (event) => {
    if (event.key === catalogUpdatedStorageKey) callback();
  };
  window.addEventListener(catalogUpdatedEvent, callback);
  window.addEventListener('storage', handleStorage);

  return () => {
    window.removeEventListener(catalogUpdatedEvent, callback);
    window.removeEventListener('storage', handleStorage);
  };
}

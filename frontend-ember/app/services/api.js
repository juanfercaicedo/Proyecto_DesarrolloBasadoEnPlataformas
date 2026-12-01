import Service from '@ember/service';

export default class ApiService extends Service {
  get baseUrl() {
    const localHosts = new Set(['localhost', '127.0.0.1']);
    return localHosts.has(window.location.hostname)
      ? 'http://localhost:3000/api'
      : 'https://brasa-viva-api.onrender.com/api';
  }

  async request(path, options = {}) {
    const url = `${this.baseUrl}${path.startsWith('/') ? path : `/${path}`}`;
    const headers = {
      ...(options.body ? { 'Content-Type': 'application/json' } : {}),
      ...options.headers,
    };

    const response = await fetch(url, {
      ...options,
      headers,
    });

    const isJson = response.headers
      .get('content-type')
      ?.includes('application/json');
    const payload = isJson ? await response.json() : null;

    if (!response.ok) {
      const message =
        payload?.error ||
        payload?.message ||
        `Error ${response.status} al comunicarse con el servidor.`;
      const error = new Error(message);
      error.status = response.status;
      error.payload = payload;
      throw error;
    }

    return payload;
  }
}
const configuredUrl = window.BRASA_API_URL || import.meta.env.VITE_BRASA_API_URL;
const defaultUrl = import.meta.env.DEV
  ? '/api'
  : 'https://brasa-viva-api.onrender.com/api';
const apiUrl = (configuredUrl || defaultUrl).replace(/\/+$/, '');

export default apiUrl.endsWith('/api') ? apiUrl : `${apiUrl}/api`;
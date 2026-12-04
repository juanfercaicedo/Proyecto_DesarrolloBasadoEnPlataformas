import apiBaseUrl from './api-base-url';

export default function resolveApiImageUrl(imageUrl) {
  if (typeof imageUrl !== 'string' || !imageUrl.startsWith('/api/')) return imageUrl;
  if (apiBaseUrl.startsWith('/')) return imageUrl;
  return `${new URL(apiBaseUrl).origin}${imageUrl}`;
}

import { Platform } from 'react-native';

/** True for phone browsers, including Mobile Safari. Desktop Safari stays desktop. */
export function detectPhoneBrowser() {
  if (Platform.OS !== 'web' || typeof navigator === 'undefined') return false;
  const ua = String(navigator.userAgent || navigator.vendor || '');
  if (/iPad/i.test(ua)) return false;
  if (/iPhone|iPod|Android.+Mobile|webOS|BlackBerry|IEMobile|Opera Mini/i.test(ua)) return true;
  // iPadOS reports a desktop Macintosh UA. Only treat a touch Mac as a phone when the screen is phone-sized.
  if (/Macintosh/i.test(ua) && navigator.maxTouchPoints > 1 && typeof window !== 'undefined') {
    const shortSide = Math.min(window.screen?.width || 0, window.screen?.height || 0);
    return shortSide > 0 && shortSide <= 500;
  }
  return false;
}

export function applyPhoneBrowserDocument() {
  if (Platform.OS !== 'web' || typeof document === 'undefined') return;
  const phone = detectPhoneBrowser();
  const root = document.documentElement;
  if (!phone) {
    root.removeAttribute('data-phone-app');
    return;
  }
  root.setAttribute('data-phone-app', '1');
  let meta = document.querySelector('meta[name="viewport"]');
  if (!meta) {
    meta = document.createElement('meta');
    meta.setAttribute('name', 'viewport');
    document.head.appendChild(meta);
  }
  meta.setAttribute('content', 'width=device-width, initial-scale=1, viewport-fit=cover');
}

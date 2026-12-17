// The tab icon is the Rotta app icon. While the tab is in the background and
// a message arrives, a small badge is drawn on it (like a macOS Dock badge);
// it goes away when the tab is visible again.
const ICON_URL = '/brand-assets/rottabrasil-mark.png?v=2';
let badgeUrl = '';

const setFavicons = href => {
  document.querySelectorAll('.favicon').forEach(favicon => {
    favicon.href = href;
  });
};

const buildBadge = () =>
  new Promise(resolve => {
    if (badgeUrl) {
      resolve(badgeUrl);
      return;
    }
    const image = new Image();
    image.onload = () => {
      const size = 64;
      const canvas = document.createElement('canvas');
      canvas.width = size;
      canvas.height = size;
      const ctx = canvas.getContext('2d');
      ctx.drawImage(image, 0, 0, size, size);
      ctx.beginPath();
      ctx.arc(size - 15, 15, 14, 0, Math.PI * 2);
      ctx.fillStyle = '#ffffff';
      ctx.fill();
      ctx.beginPath();
      ctx.arc(size - 15, 15, 11, 0, Math.PI * 2);
      ctx.fillStyle = '#ff3b30';
      ctx.fill();
      try {
        badgeUrl = canvas.toDataURL('image/png');
      } catch {
        badgeUrl = '';
      }
      resolve(badgeUrl);
    };
    image.onerror = () => resolve('');
    image.src = ICON_URL;
  });

export const showBadgeOnFavicon = () => {
  buildBadge().then(url => {
    if (url && document.visibilityState !== 'visible') setFavicons(url);
  });
};

export const initFaviconSwitcher = () => {
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') setFavicons(ICON_URL);
  });
};

import { reactive, ref } from 'vue';

// One map window for the whole chat: any shortcut (profile, header route,
// sidebar page) opens it with an origin, a destination or both.
export const routeMapWindow = reactive({
  open: false,
  minimized: false,
  origin: '',
  destination: '',
  title: '',
});

const clean = value => String(value || '').trim();

export const openRouteMap = ({ origin = '', destination = '', title = '' }) => {
  const from = clean(origin);
  const to = clean(destination);
  if (!from && !to) return false;
  Object.assign(routeMapWindow, {
    open: true,
    minimized: false,
    origin: from,
    destination: to,
    title: clean(title),
  });
  return true;
};

export const closeRouteMap = () => {
  routeMapWindow.open = false;
  routeMapWindow.minimized = false;
};

// The fullest address the profile has: the street address when known,
// otherwise the city.
export const bestAddress = (full, city) => clean(full) || clean(city);

export const routeFromProfile = profile => ({
  origin: bestAddress(profile?.origin_address, profile?.origin),
  destination: bestAddress(profile?.destination_address, profile?.destination),
});

// True once Google refused the browser key on this site: every map window
// then uses the keyless embedded map until the page reloads.
export const mapAuthState = ref(false);

// Address text as people type it ("Rua X, 334. Vila Y - Itatiba/SP. Cep:
// 13256-050") made easier for Google's keyless map to find.
export const cleanAddress = value =>
  clean(value)
    .replace(/[-–,.;\s]*\bcep\b\s*[:.]?\s*\d{5}-?\d{3}/gi, '')
    .replace(/[-–,.;\s]*\bcep\b\s*[:.]?\s*\.{0,3}$/gi, '')
    .replace(/(\d)\.\s+/g, '$1, ')
    .replace(/\s*-\s*/g, ' - ')
    .replace(/\s{2,}/g, ' ')
    .replace(/[\s,.;-]+$/, '')
    .trim();

const encode = value => encodeURIComponent(clean(value));

// Google Maps app / site, ready to drive. No toll options on purpose.
export const directionsLink = (origin, destination, navigate = false) => {
  const params = [`api=1`, `travelmode=driving`];
  if (clean(origin)) params.push(`origin=${encode(origin)}`);
  if (clean(destination)) params.push(`destination=${encode(destination)}`);
  if (navigate) params.push('dir_action=navigate');
  return `https://www.google.com/maps/dir/?${params.join('&')}`;
};

export const placeLink = address =>
  `https://www.google.com/maps/search/?api=1&query=${encode(address)}`;

// Map without an API key (shown while the browser key is not configured).
export const embedLink = (origin, destination) => {
  if (clean(origin) && clean(destination)) {
    return `https://www.google.com/maps?saddr=${encode(origin)}&daddr=${encode(
      destination
    )}&hl=pt-BR&output=embed`;
  }
  return `https://www.google.com/maps?q=${encode(
    origin || destination
  )}&hl=pt-BR&z=15&output=embed`;
};

export const formatKm = km => {
  const value = Number(km);
  if (!Number.isFinite(value) || value <= 0) return '';
  return `${value.toLocaleString('pt-BR', { maximumFractionDigits: 1 })} km`;
};

export const formatDriveTime = minutes => {
  const total = Math.round(Number(minutes));
  if (!Number.isFinite(total) || total <= 0) return '';
  const hours = Math.floor(total / 60);
  const rest = total % 60;
  if (!hours) return `${rest} min`;
  return rest ? `${hours} h ${rest} min` : `${hours} h`;
};
